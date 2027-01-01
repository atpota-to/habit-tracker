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
  `check-glyphs.mjs` (challengeEmoji).
- Read for exact semantics of what these call (ported by other specs, quoted
  here only where a rule leaks into this scope): `services/postService.js`
  (how mentions become facets), `services/referralService.js` (`REFERRAL_TIERS`,
  `referralPerks`), `utils/leveling.js` (`BADGES` referral tests),
  `utils/youSettings.js#badgeLook`, `utils/duration.js`, `utils/format.js`,
  `utils/scale.js`, `utils/labels.js`, `utils/spaceUri.js`, `utils/dates.js`,
  `constants/kinds.js`, `utils/dataset.js#fieldDisplay`, `utils/trackerDraft.js#clampText`,
  `constants/app.js` (`APP_NAME`, `APP_TAGLINE`, which `shareText.js`
  re-exports), `utils/ownRecords.js#ownRecordsState` (the `own` word
  `cardGate` reads), `utils/homeModel.js#daysFmt` (the days formatter Home's
  rail hands `gapWords`), and the web origin's two Vercel functions that
  receive what `og.js` builds: `api/og.js` (the card image) and `api/share.js`
  (`/s`, the share page). Neither function is ported; 2.21 says what they do
  with the parameters, and what the app does with a `/s` link it receives.
- Read since web `ddecb23` (units, private fields, workouts and routes reach
  these modules; each is ported by its own spec and only called here):
  `utils/units.js` (`isDimension`, `measureFields`, `DIMENSIONS`),
  `utils/figures.js` (`measureFor`, `isMeasured`, `figureUnit`,
  `figureDecimals`, `figureStep`, `recordToDisplay`, `storedToDisplayNumber`,
  `displayToStoredNumber`, `measuredFigure`, `measuredFigureStored`,
  `displayNumberText`), `utils/figureHelpers.js` (`itemTracker`,
  `goalFigureOpts`, `statusFigureOpts`, `goalStoredScale`, `goalFigure`,
  `goalTyped`), `utils/fieldPrivacy.js` (`fieldOnBroadcast`,
  `broadcastFields`, `broadcastValue`, `broadcastRows`, `broadcastRoute`,
  `routeVisibility`, `hasPrivateRoutes`, `privateFieldKeys`, `partKeysOf`,
  `rollupInputs`, `rollupVisibility`, `goalInputs`, `goalOnBroadcast`,
  `challengeCountProblem`, `stripForTemplate`), `utils/workout.js`
  (`isWorkout`, `sportOf`, `storedSportOf`, `countWords`, `rowFigure`,
  `rowReading`, `routeLabel`, `isMovingField`), `utils/route.js`
  (`coarseRoute`, and through `api/og.js` `decodePolyline` and
  `projectRoute`), `utils/dates.js#routeDayWords`,
  `utils/format.js#namesWords`, `utils/dataset.js#namingField`,
  `utils/dashboard.js#leadStat`, `utils/trackerPage.js#workoutWeek`,
  `utils/trackerGlyph.js#colorIdOf`, and `docs/OG.md` "The route".
- Read since web `2ac5180` (P9.1, several accounts on one device):
  `git diff ddecb23 2ac5180` touches two sources in scope, `shareText.js`
  and `shareBoard.js`, and only their words (the Atmosphere, carried here by
  #173 into 2.16, 2.18, 3.10, 5.17 and section 6 item 11), and one
  `check-social-models.mjs` assertion on the same words; `check-shell.mjs`
  and `check-preview-social.mjs` change only outside the groups read here.
  For fact 22 only, read (ported by 03 and 13):
  `src/utils/accounts.js`, `oauth-client-backend.js`'s switch and
  `utils/youSettings.js#signOutMessage`.
- Read at the merge of web `42a9fe7` (2026-12-17; #177, P9.2 and P9.3,
  D-30): `challengeView.js#paceLine` and `groups.js#challengeFigure` in
  full, with `goalPace.js#challengePaceWords`, `paceAlong` and `rateWords`
  for what the line prints (04 §2.21 and §3.12 specify them, `GoalPace`),
  and their groups of `check-social-models.mjs`.
- Read at web `7ad3c23` (2026-12-17; this spec follows the web at
  `7ad3c23`): the rest of #177 in scope, `challenge.js#challengeProgressFor`
  (a challenge with no goal of its own reads the tracker's goal less its
  `countFrom` and `startDate`, so it counts the challenge's days alone,
  2.23) and `shareLog.js#logShareFigure` ("since 1 Jan", 2.19), with
  `goals.js#countFromDay` and `goalPace.js#dayText` (04 §2.6.5 and
  §2.21.9) for what they read. #176 (P10, Books and films, and the
  scroll edges) changes no file in scope: `git diff 3ecea517 7ad3c23e`
  over the 28 sources and the seven benches read in full is empty, and
  its edits to `check-shell.mjs`, `check-glyphs.mjs` and
  `check-preview-social.mjs` are outside the groups read here (the
  library overlay, the Films glyph and the preset glyphs, the
  README's clashes and the lazy count).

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
  enums (`Substrate`, `InputMethod`, `TrackerVisibility` (was `Visibility`,
  C-25), `Engagement`, `GoalType`,
  `GoalAggregation`, `GoalBasis`, `GoalDirection`, `GoalPeriod`, `GoalScope`,
  `CadenceFrequency`, `ShareTrigger`, `JoinedVia`, `GameResult`), `Scale.toStored`
  / `Scale.fromStored`, `jsRound`, `jsNumberString`, `jsToFixed`, `jsNumber`,
  `jsString` (JS `String(x)`), `jsTruthy`, `jsLocaleCompare`, `stableSorted(by:)`, `JSDate.parse`,
  `SpaceURI` (`isSpaceUri`, `parse`, `spaceOf`, `rkeyOf`, `buildSpaceUri`,
  `buildSpaceRecordUri`, `sameRepo`), `buildAtUri`, `TrackerCollection` /
  `TRACKER_COLLECTIONS`, `SpaceCopy`, `AppInfo` (`Model/AppInfo.swift`: `name`,
  `tagline`; the port of `constants/app.js`, `Ethogram`, D-14).
- `04-utils-core.md`: `JSCalendar` (local time, `dayKey`, `parseLocal`,
  `startOfDay`, `addingDays`), `JSFormat.formatNum` / `formatReading` /
  `pluralize`, `DateWords` (+ `DateTemplate`), `DurationText.formatDuration` /
  `formatDurationPadded`, `TrackerLabels.labelOf` (`-> TrackerLabel?`) /
  `colorIdOf` (`-> TrackerLabel`, `.grey` when unlabelled; C-23, built in
  K1.4), `Dates.weekWindow`,
  `GoalEngine.deriveGoalStatus` / `GoalStatus`, `Metrics.habitStreak` /
  `habitPeriod` / `habitTarget`, `Analytics.dailyItemCounts` /
  `dailyDurationTotals`, `DatasetSchema.rollupAsts` and `Rollup.vars` (were
  `rollupAstsFor`, `astVars`), `DatasetSchema`'s instance `fieldDisplay`
  (00 §5), `GameModel.resultWord`, `CheckinModel`
  (`readOccurrence`, `parseOccurrenceRkey`, `isValidCheckinId`, `streak`),
  `Leveling` (`Badge`, `BADGES`, `XPWeights.referral`, `levelingFromXp`),
  `LevelWords`; for P9.2 and P9.3, `GoalEngine.countFromDay` (04 §2.6.5)
  and, in `Util/Goals/GoalPace.swift` (04 §2.21, §3.12), `GoalPace.dayText`,
  `GoalPace.challengePaceWords` and the figure formatter
  `GoalFigureFormatter` that `Groups.challengeFigure` returns.
- `03-services.md`: `FeedService` (whose `enrichEntries` makes the AppView
  `FeedItem` rows this file reads), `PostService.sendComposedPost` (which feeds
  `RichText.buildRichText`), `ReferralService` (`REFERRAL_TIERS`, `referralPerks`).
- `05-utils-trackers.md` (which defines them; 12-screens-trackers only lists
  them): `Dashboard.widgetTile`, `boardCharts`, `boardName` in
  `Util/Boards/Dashboard.swift` (shareBoard reads them; `Dashboard` is a
  namespace, so `ShareBoard` passes `now`, `cal`, `locale` and `viewer`,
  3.10); the field builder in `Util/Forms/TrackerDraft.swift`,
  `Drafts.buildFields(_:now:system:) -> JSONObject` over 05's `TrackerDraft`
  value. The draft clamp is no longer 05's: 00 §5 moved it to
  `JSText.clampText(_:graphemes:bytes:)` (graphemes + UTF-8 bytes), which
  this file owns and K1.1 built (2.0.1).
  Also 05's `OwnRecordsState` (`.known`, `.wait`, `.offline`, `.failed`;
  `Util/Trackers/OwnRecords.swift`, the port of `ownRecordsState`): whether
  the store has read your own follows and likes this session, which
  `FriendsFeed.cardGate`, `cardLikes` and `cardFigures` now take (2.3).
- `13-screens-social-you.md` §20: the screen side lists these modules by the
  TrackerKit type names used below (with three renames, section 6).
- `07-utils-units-metrics.md`: `Units` (`isDimension`, `measureFields`,
  `MeasureDimension.label`), `UnitsViewer`, `FigureHolder`, `FigureOpts`,
  `FieldRef`, `Figures` (the `figures.js` names above) and `FigureHelpers`
  (the `figureHelpers.js` names, `FigureItemFields`). Every 07 function that
  converts takes `viewer: UnitsViewer` with no default (C-156), so every
  function here that reaches one takes `viewer:` too (fact 19).
- `08-utils-privacy-areas.md`: `FieldPrivacy` (the `fieldPrivacy.js` names
  above; `partKeysOf` is `partKeys(of:)`), `ColumnRef`, `RollupRef`,
  `Reading`, `ChallengeCountProblem`, and 01's `RouteValue` and
  `RouteVisibility` as 08 uses them.
- `09-utils-workouts-routes.md`: `route.js` is `WorkoutRoute`
  (`Util/Workouts/WorkoutRoute.swift`; not `Route`, which is 23's
  navigation enum), so `coarseRoute` is `WorkoutRoute.coarseRoute`.
  `workout.js` is 09's `Workout` (`Util/Workouts/Workout.swift`, 09 §3.6):
  each JS call here is the `Workout` function of the same name, given the
  tracker as 09's `WorkoutSubject` or through its `TrackerRef?` overload,
  and a sport resolved once to a `Workout.Sport` (`sportEntry(of:)`;
  unknown or absent is `Workout.fallback`) that every words function takes
  (C-183). The pseudocode keeps the JS names; 3.4 to 3.10 say which
  holder each call passes.
- `04-utils-core.md` and `05-utils-trackers.md` also own the new
  `routeDayWords`, `namesWords`, `namingField`, the holder argument of
  `fieldDisplay(field, fv, tracker)`, `leadStat`, `workoutWeek` and
  `colorIdOf`; 03's `FeedService.enrichEntries` now carries `dimension`,
  `unitOverride`, `entryMode`, `sport` and `route` on each item and filters
  `fields` through `broadcastItemFields` (2.2).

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
   `JSText.clampText` used by `cleanGroupDraft`). Section 2.0.1 lists every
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
   `new Date('2026-10-18T12:00:00')` is local noon. `friendsGroups` sort keys and `Date.parse` calls go
   through `JSDate.parse` (01-model), which must implement exactly this. In New
   York, the day `'2026-10-01'` names that way is September 30.
5. **A challenge has one lifecycle: `Groups.phaseOf`.** It compares **local
   day keys** against the **date part** of the stored datetime (`dayOf`), so a
   challenge runs all of its first and last day, on every screen: Groups' rows,
   Friends' strip (`friendsGroups.challengeEntries`), Home's card and the
   challenge page. Its words are `Groups.whenWords`. Where `challengeView.js`
   names a lifecycle (`paceLine`), the phase is passed as one (Swift:
   `ChallengeLifecycle(phase)`, 3.7). `challenge.js` once compared the stored
   instants (noon UTC, so a challenge ended at noon on its last day); nothing
   does now.
6. **A challenge's window is the date part as written.** `dayOf(iso)` is
   `/^(\d{4}-\d{2}-\d{2})/` on the string, never a time-zone conversion;
   `dayIso(key)` writes `"<key>T12:00:00.000Z"` (noon UTC) and rejects keys that
   do not round-trip (`2026-02-30` → nil). `challengeProgressFor` slices the
   first 10 characters.
7. **The engagement gate fails safe.** `following` and `mutuals` need the
   owner→viewer follow edge, which only the AppView knows; `nil` (unknown) or
   `false` denies. A signed-out viewer (no DID) passes **nothing**, whatever
   the mode: a like or a reply is a record in your own repo, so it needs an
   account (D-22's public pages; `cardGate` then says nothing at all). The
   owner (a signed-in viewer whose DID is the owner's) always passes. An
   unknown or missing mode is `everyone`. Until the store has read your own
   follows (`OwnRecordsState` not `.known`), a gate that needs your follow
   and does not find it says why it waits (`FOLLOWS_UNKNOWN`) instead of
   "Only followers…". Full truth table in 2.10.
8. **Like counts fold in your local tap without double counting.**
   `count = max(0, appViewLikeCount + (likedLocally ? 1 : 0) - (likedByMe ? 1 : 0))`.
   Until the store has read your likes (`known: false`, a failed first load
   holds none), the AppView's `likedByMe` counts as yours unless you took it
   back this session (`unliked`), so a missing local like never reads as an
   unlike.
9. **Feed cards are sittings (web D-59, 2027-01-01).** A
   person's free-standing entries join their latest card when on the same local
   day and `card.oldest - t <= 15 min`, so entries 12 minutes apart in a chain
   are one card. (Until then the hour was measured from the card's newest.) A
   yes or no said twice is one item first (`foldRepeats`, 2.3). What was
   counted for them in a day (`isDayOnly`) is one card, apart from the rest
   (C-246). Rows are walked newest first; a card keeps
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
    nothing here reaches. The app name is never a literal: every string that
    names it reads `AppInfo.name` (`APP_NAME` in `src/constants/app.js`,
    `Ethogram`, D-14), and the share tagline reads `AppInfo.tagline`
    (`APP_TAGLINE`, "Track anything in your life, alone or with friends."), a
    board's card too.
14. **Nothing here is public that the web would keep private.**
    `shareableTracker` (public visibility AND not in a space),
    `myFeedItems` (public tracker outside any space, and an entry whose own
    visibility, else its tracker's, is public: `entryOnProfile`, which the
    entry's page and its More ask too, web D-38), `challengeInvitePayload` and
    `boardSharePayload` (nil for anything in a space), `composeBlocker` (a
    payload whose `subject` or `trackerUri` is a space URI is refused first).
    These are the privacy gates of the social port; port them first and test
    them hardest.
15. **Ranks, never names.** Board words (`gapWords`, `standingFor`,
    `groupPlace`) name ranks ("4.4 km to 2nd"); `boardRows` names only
    "You" and members' display names, never a figure beside a name in copy.
16. **`now`, `locale`, `timeZone` are parameters.** Every function that reads
    the clock or formats a date or number takes them; JS defaults
    (`now = new Date()`, `undefined` locale) become Swift defaults so call sites
    stay short, and tests pass them explicitly. (00's C-31 overrides this: in
    TrackerKit they are parameters without defaults, as `viewer:` is, fact 19;
    the `= Date()` and `= .current` defaults once written in section 3 were
    dropped by the fold.) `notifications.groupByDay`'s
    "Today/Yesterday" and `friendsFeed.whenWords`
    use English month/weekday tables, not the locale (2.0.3).
17. **Origins are injected.** `appOrigin()` is `window.location.origin` on the
    web; on iOS it is `AppConfig.webAppURL` (03, `URL?`; the deployed web app,
    e.g. `https://<app host>`), its absolute string with trailing slashes
    stripped. Share links and OG image
    URLs must point at the web origin, not a custom scheme, because other people
    open them. When unset, the JS falls back to `''` (relative links); `AppLinks`
    does the same so tests can assert `"/s?…"`. In the app an empty origin is
    a configuration error (C-35): a DEBUG assertion, the Release "Check web
    origin" build step, and the share and invite actions hidden if it is still
    empty at runtime.
18. **A broadcast surface prints only what is public.** The Friends card, its
    note and its route, Activity, a public profile's tiles, a post's words and
    the OG card read a form's columns through 08's `fieldOnBroadcast`,
    `broadcastFields`, `broadcastValue` and `broadcastRows`, and a route only
    through `broadcastRoute` (an entry's public, trimmed `route.polyline`):
    an off-your-profile or private column, or a route kept in the personal
    space, never reaches them. `feedItemFromRecords` filters an AppView item's
    `fields` (`broadcastItemFields`), `myFeedItems` reads a row's
    `broadcastValue`, `cardRoute` skips any item whose `uri` or `trackerUri` is
    a space URI, `datasetShareLine` counts rows instead of naming them when the
    naming column is not public, `chartHeldBack` holds back a chart that reads
    a private input, and `summaryRoute` adds a route to the OG card only for
    exactly one shown answer on a tracker whose routes are Public. Port these
    with fact 14's gates and test them as hard.
19. **A measured figure reads in the viewer's units, through the template,
    never a pin.** A challenge's figures go through its template
    (`figureUnit(value.template)`, `measuredFigure(tpl, …)`), which
    `pickTemplate` keeps free of `unitOverride`, so each person reads the board
    in their own system; a tracker's own figures (a feed item, a tile, a post)
    read its owner's pin only for its owner (07). Every Swift function here
    that converts (or calls one that does) takes `viewer: UnitsViewer` with no
    default (C-156); a free-text tracker keeps its old path
    (`measuredFigure(...) ?? <the old code>`). Whether two people are level is
    decided on record numbers, never on printed ones.
20. **A stopped challenge has no figure.** When a joined tracker's goal input
    goes private (`challengeCountProblem`), `challengeProgressFor` returns the
    stopped status (`met`, `progress`, `current` and `target` all null,
    `indeterminate: true`, `stopped: { code, key, label }`); `standingFor`,
    `boardSelfValue` and `friendsGroups.js#challengeFigure` return nil,
    `heroReading` reads nothing, `paceLine` says `''` (P9.2), and the screen
    says `challengeStoppedWords` instead. Never print a zero for it.
21. **A workout reads in its sport's words.** A dataset with `entryMode:
    'workout'` counts in `workout.js#countWords` ("12 runs"), names a row with
    no public figure by `SPORTS[sport].noun` ("A swim"), its count goal
    "Most runs", and its moving time as a duration ("Reach 5h"); a sport the
    app doesn't know reads `WORKOUT_FALLBACK` ("workout"). A plain form keeps
    every word it had.
22. **The account is an argument, never state** (P9.1, D-29). Nothing here
    holds an account. Every argument that names one is the active
    account's: `did`, `myDid`, `viewerDid`, `session`, `handle`, `ref`,
    `own`, `known`, `unliked` and `likes`, `viewer`'s `did`, and
    `SpaceGateInput`. On iOS the active account is `tokens.activeDid()` (03
    §2.2a). A switch, an added account or a sign-out that carries on as the
    next account is an in-process store swap, not the web's reload
    (C-197). After it the screens call these functions again with the
    new account's values. Nothing computed for one account is kept, posted
    or shown under the next: a card's gate, a like count, a share payload,
    a `/s` link's `ref`. The composer closes with every other overlay
    (C-197). A share link's `ref` is the handle (else the DID) of the
    account that built it, at the moment it was built.

---

## 1. Inventory

One line per export: `name(signature)`: purpose. "→" is the return.

### 1.1 `feed.js`

- `buildFeed(trackers, entriesByTracker)` → `[{ date, items }]`: your entries
  (minus backfill) and finished manual project steps as items, newest first,
  grouped by `date`, groups newest day first. Since `ddecb23` an item carries
  `dimension` and `unitOverride` when set and the tracker is not connected.

### 1.2 `feedItem.js`

- `isTextPayload(item)` → bool: list or dataset.
- `isNotes(item)` → bool: list, dataset, game or a milestone item.
- `feedEntryText(item)` → string: the item's reading ("8.4 km", "1h 06m", "Done";
  a workout's row figure, else "A run"). Measured figures read in the viewer's units.
- `broadcastItemFields(schema, fields)` → fields: an AppView item's `fields`
  less any column not on broadcast (new; `enrichEntries` and
  `feedItemFromRecords` call it).
- `whoOf(item, myDid)` → string: "you", "@handle", the name, a cut DID, or "someone".
- `trackOf(item)` → string: "Reading · Papers" (time category) or the name.
- `engagementWord(item)` → string: "2 likes · 1 reply" or ''.
- `feedItemFor(tracker, entry)` → item | null: one of your entries as a `buildFeed` row.
- `feedItemFromRecords(entry, tracker, profile, { did, rkey })` → item | null:
  someone's entry read cold off their PDS (now with `entryMode`/`sport` for a
  workout, broadcast `fields` only, and a public `route`).
- `myFeedItems(trackers, entriesByTracker, { did, handle, from, to, now, totalOf, includeUnlisted })`
  → items: your own items shaped like AppView rows, privacy-filtered (a row's
  public columns only, `broadcastValue`; a public route as `route`).
- `runningItem(runningTimer, trackers, now, did)` → item | null: the running clock as a live item.
- `entriesFromItems(items)` → `{ [trackerUri]: entry[] }`: AppView items back to store entries.
- `trackerFromRow(row)` → `{ uri, substrate, value }` | null: a discovery row as a tracker.

### 1.3 `friendsFeed.js`

- `SESSION_GAP_MIN = 15`.
- `itemTime(item)` → ms | null.
- `whenWords(ms, now)` → string: "20:12", "Yesterday 20:12", "Sat 20:12", "12 Oct 20:12", "30 Dec 2025 09:05".
- `checkinWords(name)` → string: "Evening check-in".
- `amountText(stored, scale, unit)` → string: "8.4 km", "12.0 km".
- `itemReading(item)` → string | null: the words after the chip's name; null hides the item.
- `itemNote(item)` → string (a workout: its row figure, then the note).
- `rowWords(schema, fields, holder = null)` → string: "Squat · 5 × 5 · 80 kg";
  skips a column not on broadcast; `holder` is the item's tracker for 07's units.
- `routeDayWords` (re-exported from `utils/dates.js`, 04).
- `cardRoute(card, now)` → `{ polyline, color, label }` | null: the newest
  public route on a card (new).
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
- `cardWords(card, now)` → `{ meta, chips, notes, shown, route? }` (`route` only when `cardRoute` finds one).
- `cardGate(card, { viewerDid, follows, edge, own })` → `{ allowed, reason, needsEdge }`.
- `mergeOwnItems(appItems, ownItems)` → items.
- `dailyTarget(tracker)` → real | null.
- `decorateOwnItem(item, tracker, defaultEngagement)` → item (now also
  `entryMode`/`sport` for a workout, `dimension`/`unitOverride` when missing and not connected).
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
- `trackerTile(row, entries, now, { partial })` → `{ uri, color, title, value, unit, note, quote }`
  (a measured amount in the viewer's units; a workout's week distance or count).
- `kindWords(row)` → "Yes or no", "A count", …, "A workout".
- `discoverTile(row)` → a Discover tile: `trackerTile`'s `uri`, `color`, `emoji` and `title`, `note` its `kindWords`,
  and nothing else (no goal, no description, no figure, no quote).
- `discoverDetails(row, { now })` → a Discover tile's sheet: the tile's base, the tracker's `description`, and
  `rows` (`kind`, `goal`, then `columns`, `categories`, `choices` or `steps`).
- `DISCOVER_KINDS` (11 rows: A form and A workout split the dataset by `mode`).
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
- `challengeFigure(entry, status, rank)` → `{ big, small, compact? }` | null
  (null for a stopped status; a measured template in the viewer's units).
- `figureText(fig)` → string.
- `membersText(n)` → string.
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
`dayMonth(key)`, `monthOf(key)`, `dayRange(start, end)` → `[from, to]`,
`wholeMonth(v)`.
Measure (new): `challengeMeasured(v)`, `challengeUnit(v)` (was the private
`unitOf(v)`), `metricTarget(m)` → `{ unit, step, decimals }`.
Pace (P9.2): `challengeFigure(v)` → `fig(real, { places })` with
`fig.amount(real)` (the pace's figure, `challengeView.js#paceLine`; Swift
04's `GoalFigureFormatter`; not `friendsGroups.js#challengeFigure`, 1.6).
Rule: `fmtFor(v, kind)` → formatter, `hasTarget(v)`, `whatWords(v)`,
`ruleLine(v)`, `ruleSentence(v, now)`, `rowLine(v, now)` → `{ rule, when, words }`
(was `rowSubtitle(v, now)`, which returned only `words`).
Colour: `challengeColor(challenge, tracker)`, `colorTrackerFor(challenge, tracker, trackers, spaceOf)`,
`challengeEmoji(v, trackerEmoji)` (`challengeGlyph` until D-37).
Ranks: `rankOrder(v)`, `rankRows(rows, v)`, `gapWords(ranked, v, fmt, unit)`.
Standing: `daysLogged(entries, v, now, { misses })`, `standingFor({ v, status, board, entries, now })`,
`boardMeasure(v)`, `boardSelfValue(v, { status, entries, now })`,
`boardValue(v, status)`, `eyebrowFor({ space, visibility, count })`, `boardNote(v, { days })`,
`togetherWords(rows, v)`.
Groups: `tidTime(key)`, `groupChoices(groups)`, `groupLine({ members, together, running })`.
Joining: `joinable(v, now)`, `notInvited(challenge, viewerDid)`,
`actionWords(main, name)`, `qualifyWords(challenge, tracker)`,
`copyWords({ alsoAsks })`, `joinSentence(challenge)`,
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

- `groupMembersToAdd(owner, members)` → DIDs (owner first, deduped).
- `runGroupSteps(plan, resume, ops)` (async) → `{ uri, failed, pending, named, error }`.

### 1.11 `spacesView.js`

`spaceGate(sp, { online })`, `recheckWords(before, sp, { online, answered })`,
`spacesRowValue(sp)`, `trackersInSpace(trackers, space, spaceOf)`,
`personalWords({ exists, count, forms, columns, routes })`,
`formsWithPrivateColumns(trackers, spaceOf)` (new), `namesWords` (re-exported
from `utils/format.js`, 04), `groupRowWords({ mine, members })`,
`GROUP_NAME_MAX = 100`, `GROUP_ABOUT_MAX = 300`, `groupDraftHasContent(d)`,
`newGroupProblem(d, { online, supported })`, `cleanGroupDraft(d, myDid)`,
`newGroupWhy(d, { online, supported, tried, outcome })`,
`afterFailedCreate(beforeUris, groupsAfter, { listed })`,
`halfMadeGroup(beforeUris, groupsAfter)`,
`halfMadeWords({ failed, pending, owner, picked })`,
`deleteGroupWords({ trackers })`, `groups.js#boardRows(ranked, v, { hrefFor, days })`,
`groupPlace(ranked)`, `boardLine(ranked, v)`, `remoteSpaceWhy(reason)`,
`spaceReadReason(e)`.

### 1.12 `challenge.js`

- `rankDescriptor(value)` → "Most km", "Longest streak", ….
- `challengeProgressFor(challengeValue, tracker, entries, { substrateOf, deriveGoalStatus })` → status | null
  (the stopped status when the tracker's goal input is private; with no
  goal of the challenge's own, the tracker's goal less its `countFrom` and
  `startDate`, so it counts the challenge's days, P9.3).
- `challengeStoppedWords(status, trackerName)` → string (new): "Heart rate is
  private now, so Ride doesn’t count here." | ''.
- `rankParticipants(rows)` → rows by `status.progress` desc, nulls last.
- `TEMPLATE_KEYS` (10, `dimension` added), `CHALLENGE_SUBSTRATES` (5).
- `templateFromTracker(tracker)`, `templateFromDraft(draft, buildFields)`,
  `buildTemplate({ tracker, challenge, draft, icon }, buildFields)`.
- `metricFor({ tracker, challenge, draft }, { serializeFields, serializeRollups })`.
- `goalAggregation(goal, substrate)` → 'sum' | 'latest' | 'mean' | null.
- `compatibleTrackers(challenge, trackers, spaceOf)` → trackers (a dimension
  instead of unit and scale; a workout's sport; never one whose goal input is private).

### 1.13 `challengeEdit.js`

`LOCK` (6 strings), `othersJoined(count, ownerIn)`, `targetField(v)`,
`targetToStored(v, real)`, `editModel(challenge, { now, others })`,
`editFields(challenge, draft, model)` (since `ddecb23`: a measured target is
typed in the viewer's unit, a workout's moving time in hours, a count of
runs in its sport's nouns, and a measured target typed back as shown writes
no goal; 2.24),
`leaveModel({ challenge, participation, tracker, entries, participations, nameOf })` → `{ copy, entries, label, also, note }`.

### 1.14 `challengeView.js`

`clamp01(n)`, `heroReading(status, fmt, { target, unit })`, `readingText(status, fmt, opts)`,
`paceLine(v, status, lifecycle, now, { withTarget })` (P9.2, 2.25),
`valueFormatter(substrate, status, template, goal)`,
`readingFormat(v, status)` → `{ fmt, target, unit }` (new; `AMOUNT_GOALS` beside it is private, 2.25),
`challengeCount(total, active, joined)`.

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
`datasetShareLine(tracker, rows)` → "Ran 10.2 km in 52:10", "Squat, Bench",
"2 rows" (new),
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

`chartHeldBack(widget, tracker, entries)` → bool (new: the chart reads a
private input), `chartShareable(widget, tracker, entries, now)`, `chartLine(widget, tracker, entries, now)`,
`chartSharePayload({ widget, tracker, entries, session, now })`,
`boardSharePayload({ dashboard, widgets, trackers, entriesByTracker, session, now })`.

### 1.24 `shareLog.js`

`goalPeriodWords(goal)`, `logShareFigure(tracker, entries, { valueScaled, now })`
→ `{ valueText, period, total, streak }` (a measured tracker's figures in the viewer's units;
a total counting from its start says from when, `period` "since 1 Jan", P9.3).

### 1.25 `shareTriggers.js`

`TRIGGERS` (8 lists), `triggersFor(tracker)`, `triggerFor(tracker)`,
`STREAK_MILESTONES_NOTE`, `clampEvery(n)`, `shareUnitWords(substrate)`, `everyText(n, substrate)`.

### 1.26 `og.js`

`ogImageUrl(params)` → `"<origin>/api/og?<qs>"`, `shareUrl({ ref, ...params })` → `"<origin>/s?<qs>"`,
`ogRouteParam(polyline)` → string | undefined (new: the coarse line for the card's `route`).
Not an export of `og.js`: where `api/share.js` sends a person who opens a
`/s` link (inside its handler), which the port needs for a `/s` link the app
receives, as `AppLinks.shareDestination(query:)` (2.21).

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
They are built (K1.1, `JSText`, 3.2; 00 §3.10): the pseudocode in section 2
keeps the JS-style names (`jsTrim`, `jsTrimEnd`, `collapseWS`, `utf16Prefix`,
…), and each is the `JSText` function of the same meaning.

- **JS whitespace** (`\s` in a regex, and what `trim`, `trimEnd`, `trimStart`
  strip): U+0009, U+000A, U+000B, U+000C, U+000D, U+0020, U+00A0, U+1680,
  U+2000 through U+200A, U+2028, U+2029, U+202F, U+205F, U+3000, U+FEFF. Not
  U+0085, not U+180E, not U+200B. `CharacterSet.whitespacesAndNewlines`
  differs (on swift-corelibs-foundation it has U+0085 **and U+200B** and lacks
  U+FEFF), and so does `Unicode.Scalar.Properties.isWhitespace` (has U+0085,
  lacks U+FEFF): use neither. Implement the set above as a literal `switch`
  on the scalar value.
- `jsTrim(s)`, `jsTrimEnd(s)` (`JSText.trim`, `JSText.trimEnd`): strip that
  set (by Unicode scalar).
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
- Grapheme clusters (`Intl.Segmenter`) only via `JSText.clampText(_:graphemes:bytes:)`
  (`trackerDraft.js#clampText`; 00 §5 moved it here from 05's `Drafts`),
  which `SpacesView.cleanGroupDraft` calls. Swift
  `Character` is a grapheme cluster (Unicode 15 rules on both platforms).
- `utf8Count(s)` = `s.utf8.count` (`TextEncoder().encode(s).length`); it
  takes a `String`. `richtext.utf8Len(str)` reads `String(str || '')`, so
  `RichText.utf8Len(_ s: String?)` is `JSText.utf8Count(s ?? "")`.
- `utf8Equal(a, b)`: JS `===` on strings, code unit for code unit (Swift's
  `==` is canonical equivalence: NFC `é` equals NFD `e\u{301}`). For dedupe
  and identity on user text (01's, moved into `JSText` by 00 §5).
- `jsString(_ v: JSONValue?)` (01, `Util/Core/JSCoercion.swift`; this file
  once called it `jsStringOf` and `JSText.string`, 00 §5): JS `String(x)`:
  number → `jsNumberString`,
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
  At or past 1e21, where `jsNumberString` writes an exponent, ICU still
  prints every digit: `(1e21).toLocaleString('en-US', { 0, 0 })` is
  `"1,000,000,000,000,000,000,000"` and `1.5e21` at 2 places
  `"1,500,000,000,000,000,000,000.00"`, so `fixed` expands the exponent form
  before rounding (07's C-159 reads the same function through
  `formatNumberIn`; one implementation serves both).
  Used by `friendsFeed.amountText`, `groups.fmtFor(number)`, and (after a
  pre-round) `friendsProfile.fmt`.
- `n.toLocaleString()` with no options = `formatNum` (max 3 digits). Used by
  `friendsFeed.itemReading` counter target, `friendsGroups.featuredLine`,
  `friendsProfile.countWords`, `challengeEdit.leaveModel`, and
  `referrals.countWords` (pinned to `'en-GB'` until the web dropped the pin;
  it now follows the device locale like the rest: `1200` → `"1,200"` in
  en-US and en-GB, `"1.200"` in de-DE).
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
  fires for that.
  Swift: return `"Invalid Date"` when the parse fails, to match. What a
  challenge says of its window never reaches it: `ruleLine`, `ruleSentence`
  and the "Starts" line leave out a day that names no date (2.8 `saidDay`,
  00 C-253).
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
- Every `localeCompare` is `jsLocaleCompare` (C-19): names and free text
  (`challengeEntries` name tiebreak, `groupsNotes` id tiebreak), and ISO
  timestamps and day keys too (`buildFeed`'s `createdAt` and `date`). This
  file once read the timestamps with plain `<` (02-store's old rule), but
  ICU and ASCII disagree on punctuation: `':'.localeCompare('1')` is -1
  while `':' < '1'` is false, and `…T07:40:00+01:00` sorts after
  `…T07:40:00.000Z` by `localeCompare` and before it by `<` (Node 22).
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

Swift, as built (K1.1, `Util/Core/FormURLEncoding.swift`): `og.qs` and
`appLink.js` are `FormURLEncoding.queryDroppingEmpty(_:)`, which drops nil
and `""`. `FormURLEncoding.query(items:)` is `URLSearchParams.toString()`
itself: it keeps `""` as `key=` and drops only nil. 03's XRPC and PostgREST
queries use it, and so does `shareDestination` when it writes back the query
it read (2.21). A link that `og.js` or `appLink.js` builds never uses it.

Reading a query back (a `/s` link the app receives, 2.21) is
`FormURLEncoding.decodeForm(_:)`, the WHATWG form parser, which is how
`new URL(…).searchParams` reads it in `api/share.js` and in every browser.
One leading `?` is dropped and `+` becomes a space. A `%` without two hex
digits is kept as it is. The bytes are read as UTF-8, with U+FFFD for a bad
sequence. Node 22's `new URLSearchParams(string)` departs from it when one
name or value holds a raw non-ASCII character, a `%XX` escape and something
`decodeURIComponent` refuses (a `%` without two hex digits, or escapes that
are not UTF-8): the raw character becomes U+FFFD as well. `%7eé%G1` gives
`~�%G1`, where WHATWG gives `~é%G1`. Swift follows WHATWG, and 5.1 pins it.

#### 2.0.6 Records the social code reads loosely

The JS reads records through optional chaining and `||` defaults, so missing,
`null` and `''` usually behave the same. The Swift ports read the 01-model
lenses and must apply the **same default at the same place**; the spec below
says which (`v.name || 'Untitled'` vs `?? 'a tracker'` etc.). Where the JS
distinguishes `undefined` from `null` (`typeof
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
          images: ev.images || [], scale: t.value?.scale || 0, unit: t.value?.unit || '',
          ...(t.value.dimension && !t.value.connection ? { dimension } : {}),        // new
          ...(t.value.unitOverride && !t.value.connection ? { unitOverride } : {}) } // new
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
  order, not instant order. Keep string order (`jsLocaleCompare`, 2.0.4).
- Iteration order is `Object.entries(entriesByTracker)`: Swift stores
  `entriesByTracker` as `[String: [EntryRef]]`, which is unordered. Because the
  only later step is a **stable** sort on `createdAt`, the input order matters
  only for exact `createdAt` ties. Swift iterates `trackers` order (each
  tracker's entries list, in list order) and visits only trackers that have a
  key in `entriesByTracker`. The only observable difference from the JS is
  the relative order of two items with byte-identical `createdAt` strings from
  different trackers (open question 7). Note this in the code.
- `m.doneAt.slice(0, 10)` is the UTC date of the ISO stamp, not the local day.
- (new) `dimension` and `unitOverride` ride on an entry item only when truthy
  and the tracker is not connected (a connected tracker never measures, 07
  `measureOf`), so `FigureHelpers.itemTracker` can convert the item for each
  reader. Every other item is byte for byte as before. A connected one carries
  its `connection` instead (the web's whole `trackerRecord`, or the store's
  `tracker`), for its unit beside one (05 `unitFor`).

### 2.2 `feedItem.js`

Every item here is for a broadcast surface (the Friends feeds and their
cards, Activity, public profiles and their tiles), so (new since `ddecb23`) a
form's `fields` are only its PUBLIC columns' values, read from the public
entry, and a route only a PUBLIC route (fact 18). Your own item keeps the
store's `entry` (joined with its private part) for Edit, Delete and Undo;
nothing prints from it. A schema with no column visibility gives back the same
fields.

**`broadcastItemFields(schema, fields)`** (new export): `fields` not an array
→ returned as is (nil stays nil); else `broadcastFields({ value: { fields:
Array.isArray(schema) ? schema : undefined } }, fields)` (08: the same array
when nothing drops). 03's `enrichEntries` calls it on every AppView item.

**`shownFields(item)`** (private): `list = Array.isArray(item.fields) ?
item.fields : []`; empty → it; `holder = itemTracker(item)` (07); `schema =
Array.isArray(item.fieldSchema) ? item.fieldSchema : holder.value.fields`;
`broadcastFields({ uri: holder.uri || null, space: holder.space || null,
value: { fields: schema } }, list)`. `holder.space` exists only for your own
item (`itemTracker` returns the item's store `tracker` when it has a value);
Swift builds the `TrackerRef` from `item.tracker` when present (its `uri`
and `space`), else from the holder's `uri` with no space, and `value =
["fields": schema]`. Defence in depth: items are built filtered already.

**`workoutItemFigure(item)`** (private): `holder = itemTracker(item)`;
substrate not `dataset` or `!isWorkout(holder)` → nil; else `rowFigure(holder,
{ value: { fields: shownFields(item) } }) || ''` (`workout.js`: `"10.2 km ·
52:10 · 5:07 /km"`, a pace only when distance and moving time are both
public; `''` when no public column reads).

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
| (new) `workoutItemFigure(item) != null` | the figure, or `` `A ${sportOf(itemTracker(item)).noun}` `` when `''` (`A run`, `A swim`, `A workout` for an unknown sport); never cut by `words` |
| `substrate === 'dataset'` | `f = shownFields(item).find(x => x && (x.text || x.choice))`; `words(f?.text || f?.choice || 'A row', 24)` |
| `substrate === 'game'` | `words(result ? RESULT_WORD[result] || result : 'A match', 20)` (`RESULT_WORD = { win: 'Won', loss: 'Lost', draw: 'Drew' }`) |
| `substrate === 'project'` | `words(title || 'A step', 24)` |
| `inputMethod === 'toggle'` | `(value || 0) >= 1 ? 'Done' : 'Not done'` |
| (new) `m = measuredFigureStored(itemTracker(item), value || 0)` non-nil | `m` (07: the reader's units, `"3.25 mi"`; the owner's pin only for the owner) |
| otherwise (number) | `real = Math.round(fromStored(value || 0, scale || 0) * 1000) / 1000`; `formatReading(real, unitFor(itemTracker(item), real))` (05: `1 post`) |

**`whoOf(item, myDid)`**: `myDid && item.actorDid === myDid` → `'you'`;
`actorHandle` → `"@" + handle`; `actorName`; `actorDid` →
`utf16Prefix(did, 18) + '…'`; else `'someone'`.

**`trackOf(item)`**: `${name || 'a tracker'}${cat ? ` · ${cat}` : ''}` where
`cat = substrate === 'time' ? choice : ''`.

**`engagementWord(item)`**: `likes = Number(likeCount) || 0`,
`replies = Number(commentCount) || 0`; parts `"N like"/"N likes"`,
`"N reply"/"N replies"` for those `> 0`, joined `' · '`.

**`feedItemFor(tracker, entry)`**: null unless both; the `buildFeed` entry row
for that one entry (same keys and defaults, including the tracker URI as `uri`
and the `createdAt` fallback), plus (new) `...measureKeys(tracker.value)`.

**`measureKeys(v)`** (private, new): no `v` or `v.connection` truthy → `{}`;
else `dimension` when truthy, then `unitOverride` when truthy.

**`routeKey(tracker, entry)`** (private, new): no entry, or the ENTRY's uri is a
space URI → `{}`; `r = broadcastRoute(tracker, entry)` (08: the public entry's
own `route`, never a joined part's, only while the tracker's routes are Public
in effect, outside any space, and the route says it was trimmed) → `{ route:
r.polyline }`, else `{}`. Every item without a public route has no `route` key
at all.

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
...measureKeys(tv),                                                       // new
goal: tv.goal || null, rating: tv.rating || null, fieldSchema: Array.isArray(tv.fields) ? tv.fields : null,
...(tv.entryMode === 'workout' ? { entryMode: 'workout', ...(tv.sport ? { sport: tv.sport } : {}) } : {}),   // new
date: ev.date, value: ev.value, title: ev.title || '', note: ev.note || '', choice: ev.choice || '',
fields: broadcastItemFields(tv.fields, ev.fields) || null,                // new: public columns only
startedAt: ev.startedAt || null, endedAt: ev.endedAt || null,
images: ev.images || [], createdAt: ev.createdAt || null, type: 'entry',
rkey: rkey || rkeyOfUri(entry.uri),      // last path segment when the uri has ≥ 5 '/' parts, else null
...routeKey({ uri: tracker?.uri || ev.tracker || null, ...(tracker?.space ? { space } : {}), value: tv }, entry)   // new
```

This is Activity's head, a broadcast surface: `fields` are the public columns'
values only, and `route` a public route only. The `sport` rides as stored
(untrimmed), as `enrichEntries` carries it.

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
        if !includeUnlisted && entry && !entryOnProfile(t, entry): skip
        // entryOnProfile (D-38) = isPublic(t.value) && !inSpace(t) && (!ev.visibility || isPublic(ev))
        push {
          id: it.id, uri: entry?.uri || it.uri, actorDid: did, actorHandle: handle, actorName: null, actorAvatar: '',
          trackerUri: it.uri, substrate: it.substrate, inputMethod: it.inputMethod || null,
          name, icon || '', unit || '', scale || 0,
          ...measureKeys(it),                                   // new, after scale
          color: t.value?.color || null,
          date, createdAt, startedAt: ev.startedAt || null, endedAt: ev.endedAt || null,
          value: it.value, title || '', note || '', choice || '',
          fields: rowFields || null,                            // new: rowFields = entry ? broadcastValue(t, entry)?.fields : undefined
          result: ev.result || '',
          images: it.images || [], type: it.type, rkey: it.rkey || null,
          total: totalOf ? totalOf(t, entriesByTracker[it.uri] || [], it.date, now) || '' : '',
          mine: true, tracker: t, entry: entry || null,
          ...routeKey(t, entry) }                               // new
```

`rowFields` (new) is the row as anyone else may read it: 08's
`broadcastValue` over the stored PUBLIC entry (`publicValueOf`), without the
columns that are not public now, never the joined row's private values.
`includeUnlisted: true` keeps unlisted entries and trackers, never an
unlisted column.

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

Constants: `SESSION_GAP_MIN = 15`; `MIN = 60000`; `DAY = 86400000`;
`RATING_WORDS = ['Awful', 'Low', 'Okay', 'Good', 'Great']`; `WEEKDAY`, `MONTH`
(2.0.3).

**`itemTime(item)`**: `parse(createdAt) ?? parse(endedAt) ?? parse(startedAt) ?? (date ? parse(`${date}T12:00:00`) : null)`;
before that, an item with `isDayOnly(item)` and an `indexedAt` that parses is
`countedAt(item) ?? dayEnd(item.date)` (05 §2.10.9, C-246).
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
else → measuredFigureStored(itemTracker(item), v)                                    // new: the reader's units
       ?? amountText(v, scale, unitFor(itemTracker(item), fromStored(v, scale || 0)))   // 05: "1 post"
```

(new) The last branch reads a measured amount in the reader's units through
07 (`itemTracker` holds the item's `dimension` and `unitOverride`): someone's
5.23 km run is `"3.25 mi"` to a reader on imperial; the owner's pin reads only
for the owner. A free-text amount (`measuredFigureStored` nil) is as before.

Note `Number(undefined)` is NaN, so a missing `value` reads `''` for a number
(not hidden), and `null` for a toggle (`NaN >= 1` is false).
`labels[v - min]` with a non-integer index is `undefined` (falls through).

**`itemNote(item)`**: `note = jsTrim(note || '')`. list →
`[jsTrim(title || ''), note].filter(Boolean).join(' · ')`; (new) `holder =
dataset ? itemTracker(item) : null`; `holder && isWorkout(holder)` → `row =
rowFigure(holder, { value: { fields: broadcastFields(holder, item.fields || []) } }) || ''`
(`workout.js`: `"10.2 km · 52:10 · 5:07 /km"`, a friend's swim in your metres
or yards), `[row, note].filter(Boolean).join(' · ')`; dataset → `row =
fieldSchema (array, non-empty) ? rowWords(schema, fields || [], itemTracker(item)) : ''`,
`[row, note].filter(Boolean).join(' · ')`; else `note`.

**`rowWords(schema = [], fields = [], holder = null)`**: `byKey` = fields with a truthy `key`
(last wins). For each schema field in order: (new) skip a falsy `f` and any `f`
with `!fieldOnBroadcast(holder, f)` (08: its own visibility not public, or a
tracker in a space; an unlisted or private column is simply absent, with no
sentence of its own; `fieldOnBroadcast(null, f)` reads the column's own
visibility); `text = fieldDisplay(f, byKey[f.key], holder)`
(04: toggle → Yes/No, text → text, choice → choice, value null → '', a
measured column in the reader's units through `holder` (`"80.0 kg"`,
`"176.4 lb"`), else `formatNum(round2(fromStored(value, scale)))` + `' ' + unit`); skip empty;
`text`/`choice` types → `words`; `number` type without unit → `plain`; all
else (number with unit, rating, duration, toggle) → `rest`. Result:
`[...words, plain.join(' × '), ...rest].filter(Boolean).join(' · ')`.
`f.type` missing is not `'number'` here (strict equality), so a type-less field
goes to `rest`. A measured column always has a unit, so it stays in `rest`.
`rowWords` is the one chokepoint for a form's row on a card (`itemNote`,
`entryNames` and `cardWords` all read a row through it).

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

**`clusterItems(items = [], { occurrenceOf = () => null, gapMin = SESSION_GAP_MIN, leads = null })`**:

```
gap = gapMin * 60000
rows = foldRepeats(items with t = itemTime(it) != null, occ = occurrenceOf(it) || null, leads); stable sort by t desc
cards = []; lastFree = Map(actor → card); byOcc = Map(`${actor}|${occ.key}` → card); counted = Map(`${actor}|${date}` → card)
for r in rows:
    actor = r.it.actorDid || ''
    day = !r.occ && gap !== Infinity && isDayOnly(r.it) ? `${actor}|${r.it.date}` : null      // C-246
    if r.occ: card = byOcc.get(`${actor}|${r.occ.key}`)
    else if day: card = counted.get(day)
    else: c = lastFree.get(actor); card = c if c && (gap === Infinity || (dayOf(c.oldest) === dayOf(r.t) && c.oldest - r.t <= gap))
    if !card:
        card = { actorDid: it.actorDid || null, actorHandle: || null, actorName: || null, actorAvatar: || '',
                 actorSupporter: typeof it.actorSupporter === 'boolean' ? it.actorSupporter : null,
                 occ: r.occ, items: [], newest: r.t, oldest: r.t }
        cards.push(card); register in byOcc (occ), counted (day) or lastFree (free)
    card.items.unshift(r.it)                        // ends oldest first
    oldest = min, newest = max
    fill actorName/handle/avatar from the item when the card has none
    actorSupporter: item true → true; item false and card null → false
for c in cards:
    c.lead = (leads non-empty ? c.items.find(i => i.uri && leads.has(i.uri)) : null) || firstLead(c.items)
             // firstLead: items[0], or where that is isDayOnly the item whose String(uri || id) is lowest (C-246)
    c.id = `${c.actorDid || ''}|${c.occ ? c.occ.key : c.lead.id || c.lead.uri}`
    c.at = cardTime(c)      // occ.at read, else c.newest
stable sort cards by at desc, then newest desc
```

`dayOf(ms)` is the local day key. `lastFree` points at the actor's most
recently **created** free card only. Items of one person with an occurrence
and without one never share a card.

**`cardLikes(card, likes = [], { known = true, unliked = null })`**: over
`card.items` skipping no-`uri`, `live`, milestone items:
`r = likeCountWithLocal(it, likes, it.uri, { known, unliked })`; `count += r.count`;
`r.liked` → push uri. `{ liked: likedUris.length > 0, count, likedUris }`.
`known` is false until the store has read your likes (the caller passes
`own === 'known'`); `unliked` is the set of subject URIs you took back this
session (the web's `hooks/useUnliked`: every Unlike adds its URI first,
nothing removes one; it matters only while `known` is false). Both pass
straight through to `likeCountWithLocal` (2.10).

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
                            leadLiked = !!thread.liked && answerableItem(lead)
                            liked: base.liked || leadLiked
                            likedUris: leadLiked && lead.uri not in base.likedUris ? [...base.likedUris, lead.uri] : base.likedUris
                            likes: countsReady ? max(0, agg.count - leadOwn + (Number(thread.likeCount) || 0)) : null
                            replies: max(0, Number(thread.replies) || 0)
needThread                → likes: null, replies: null
else                      → likes: countsReady ? agg.count : null
                            replies: max(Number(lead?.commentCount) || 0, Number(threadCount) || 0)
```

`known` is the AppView's word (it has answered this session); `likesKnown`
is the store's (it has read your likes). Two different facts: a card can
have counts from the AppView while your own likes failed to load. A loaded
thread's `liked` is the thread's own reading of your like of the lead (the
AppView's until the store has read yours), so an open thread presses Like
on a cold card whose items carried no counts.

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
    chip.logs.push({ it, reading, text: itemNote(it) })
lines (web D-59), in the items' order: a chip with one log → its text, when it has one;
           with more → one line a log: [time, reading, text] truthy, joined ' · '
           time = HH:MM of itemTime, left out for a log with no time of its own and for all of them
                  when every one would say the same minute
           each { id: `${it.id || it.uri}-note`, tracker: name, color, text }
chips out: reading = chip.item.substrate === 'time' ? formatDurationPadded(seconds)
                   : chip.logs.length > 1 ? '' : chip.reading
           text: reading ? `${name} ${reading}` : name
when = card.occ?.at, no items, or an item with a time of its own → whenWords(cardTime(card), now)
       else the day alone: dayBefore(noon of the newest item's `date`, now) || 'Today'
meta = card.occ ? `${occ.name} · ${when}` : (one chip ? `${chips[0].name} · ${when}` : when)
shown = chips.length > 0 || notes.length > 0
route = cardRoute(card, now)                                    // new
→ { meta, chips, notes, shown, ...(route ? { route } : {}) }    // a card with no routed item is exactly as before
```

**`foldRepeats(rows, leads)`** (web D-59; private to the module): the rows
whose item is a number toggle with `value >= 1`, by actor, tracker, `date` and
trimmed note: of each such set one row stays, the one with an occurrence, else
the one whose URI is in `leads`, else the earliest. Everything else passes
through. Another app can write a second record of a day this app keeps one of.

**`cardRoute(card, now = new Date())`** (new export):

```
items = card?.items || []; lead = card?.lead
order = [lead, ...[...items].reverse().filter(i => i !== lead)]     // the lead first, then the newest
it = order.find(i => i && typeof i.route === 'string' && i.route
                     && !isSpaceUri(i.uri) && !isSpaceUri(i.trackerUri))
!it → null
holder = itemTracker(it)
distance = rowReading(holder, { value: { fields: broadcastFields(holder, it.fields || []) } })?.distanceText || ''
→ { polyline: it.route, color: labelOf(it.color) || 'grey',
    label: routeLabel(holder, { day: routeDayWords(it.date, now), distance }) }
```

An item's `route` is a public route's polyline already (2.2's `routeKey`,
03's `enrichEntries`); an item in a space never draws one, whatever it holds.
`rowReading` and `routeLabel` are `workout.js`' (`"Route of the run today,
10.2 km"`, `"Route of the run on Thursday"` when the distance column is not
public); `routeDayWords` is 04's (`dates.js`: `today`, `yesterday`, a weekday
within the week, else `"2 Oct"`, a year when not this one; `''` for a bad
key), re-exported from `friendsFeed.js`. `i !== lead` is object identity:
Swift compares the item's position in `items` (the lead is one of them), not
its value. `now` is a parameter without a default in TrackerKit (C-31).

**`cardGate(card, { viewerDid = null, follows = () => false, edge = null, own = 'known' })`**:

```
!viewerDid, or lead missing, no uri, live, or milestone → { allowed: false, reason: '', needsEdge: false }
isSpaceUri(lead.uri) → { false, 'Likes and replies aren’t available in a private space yet.', false }
ownerDid = card.actorDid; mode = lead.engagement || 'everyone'
mine = !!viewerDid && ownerDid === viewerDid
needsEdge = !mine && needsOwnerEdge(mode)       // raw mode: an unknown string needs no edge
allowed = canEngage({ ownerDid, viewerDid, mode, rel: { viewerFollowsOwner: !!follows(ownerDid), ownerFollowsViewer: edge } })
waits = !allowed && !mine && own !== 'known' && needsViewerEdge(mode) && !follows(ownerDid)
        && !(mode === 'mutuals' && edge === false)
waits → { allowed: false, reason: FOLLOWS_UNKNOWN[own] || '', needsEdge }
reason = allowed ? '' : engagementBlockedReason(mode) || 'Responses are limited here.'
```

- **Signed out** (no `viewerDid`, a public page): refused with no sentence
  for every mode, a space lead included (the check comes before the space
  test). The page's bar is the way to an account; the card says nothing.
- **`own`** is the store's word on your own follows (05's `OwnRecordsState`:
  `known`, `wait`, `offline`, `failed`). Until it is `known`, not finding
  your follow proves nothing, so a `followers` or `mutuals` gate that would
  refuse for that reason says why it waits: `failed` →
  `Likes and replies wait for who you follow, which couldn’t be loaded.`;
  `offline` → `Likes and replies wait for who you follow, which loads when you’re back online.`;
  `wait` → `''` (it lands soon). A follow the store does hold still opens
  `followers` (`allowed`, reason `''`). `mutuals` with `edge === false` (the
  owner does not follow you) is settled whatever your follow, so it keeps
  `Only mutuals can respond here.`; `following` needs no follow of yours, so
  `own` plays no part in it; `nobody` keeps its own reason.
- `waits` reads the **raw** mode (`needsViewerEdge` is not normalized, like
  `needsOwnerEdge`); `own` defaults to `known`, so a caller that passes no
  `own` gets the gate as before, apart from the signed-out rule. In Swift
  `FOLLOWS_UNKNOWN[own] || ''` is `Engagement.followsUnknown[own] ?? ""` (3.9).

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
`!out.fieldSchema && Array.isArray(v.fields)` → `fieldSchema`; (new)
`v.entryMode === 'workout' && !out.entryMode` → `entryMode = 'workout'`, and
`sport = v.sport` when `!out.sport && v.sport`; (new) `!v.connection` →
`dimension = v.dimension` when `!out.dimension && v.dimension`, then
`unitOverride` likewise.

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
dataset, isWorkout({ substrate, value: v }) → workoutTile(row, v, entries, week, now, base)   // new
dataset: value String(week.length), unit 'row' | 'rows', note 'this week'
game:    value String(week.length), unit 'match' | 'matches', note 'this week'
number:  method = v.inputMethod || (Array.isArray(v.categories) ? 'clock' : null); scale = v.scale || 0
         vals = week.map(e => fromStored(Number(e.value.value) || 0, scale))
         toggle → days = distinct dates with Number(value) || 0 >= 1; value String(days), unit 'day' | 'days', 'this week'
         rating → mean of vals; value fmt(mean, 1); unit = isFinite(Number(v.rating?.max)) ? `of ${max}` : ''; 'average this week'
         agg = goal.type === 'reach' ? goal.aggregation || 'latest' : null
         t = { uri: row.uri, value: v }; measured = isMeasured(t)                              // new (07)
         show(real) = measured ? measuredFigure(t, real, { bare: true }) : fmt(real, scale)  // new
         unit(n) = measured ? figureUnit(t) : unitFor({ value: { ...v, unit: v.unit || row.unit || '' } }, n)
                   over the figure as it prints (n rounded to min(scale, 2) places): "1 post"   // 05 2.21.2
         agg 'sum'  → show(Σ vals), unit(that), 'this week'
         agg 'mean' → show(mean), unit(that), 'average this week'
         else       → latest = latestEntry(week); value show(fromStored(Number(latest.value.value) || 0, scale)), unit(that)
                      note latest.value.date === wk.to ? 'today' : 'last logged'

workoutTile(row, v, entries, week, now, base):                                               // new
    t = { uri: row.uri, substrate: 'dataset', value: v }; sport = sportOf(t)
    col = (v.fields array).find(f => f && f.key === 'distance')
    far = week.some(e => (e.value.fields || []).some(f => f && f.key === 'distance' && f.value != null))
    col && far && fieldOnBroadcast(t, col) →
        w = workoutWeek(t, entries || [], { now }); w?.distance → { ...base, value: w.distance.value, unit: w.distance.unit, note: 'this week' }
    → { ...base, value: String(week.length), unit: week.length === 1 ? sport.noun : sport.plural, note: 'this week' }
```

(new) A measured amount reads in the reader's units: the row's `uri` says
whose tracker it is, so its owner reads their pin and everyone else their own
system (`["14.10", "km", "this week"]`, `["8.76", "mi"]`). A free-text amount
prints as it always has. A workout reads its week's public distance as its
page's head does (05 `trackerPage.js#workoutWeek`, in the reader's units, a
swim's metres or yards; `["27.5", "km", "this week"]`), only when its distance
column is public and some row this week has a distance; else its rows in the
sport's nouns (`["3", "runs", "this week"]`, `"1 swim"`). The entries are
public ones already (`entriesFromItems`).

**`kindWords(row)`**: substrate time → `'Time spent'`, list → `'Notes'`,
dataset → `isWorkout({ substrate, value: v }) ? 'A workout' : 'A form'` (new),
project → `'A project'`, game → `'A game'`; else by
method (`inputMethod || (categories array ? 'clock' : null)`): toggle →
`'Yes or no'`, counter → `'A count'`, rating → `'A rating'`, else `'An amount'`.

**`discoverTile(row)`** = `{ ...tileBase(row), note: kindWords(row) }`, where
`tileBase(row)` is what `weekTile` starts from too: `{ uri: row.uri || null,
color: labelOf(v.color) || 'grey', emoji: emojiFor({ substrate, value: v.name ?
v : { ...v, name: row.name } }), title: v.name || row.name || 'A tracker',
value: null, unit: '', note: '', quote: null }`. A Discover tile says what
kind of tracker it is and nothing of its goal, its description, its columns or
its steps (web spec §10.46; the owner, 2026-12-31). It takes no entries, no
clock, no locale and no viewer. `discoverLine`, which printed "An amount · 20
km a week", is gone from the web and from here, and `goalPhrase`, which gave
it the goal, from here: the web keeps it for a link preview's tracker card
(`pagePreview.js`, D-44), which this app doesn't draw.

**`discoverDetails(row, { now = new Date() })`** (web spec §10.46; the owner,
2026-12-31): what a press on a Discover tile, or on a profile's, opens: what
Track this too would copy, said before you copy it. `v = row.record || {}`, `substrate = row.kind ||
v.substrate || 'number'`. It returns `{ ...tileBase(row), description, rows }`:

- `description` = `String(v.description || row.description || '').trim()` (as
  `weekTile`'s fallback reads it).
- `rows`, each `{ key, label, value, wide? }`, in this order:
  1. `{ kind, 'Kind', kindWords(row) }`, always.
  2. `{ goal, 'Goal', goalRowWords({ uri, substrate, value: v }, { now }) }`
     (04's `trackerPage.js#goalRowWords`, the Goal row of someone else's
     tracker page: "20 km a week", "Every day", "30m a day", "No goal"), unless
     it is `null`, which it is for a project.
  3. By substrate, a list of names joined with `', '` and marked `wide: true`,
     left out when it has none: `dataset` → `{ columns, 'Columns' }` from
     `v.fields`, each `f?.label || f?.key`; `time` → `{ categories,
     'Categories' }` from `v.categories`; `list` → `{ choices, 'Choices' }` from
     `v.vocabulary`. A name is `String(x ?? '').trim()`, an empty one dropped;
     a list that is no array is empty.
  4. `project` → `{ steps, 'Steps', String(v.milestones.length) }` when
     `v.milestones` is an array with any.

`wide` marks a list of names, which reads under its label rather than beside
it. Everything is the public record's: nothing of the owner's entries. A form
column kept in its owner's private space is named, since its name is in the
public record (`FIELD_PRIVACY_NOTES.private`: "Its name and goal stay in the
public record.") and comes with the copy. A game says only its kind and its
goal; a number tracker's unit shows only in its goal.

**`DISCOVER_KINDS`** (verbatim, order kept):

```
{ value: 'all', label: 'Any kind', substrate: 'all' },
{ value: 'toggle', label: 'Yes or no', substrate: 'number', method: 'toggle' },
{ value: 'counter', label: 'A count', substrate: 'number', method: 'counter' },
{ value: 'value', label: 'An amount', substrate: 'number', method: 'value' },
{ value: 'rating', label: 'A rating', substrate: 'number', method: 'rating' },
{ value: 'time', label: 'Time spent', substrate: 'time' },
{ value: 'list', label: 'Notes', substrate: 'list' },
{ value: 'dataset', label: 'A form', substrate: 'dataset', mode: 'generic' },
{ value: 'workout', label: 'A workout', substrate: 'dataset', mode: 'workout' },   // new
{ value: 'project', label: 'A project', substrate: 'project' },
{ value: 'game', label: 'A game', substrate: 'game' },
```

(11 rows; a workout is a form with `entryMode: 'workout'`, its own kind after
A form as in New tracker, so A form and A workout each list only what
`kindWords` calls them.)

**`matchesKind(row, kindValue)`**: unknown kind or `'all'` → true; substrate
(`row.kind || record.substrate || 'number'`) must equal; (new) `k.mode` →
`isWorkout({ substrate, value: row.record || {} }) === (k.mode === 'workout')`;
no method → true;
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
    lifecycle = phaseOf(v, now)                                   // by the reader's days (fact 5)
    if ended: end = Date.parse(`${String(v.endDate).slice(0, 10)}T23:59:59`) (LOCAL); no endDate → NaN
              drop if !isFinite(end) || now - end > 7 * DAY
    space = c.space || spaceOfUri(c.uri) || null
    entry = { uri, challenge: c, joined: joinedBy.has(uri), participation: joinedBy.get(uri) || null, space, lifecycle,
              when: whenWords(v, now),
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
cur = Number(status.current); !isFinite → null          // null current is Number(null) = 0: reads "0"
substrate = entry.challenge.value.substrate
asTime = substrate === 'time' && !status.unit && (status.type in {reach, limit})
fmt = asTime ? formatDurationPadded : formatNum
tgt = Number(status.target); unit = status.unit || ''
status.type === 'streak' && !unit → period = PERIOD_WORD[goal.cadence.frequency] || 'day'
                                     { big: fmt(cur), small: `${cur === 1 ? period : period + 's'} in a row`, compact: 'in a row' }
cv = entry.challenge.value; tpl = cv.template                                           // new
o = tpl ? statusFigureOpts(tpl, status, cv.goal) : null                                // new (07)
o → { big: measuredFigure(tpl, cur, { ...o, bare: true }),
      small: isFinite(tgt) && tgt > 0 ? `of ${measuredFigure(tpl, tgt, { ...o, trim: true })}` : figureUnit(tpl, o) }
isFinite(tgt) && tgt > 0 → { big: fmt(cur), small: `of ${[fmt(tgt), unit].filter(Boolean).join(' ')}` }
else → { big: fmt(cur), small: unit }
PERIOD_WORD = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }
```

(new) `status.current` and `status.target` are record numbers (base units when
the template measures); a measured template reads in the viewer's units
through the template, a bare spec, never a pin (`{ big: "8.76", small: "of
62.14 mi" }`). A stopped status (fact 20) is indeterminate, so it reads null
by the second line.

`figureText(fig)` = `[big, small].filter(Boolean).join(' ')`;
`membersText(n)`: finite `> 0` → `${n} member(s)` (`1` singular; `2.5` →
`"2.5 members"`); `rankOf(rows)`: index of `you` → `{ at: i + 1, of: rows.length }`.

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
  `k = x / 1000`; `formatFixed(k >= 10 ? jsRound(k) : jsRound(k * 10) / 10, 1, { trim })` + `"k"` ("1,1k" in German)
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
  `"Invalid Date"`). `saidDay(iso)` = `dayOf(iso)`, or `''` for one that
  names no date (`2026-13-45`). `longDay` = weekday long + day + month long
  ("Saturday 31 October" en-GB); `dayMonth` = day + month long ("31 October");
  `monthOf` = month long ("October").
- `dayRange(start, end)` → `[from, to]`, a window's two days as a range
  reads them (2026-12-31; until then `ruleLine` joined a bare
  `getDate()` to `dayMonth(end)`, which read "between 1 and November 20"
  in en-US). `whole = [dayMonth(start), dayMonth(end)]`, returned when
  either key is empty or the two differ in `YYYY-MM`. Else both days'
  `formatToParts` in `dayMonth`'s options (`{ day: 'numeric', month:
  'long' }`, the reader's locale); `day` and `month` are the indexes of
  those parts in the start's. `whole` again when either is missing, when
  the end's are at other indexes, or when the two month parts differ (a
  calendar whose months don't begin with ours: 1 to 30 November is 10
  Aban to 9 Azar in fa-IR). Then the month is said once, on its own side:
  `month < day` → `[whole[0], join(endParts.slice(day))]` ("November 1",
  "20"; "11月1日", "20日"); else `[join(startParts.slice(0, day + 1)),
  whole[1]]` ("1", "20 November"; es-ES "1", "20 de noviembre"). A throw
  (an Invalid Date) → `whole`. Swift: `DateWords.parts` is `formatToParts`
  (04 §2.0.3).
- `wholeMonth(v)`: both dates, same `YYYY-MM`, start ends `-01`, and the local
  day after `end` has `getDate() === 1`.

**What a challenge measures** (new since `ddecb23`; every figure below is a
record number, base units when measured, read through the TEMPLATE, a bare
spec with no uri, so every viewer reads their own system and never a pin,
fact 19).
- `clamp6(s) = max(0, min(6, trunc(Number(s) || 0)))`; `tpl(v) = v.template || {}`.
  The old private `unitOf(v)` is gone: every caller reads `challengeUnit(v)`.
- `measure(v)` (private) → `FigureOpts?`: `o = goalFigureOpts(tpl, v.goal)` (07:
  a goal on a measured value, column or total, with its `field`); `o` → `o`;
  else `substrate === 'number' && isMeasured(tpl)` → `{}`; else nil (free
  text, a streak's days on a dataset, a count, time, a project).
- `daysClean(v)` (private) = `goal.type === 'limit' && !hasTarget(v)` (a limit
  of 0 reads the days clean, never an amount).
- `challengeMeasured(v)` (new export) = `!!measure(v) && !daysClean(v)`.
- `boundColumn(v)` (private): substrate `dataset`, `goal.key` truthy and basis
  `field` or `rollup` → the template's `fields` (field) or `rollups` (rollup)
  item with that key, or `{}` when it is gone (truthy: it is still bound);
  else nil.
- `countsEntries(v)` = `!boundColumn(v) && (substrate list or dataset, or
  goal.basis === 'count')`. **Changed:** a form's goal bound to a column or a
  total now reads that column's figure, never a count of rows (before, every
  dataset challenge counted rows).
- `movingGoal(v)` (private) = `boundColumn(v)` and `goal.basis === 'field'` and
  `isMovingField(tpl, col)` (`workout.js`: a workout's `moving` column,
  whole seconds): its figures read as a time challenge's.
- `workoutSport(v)` (private) = dataset ? `sportOf(tpl)` (`workout.js`: the
  template's sport entry, `WORKOUT_FALLBACK` for an unknown sport, nil when
  the template is not a workout) : nil.
- `challengeUnit(v)` (new export, was `unitOf`): time or `movingGoal` → `''`;
  `o = measure(v)` → `figureUnit(tpl, o)` ("km", "mi"); else
  `jsTrim(String((boundColumn ? boundColumn.unit : tpl.unit) || ''))`.
- `challengeFigure(v)` (new export, P9.2 and P9.3, D-30; the figure
  `challengeView.js#paceLine` prints, 2.25; not `friendsGroups.js#challengeFigure`,
  2.6) → `fig(n, x = {})`, a REAL record number (base units when
  measured) with its unit, as the rule and the board write it, and
  `fig.amount(n)`, the number it prints, so a rate's period is picked by
  what the reader reads. `abs(n) = |Number(n) || 0|`, `at(x, p) =
  jsRound(x * 10 ** p) / 10 ** p`:
  - countsEntries or a game: `k = x.places != null ? at(abs(n), x.places) :
    jsRound(abs(n))`; `k` whole → `workoutSport` ? `countWords(k, sport)`
    (`workout.js`, "12 runs", "1 swim") : `plural(k, one, many)` with a
    game's `match`/`matches`, a dataset's `row`/`rows`, else
    `entry`/`entries` (`plural` prints `k` raw, no grouping); else
    `${formatNum(k)} ${sport ? sport.plural : many}` ("1.1 runs": the JS
    takes the noun from `countWords(2, sport)` less its first word);
    `amount = abs`.
  - substrate `time` or `movingGoal` → `formatDurationPadded(jsRound(abs(n)))`
    (`places` ignored, "2h 30m"); `amount = abs(n) / 3600` (hours).
  - else `o = measure(v)`; `o` and not `daysClean` → `amount = n =>
    recordToDisplay(tpl, abs(n), o) ?? abs(n)` (07: the viewer's unit),
    `unit = figureUnit(tpl, o)`; else `amount = abs`, `unit =
    challengeUnit(v)`. `d = amount(n)`; `text = formatNum(at(d, x.places ??
    (d >= 100 ? 0 : 1)))`; `unit ? text + ' ' + unit : text` ("462 km",
    "17.9 km", "5.3"). `x.bare` (goalPace passes it) changes nothing here.

**The rule in words.**
- `fmtFor(v, kind)` returns a `(n) -> String`:
  - `kind === 'streak' || 'days'` → `formatNum(jsRound(Number(n) || 0))`;
  - substrate `time` or `movingGoal` → `formatDurationPadded(Number(n) || 0)`;
  - `o = measure(v)` and `daysClean` → `formatNum(jsRound(Number(n) || 0))`;
  - `o` → `Number(n)` finite → `measuredFigure(tpl, Number(n), { ...o, bare: true })`
    (07: the viewer's unit at its places, `"14.10"`, `"8.76"`) else `''`;
  - substrate `number` → `scale = min(3, clamp6(tpl.scale))`; `Number(n)`
    finite → `toLocaleFixed(Number(n), scale)` else `''`;
  - else → `formatNum(Number(n) || 0)`.

  JS `Number(null)` is 0 and `Number(undefined)` NaN, so `fmt(null)` reads
  `0.00` where `fmt(undefined)` reads `''` on the measured and number
  paths. Every caller here passes a finite number (`num(...)` is tested
  first), so the Swift closure's nil is JS `undefined`.
- `targetWords(v)` (private): `raw = Number(goal.targetValue)`; not finite or
  `<= 0` → `''`; countsEntries with a `workoutSport` →
  `countWords(trunc(raw), sport)` (`workout.js`: `"12 runs"`, `"1 swim"`);
  countsEntries → `plural(trunc(raw), dataset ? 'row' : 'entry', dataset ? 'rows' : 'entries')`;
  time or `movingGoal` → `formatDurationPadded(raw)`; `measure(v)` →
  `goalFigure(tpl, goal, raw, { trim: true })` when non-nil (07: `"100 km"`,
  `"62.14 mi"`, `"5,000 m"`); else `formatNum(fromStored(raw, boundColumn ?
  goalStoredScale(tpl, goal) : clamp6(tpl.scale)))` + `' ' + challengeUnit`
  when non-empty.
- `hasTarget(v)` = `Number(goal.targetValue) > 0`.
- `cadenceWords(c)` (private): `freq = c.frequency || 'daily'`;
  `times = max(1, trunc(Number(c.timesPerPeriod) || 1))`; per =
  `{daily: day, weekly: week, monthly: month, yearly: year}[freq] || 'day'`;
  `times > 1` → `${times} times a ${per}`; per day → `'Every day'`; else `Every ${per}`.
- `whatWords(v)` (first match; `unit` is `challengeUnit(v)`):

| Condition | Words |
|---|---|
| no `v` | `Track together` |
| substrate `project` | `Most steps done` |
| no `goal.type` | `Track together` |
| streak | `cadenceWords(goal.cadence)` |
| reach, `hasTarget` | `${direction === 'decrease' ? 'Get down to' : 'Reach'} ${targetWords(v)}` |
| reach, aggregation `mean`, not countsEntries | `Lowest average` (decrease) / `Highest average` |
| reach, decrease | `Least ${unit}` / `Lowest total` (no unit) |
| reach, countsEntries | `Most ${sport.plural}` (a workout: `Most runs`, `Most workouts`) / `Most rows` (dataset) / `Most entries` |
| reach, time or `movingGoal` | `Most time` |
| reach, `template.inputMethod === 'toggle'` | `Most days` |
| reach | `Most ${unit}` / `Most in total` |
| limit, no target | `Most days without` |
| limit | `Under ${targetWords(v)} a ${per}` (per from `goal.cadence.frequency`, default day) |
| range | `Stay in range` |
| otherwise | `Track together` |

- `ruleLine(v)` (each date by `saidDay`, here and in `ruleSentence`): both
  dates → `wholeMonth && !hasTarget` →
  `${what} in ${monthOf(start)}`; else `[from, to] = dayRange(start, end)`,
  `${what} between ${from} and ${to}`; only end →
  `${what} until ${dayMonth(end)}`; only start → `${what} from ${dayMonth(start)}`; neither → `what`.
- `ruleSentence(v, now)`: `month = start && end && wholeMonth ? ` in ${monthOf(start)}` : ''`;
  upcoming with a start → `${what}${month || (end ? ` until ${dayMonth(end)}` : '')}. Starts ${longDay(start)}.`;
  with an end → `${what}${month || (start ? ` from ${dayMonth(start)}` : '')}. ${ended ? 'Ended' : 'Ends'} ${longDay(end)}.`;
  else `${ruleLine(v)}.`
- `rowLine(v, now)` = `{ rule: ruleLine(v), when: whenWords(v, now), words: [rule, when].filter(Boolean).join(' · ') }`
  (D12's row subtitle in its two parts, so the row can keep the time whole
  on its own line; `words` is the line as it reads, what `rowSubtitle`
  returned before it was renamed). `ruleLine` of no goal is
  `Track together`, so `rule` is never empty.

**Colour and icon.**
- `hashLabel(key)`: `h = 0`; for each scalar `ch` of `String(key || '')`:
  `h = (h * 31 + firstUTF16Unit(ch)) >>> 0` (Swift `UInt32` with `&*`, `&+`);
  `LABEL_IDS[h % 6]` with `LABEL_IDS = ['brick','slate','mustard','moss','plum','kraft']`.
- `challengeColor(challenge, tracker = null)` =
  `labelOf(v.color) || labelOf(tpl.color) || (tracker ? labelOf(tracker) || 'grey' : hashLabel(challenge?.uri || v.name))`.
- `colorTrackerFor(challenge, tracker, trackers, spaceOf)`: tracker; else no
  substrate → null; else `compatibleTrackers(challenge, trackers, spaceOf)[0] || null`.
- `challengeEmoji(v, trackerEmoji = null)` = `goal.type === 'streak' && trackerEmoji ? trackerEmoji : TROPHY_EMOJI`
  (🏆, 05 2.7.5). It was `challengeGlyph(v, trackerGlyph)`, answering a glyph name and `'trophy'`, until D-37.

**Ranks.**
- `rankOrder(v)`: no goal type or project → `desc`; limit → `hasTarget ? asc : desc`;
  reach decrease → `asc`; range → `progress`; else `desc`.
- `rankRows(rows, v)`: key = `progress` (order progress) or `current`, via `num`;
  sort: both null → index; null last; equal → index; asc `ka - kb`, else `kb - ka`.
  Rank: `i === 0 || k !== prev || k == null` → `rank = i + 1` (ties share, `1, 2, 2, 4`; each null its own).
- `gapWords(ranked, v, fmt = fmtFor(v), unit = challengeUnit(v))`:

```
rows = the ranked rows whose current reads as a figure
i = index of you; none → ''; mine = num(rows[i].current)
u = unit && substrate !== 'time' ? ` ${unit}` : ''
o = u && !daysClean(v) ? measure(v) : null
gapText(a, b) = !o ? fmt(|a - b|)
              : displayNumberText(tpl, |(recordToDisplay(tpl, a, o) ?? 0) - (recordToDisplay(tpl, b, o) ?? 0)|, o)
rank 1: next = rows.find(j ≠ i && rank > 1) || rows.find(j ≠ i); none → ''
        other = num(next.current); gap = |mine - other|
        gap > 0 && next.rank > 1 ? `${gapText(mine, other)}${u} ahead of ${ordinal(next.rank)}` : `Level with ${ordinal(next.rank)}`
else:   above = last row before i with rank < rows[i].rank; none → ''
        other = num(above.current); gap = |other - mine|
        gap > 0 ? `${gapText(other, mine)}${u} to ${ordinal(above.rank)}` : `Level with ${ordinal(above.rank)}`
```

A measured gap (new) is the difference of what each figure reads as, never a
base gap converted: °F is affine, so a 2 °C gap reads `3.6 °F`, which
converting the gap through `recordToDisplay` would get wrong (`35.6`).
Whether two are level is still the record figures' (`gap > 0` on the stored
numbers). `displayNumberText` (07) prints the display number at the unit's
places. A caller passing `unit: ''` (a days board) gets no conversion.

A 1st that everyone on the board shares (`next` is then another rank-1 row)
reads `Level with 1st`, never a 2nd nobody holds; a shared 1st with a lower
rank behind it reads the gap to the next rank held (`3.0 km ahead of 3rd`).
On a progress board two rows can share rank 1 with different `current`s;
that also reads `Level with 1st` (the gap is not shown when `next.rank` is 1).
`fmt` and `unit` belong to the caller: on a board of days (a streak goal, or
`boardMeasure` `days`) both callers pass a days formatter and `unit: ''`
(Home's rail passes `homeModel.daysFmt`: `k = jsRound(Number(n) || 0)`, then
`` `${k} ${k === 1 ? 'day' : 'days'}` ``, no grouping),
through 05's `rankLine`, which is now `gapWords` plus a full stop; the
challenge page passes the same `daysFmt`). The default `fmt = fmtFor(v)`
would write a time challenge's days as seconds (`3s to 1st`), so a days
board must never rely on it.

**Standing.**
- `daysLogged(entries, v, now, { misses = false })`: `start = dayOf(startDate) || '0000-00-00'`,
  `end = dayOf(endDate) || '9999-12-31'`, `last = today < end ? today : end`;
  distinct `date` with `start <= date <= last`, skipping (unless `misses`)
  entries whose `value != null && Number(value) <= 0`; `{ done, of: windowDays(v, now).elapsed ?? done }`.
- `standingFor({ v, status, board, entries, now })` (first match):
  0. (new, first of all) `status?.stopped` → null (fact 20), even with a board;
  1. you on `board` and `board.length > 1` → `{ strong: ordinal(you.rank), rest: `of ${board.length}`, kind: 'rank' }`;
  2. streak goal with `entries` → `{ strong: String(done), rest: `of ${plural(of, 'day')}`, kind: 'days' }`;
  3. no status / indeterminate → null;
  4. project → `Number(current)` finite → `{ strong: String(current), rest: `of ${plural(Number(target) || 0, 'step')}`, kind: 'steps' }` else null;
  5. `cur = num(current)`; null → null; `o = measure(v)`;
     `days = !!o && status.unit === 'days'` (a measured challenge's days-clean
     figure is a count of days); `fmt = fmtFor(v, days ? 'days' : status.type)`;
     `unit = time ? '' : days ? 'days' : challengeUnit(v) || (countsEntries ? (workoutSport?.plural ?? (dataset ? 'rows' : 'entries')) : '')`;
  6. `hasTarget && status.type === 'reach'` → `target = o ? measuredFigure(tpl, tgt, { ...o, bare: true, trim: true }) : number ? formatNum(tgt) : fmt(tgt)`;
     `{ strong: fmt(cur), rest: `of ${target}${unit ? ' ' + unit : ''}`, kind: 'target' }` (`tgt = num(target) ?? 0`;
     `"14.10" "of 100 km"`, `"8.76" "of 62.14 mi"`);
  7. else `{ strong: fmt(cur), rest: unit, kind: 'total' }`.
- `boardMeasure(v)`: no goal type, or substrate not number/list → null; streak →
  `days`; not reach → null; list → `(!aggregation || 'sum' || basis 'count') ? 'total' : null`;
  number → `aggregation === 'sum' && basis !== 'count' ? 'total' : null`.
- `boardSelfValue(v, { status, entries, now })`: `status?.stopped` → null
  (new, first); `days` → entries ?
  `daysLogged(..., { misses: true }).done` : null; `total` → status not
  indeterminate ? `num(current)` : null; else null.
- `boardValue(v, status)` = `num(current)` null → `''`; else
  `fmtFor(v, measure(v) && status.unit === 'days' ? 'days' : status.type)(cur)`.
- `eyebrowFor({ space = false, visibility, count = null })`: `space ? 'Private group' :
  visibility === 'unlisted' ? 'Challenge by link' : 'Public challenge'`, then
  `count` truthy → ` · ${peopleWords(count)}`. Swift takes `atGroup:` too: `Group`, before the others (00 C-301).
- `boardNote(v, { days = false })`: `what` = project `Steps done`; streak →
  `days ? 'Days logged' : 'Streaks in days'`; time or `movingGoal` `Totals in hours and minutes`;
  countsEntries `Entries`; `challengeUnit` `Totals in ${unit}` (`Totals in mi`
  for an imperial viewer); else `Totals`; then
  `${what}, from each person’s tracker for this challenge.`
- `togetherWords(rows, v)`: `''` for no `v`, streak, range, `aggregation === 'mean'`,
  project; `vals = rows.map(r => num(r.status?.current ?? r.current))` non-null;
  none → `''`; `sum`; `u = time ? '' : challengeUnit || (countsEntries ? (workoutSport?.plural ?? 'entries') : '')`
  (a plain dataset also `entries` here; a workout `runs`); `o = daysClean ? null : measure(v)`;
  `figure = o ? formatNum(jsRound(recordToDisplay(tpl, sum, o) ?? 0)) : number ? formatNum(jsRound(sum)) : fmtFor(v, 'reach')(sum)`
  (a measured sum in the viewer's unit, whole: `214 km together`, `133 mi together`);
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
- `groupLine({ members = null, together = '', running = '' })` =
  `[members ? memberWords(members) : '', together || running].filter(Boolean).join(' · ')`.

**Joining.**
- `joinable(v, now)` = `!!v.substrate && phaseOf(v, now) !== 'ended' && substrate !== 'game'`.
- `notInvited(challenge, viewerDid)`: a space challenge → false; `allow` =
  allowlist array; `allow.length > 0 && !(viewerDid && allow.includes(viewerDid))`.
- `actionWords(main, name)`: no `main.label` → `''`; `n = jsTrim(name)`; `!n` or
  label contains `n` or kind `milestone`, `support` or `library` (`Add a book`,
  `Log a film`, since 2027-01-01) → label; kind start/stop/unarchive →
  `${label} ${n}`; label `Add a note` → `Add a note to ${n}`; `Pick one` →
  `Pick one for ${n}`; `Write an entry` → `Write in ${n}`; else `${label}: ${n}`.
- `qualifyWords(challenge, tracker)`:
  `What you log in ${name}${start ? ` from ${dayMonth(start)}` : ''} counts, so you log once. ${where}${how}, so it qualifies.`
  with `name = tracker.value.name || 'this tracker'`, `where = space ? 'It’s in this group' : 'It’s public'`,
  `o = measure(v)`, `dim = o ? measureFor(tpl, o)?.dimension : null`, `u = challengeUnit(v)`,
  `how = dim ? ` and measures ${DIMENSIONS[dim].label.toLowerCase()}` : u ? ` and uses ${u}` : ' and is set up the same way'`
  (new: a measured challenge matches on what is measured, whatever unit each
  person reads: `It’s public and measures distance`; `weight` for mass, 07's
  `MeasureDimension.label` lowercased).
- `copyWords({ alsoAsks = '' })`: `'Starts empty, set up exactly like everyone else’s.'`
  + (alsoAsks ? ` Your check-in would ask for it as well as ${alsoAsks}.` : '').
- `boardScope(v)` (private): `u = challengeUnit(v)`; streak → `your days`; time
  or `movingGoal` → `${Month} time` when whole month else `your time`; unit →
  `${Month} ${unit}` / `your ${unit}`; else `your progress`.
- `joinSentence(challenge)`: space →
  `Joining shows your name and ${scope} to the group’s members. Leave any time; what you log stays yours.`;
  else `Joining is public: your name and ${scope} show on the board. Leave any time; what you log stays yours.`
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

- `sourceTrackers(trackers)`: not read only (archived or past a free limit),
  substrate in `CHALLENGE_SUBSTRATES`. One that fills itself in (a `connection`:
  Books, Films, From another app) is among them since 2027-01-01, as it was
  always able to join one; its template never carries the connection.
- `sourceNote(tracker)` (2027-01-01) = `hasConnection(tracker) ? 'Anyone who joins with a
  new tracker logs it by hand.' : ''`, said under it once it is picked.
- `metricOf(draft, trackers)`: source `tracker` → found by `trackerUri` →
  `out = { substrate, inputMethod: inputMethod || null, unit: jsTrim(unit || ''), scale: clamp6(v.scale), rating: v.rating || null }`;
  (new) `dim = measureFor(t)?.dimension` → `out.unit = base.unit`, `out.scale =
  base.scale`, `out.dimension = dim` (`base = measureFields(dim)`; unit and
  scale keep their places, `dimension` appended); `isWorkout(t)` →
  `out.entryMode = 'workout'`, and `out.sport = storedSportOf(t)` when
  non-empty (only the words read these; `challengeFields`' template comes from
  `templateFromTracker`); not found → null; source `scratch` → kind found →
  (new) `inputMethod === 'value' && isDimension(d.dimension)` →
  `{ substrate, inputMethod, unit: base.unit, scale: base.scale, rating: null, dimension: base.dimension }`
  (only an amount measures, never a counter); else
  `{ substrate, inputMethod, unit: (value|counter) ? jsTrim(d.unit || '') : '', scale: value ? clamp6(d.scale) : 0, rating: null }`; else null.
- `metricSpec(m)` (private) = `{ inputMethod: 'value', dimension: m.dimension }`
  (a bare spec: the viewer's system, never a pin); `metricUnit(m)` (private) =
  `m.dimension ? figureUnit(metricSpec(m)) : m.unit`.
- `winOptions(m)`: none or project → `[]`; `daily = { id: 'daily', title: 'Every day', description: 'The longest run of days wins.' }`;
  number toggle → `[daily, { id: 'most', title: 'Most days', description: 'The most days done wins.' }]`;
  number rating → `[{ id: 'average', title: 'Highest average', description: 'The best average wins.' }, daily]`;
  else `[{ id: 'most', title: most, description: 'The biggest total wins.' }, { id: 'reach', title: 'Reach a target', description: 'Everyone aims for the same figure; the board shows who is closest.' }, daily]`
  with `most` = time `Most time`; list `Most entries`; dataset → `sportOf(m)` ?
  `Most ${sportOf(m).plural}` : `Most rows`; `metricUnit(m)` `Most ${metricUnit}`
  (`Most km`, `Most mi`); else `Most in total`. (`sportOf(m)` reads the metric's
  `entryMode` and `sport`, so a plain form's metric reads `Most rows`.)
- `targetKind(m)` = time `hours`; list/dataset `count`; else `amount`.
- `metricTarget(m)` (new export) → `{ unit, step, decimals }`: `m.dimension` →
  `spec = metricSpec(m)`, `{ unit: figureUnit(spec), step: figureStep(spec), decimals: figureDecimals(spec) }`
  (07; `{ km, 0.1, 2 }`, `{ mi, 0.1, 2 }`, `{ kg, 0.1, 1 }`, `{ °C, 0.1, 1 }`);
  else `scale = clamp6(m?.scale)`, `{ unit: m?.unit || '', step: scale ? 1 / 10^min(scale, 2) : 1, decimals: null }`
  (`decimals` nil: the field's own).
- `goalForWin(win, m, target)`: no `m` or `win` → nil; `daily` →
  `{ type: 'streak', cadence: { frequency: 'daily' } }`; `average` →
  `{ type: 'reach', basis: 'value', aggregation: 'mean', direction: 'increase' }`;
  base `g` = counts → `{ type: 'reach', basis: 'count' }`; time →
  `{ type: 'reach', aggregation: 'sum', direction: 'increase' }`; else
  `{ type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' }`.
  `reach`: `t = Number(target)`; not finite or `<= 0` → `{ ...g, targetValue: 0 }`;
  else `targetValue = time ? jsRound(t * 3600) : counts ? trunc(t) : m.dimension ? displayToStoredNumber(metricSpec(m), t) : toStored(t, m.scale || 0)`
  (new: a measured target is typed in the viewer's unit and stored in the
  base: 100 km → `100000000`, 100 mi → `160934400`, 10 lb → `45359`).
  Key order matters for JSON equality tests: `type, basis?, aggregation?, direction?, cadence?, targetValue?`.
- `scratchTemplate(m)`: number → `{ inputMethod }` + `unit` when truthy + `scale`
  when truthy + `dimension` when truthy (new); else `{ inputMethod }`.
- `defaultDates(now)` = `{ start: dayKey(now), end: dayKey(make(y, m, d + 29)) }` (local).
- `emptyDraft(now)` (key order kept):
  `{ source: null, trackerUri: null, kind: null, unit: '', scale: 0, dimension: null, win: null, target: '', name: '', start, end, where: 'public', group: null, groupName: '', invitees: [], takePart: true }`
  (`dimension: null` new, after `scale`).
- `draftProblem(draft, { trackers, now, step = 'all' })`: steps =
  `all ? ['what', 'rules', 'who'] : [step]`; checks in order:
  - what: `!source` → `Pick what it counts.` (source); source tracker and no
    metric → `Pick one of your trackers.` (tracker); scratch and no metric →
    `Pick what it counts.` (kind);
  - rules: wins non-empty and `win` not among them → `Pick how it’s won.` (win);
    `win === 'reach'` → `targetProblem(m, target)` (target): the typed figure
    (`typedNumber`, 04 §2.12.1, at the figure's places) not above 0 → `Set a target
    above 0.`; one counted in entries, or a number with no decimals and no
    measure, not whole → `The target is a whole number, 1 or more.`
    (`WHOLE_TARGET`); one that would be stored as 0 → `Set a target above 0.`;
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
  `'Take part with a tracker set up for it'`; no tracker → no description;
  `how = hasConnection(tracker) ? 'you log by hand' : 'set up the same way'` (2027-01-01); in a space →
  `${name} is in a private space, so a new one ${how} counts for you${group ? ' in the group' : ''}.`;
  not group and not public → `${name} is off your profile, so a new public one ${how} counts for you.`;
  group → `${name} isn’t in the group, so a new one ${how} counts for you there.`; else ''.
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
  no norm): deciding the gate needs **your** follow of the owner, which only
  the store's own follows hold (so it can be unknown after a failed first load).
- `FOLLOWS_UNKNOWN` (verbatim; the line under a card or a thread whose gate
  waits for your follows, `cardGate` and the thread):
  `failed: 'Likes and replies wait for who you follow, which couldn’t be loaded.'`,
  `offline: 'Likes and replies wait for who you follow, which loads when you’re back online.'`.
- `FOLLOW_WAITS` (verbatim; Follow's toast while your follows are unknown, the
  profile's Follow button, 13):
  `failed: 'Who you follow couldn’t be loaded.'`,
  `offline: 'Who you follow loads when you’re back online.'`.
  Neither table has a `wait` (or `known`) entry: a load still on its way says
  nothing.
- `engagementBlockedReason(mode)` (normalized): followers →
  `Only followers can respond here.`; following →
  `Only people the owner follows can respond here.`; mutuals →
  `Only mutuals can respond here.`; nobody → `Responses are turned off here.`; else `''`.

**`canEngage({ ownerDid, viewerDid, mode = 'everyone', rel = null })`**:

```
m = norm(mode) || 'everyone'
!viewerDid                       → false            // signed out: nothing, whatever the mode or rel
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

Signed out (`viewerDid` nil or `""`): **no mode passes**, unknown and
missing included, even with every edge true and even when `ownerDid` is nil
too (never "the owner always can"): a like or a reply is a record in the
viewer's own repo (D-22, P6.19's public pages). The owner (`viewerDid ===
ownerDid`, both non-empty): every mode passes, `nobody` included. `ownerDid`
nil with a viewer: as the table (not "owner").

**`likeCountWithLocal(item, likes, uri = item?.uri, { known = true, unliked = null })`**:

```
theirs = !known && !!item?.likedByMe && !unliked?.has(uri)
liked  = !!uri && (likes.some(l => l?.value?.subject === uri) || theirs)
delta  = (liked ? 1 : 0) - (item?.likedByMe ? 1 : 0)
→ { liked, count: max(0, (Number(item?.likeCount) || 0) + delta) }
```

`known` false (the store has not read your likes this session) takes the
AppView's `likedByMe` as yours rather than reading a missing local like as
an unlike; `unliked` (the subjects you took back this session) lets go of
it; a local like made after the unlike counts again. With `known` true the
function is what it was, and `unliked` is ignored.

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
  non-account needs a `uri` that is an address, public or in a space
  (`isAtUri`, 01 §3.4).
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

- `NS_CHALLENGE = 'app.ethogram.challenge'`, `NS_ENTRY = 'app.ethogram.entry'`
  (literal; mirror `TRACKER_COLLECTIONS`).
- `TYPE_WORD = { challenge_invite: 'Invite', challenge_join: 'Join', follow: 'Follow', like: 'Like', comment: 'Reply', referral: 'Referral', group_invite: 'Invite', group_admitted: 'Group', group_requests: 'Group' }`.
- `notificationTime(n)` = `new Date(n?.indexed_at || n?.created_at || 0).getTime()`:
  ms, `0` when both are falsy, `NaN` when the string does not parse.
- `textFor(n)`: `who = actor_handle ? '@' + handle : 'Someone'`; invite →
  `${who} invited you to “${record.name || 'a challenge'}”`; join →
  `${who} joined your challenge`; follow → `${who} followed you`; like →
  `${who} liked your entry`; comment → `${who} replied: ${record.text || ''}`;
  referral → `${who} joined through your invite`; else `${who} sent you a notification`.
- The rows the app makes itself about an Atmosphere Group
  (`atgroups.js#groupNotifications`, Swift `AtGroups.notificationRows`): the
  actor is the group, and `group_name` its name. `group_invite` →
  `${group_name || 'A group'} invited you to join`; `group_admitted` →
  `You’re in ${group_name || 'the group'}`; `group_requests` →
  `${waitingWords(record.count)} to join ${group_name || 'your group'}`, with
  `waitingWords` `One person is waiting` or `${n} people are waiting`.
- `targetFor(n)`: one of those three → `{ kind: 'group', ref }`, the group's
  handle, else its DID, or null with neither. Follow/referral → `{ kind: 'profile', did, handle: || null }`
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
  loading → `{ false, '', '', '' }`; `c > 0` → `{ true, c.toLocaleString() (formatNum in the device locale), c === 1 ? 'person' : 'people', '' }`;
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
(`APP_NAME = 'Ethogram'`, re-exported here; `TAGLINE = APP_TAGLINE =
'Track anything in your life, alone or with friends.'`). In Swift they are
`AppInfo.name` and `AppInfo.tagline` (01), read, never copied, so the name
(D-14) is on every post and card at once. Below, `${APP_NAME}` stands for
that name; a card title reads `Run · Ethogram`.
`TAIL = 'Your records stay in your own account.'` (inline in the JS).

**`logPostText({ trackerName, kind, valueText, streak, note, custom, includeStreak = true, event = 'log', period = '', total = false })`**:

```
lines = []; custom trimmed non-empty → lines.push(trimmed custom)
name = trackerName || 'my tracker'; figure = includeStreak !== false
val = figure && valueText ? valueText : ''; when = val && period ? ` ${period}` : ''
event goal   → `Hit my goal on ${name}${when}${val ? `: ${val}` : ''}.`
event record → `New best on ${name}${val ? `: ${val}` : ''}.`              // period never shown
event streak → figure && streak ? `${streak}-day streak on ${name}.` : `Kept my streak going on ${name}.`
kind time    → head = val ? `${val} of ${name} today` : `Logged time on ${name} today`; figure && streak >= 2 → += ` · ${streak}-day streak`
kind list    → `New entry in ${name}${note ? `: “${collapseWS(note) trimmed, utf16Prefix 140}”` : ''}`
kind project → `Milestone done on ${name}${val ? ` (${val})` : ''}.`
else         → head = !val ? `Logged ${name}` : when ? `${name}${when}: ${val}` : total ? `${name} so far: ${val}` : `Logged ${name}: ${val}`
               figure && streak >= 2 → += ` · ${streak}-day streak`
lines.join('\n')
```

Note: the list snippet is `.slice(0, 140)` (UTF-16) without an ellipsis.

**`logCardEmbed({ link, trackerName, event = 'log', valueText, streak, image, period = '', nameOnly = false })`**:
`name = trackerName || 'My tracker'`; title `${name} · ${APP_NAME}`, goal →
`Goal reached: ${name}`, record → `Personal record: ${name}`, streak →
`nameOnly || !streak ? `Streak: ${name}` : `${streak}-day streak: ${name}``;
`val = nameOnly ? '' : valueText`; description `val ? `${val}${period ? ` ${period}` : ''} · ${TAGLINE}` : `${TAGLINE} ${TAIL}``.

**`accountabilityPost({ name, substrate, event = 'log', figure = {}, note, share = null, handle, ref, to = '/' })`**:

```
nameOnly = share?.includeStreak === false
title = jsTrim(String(name || '')) || 'My tracker'
{ valueText = '', period = '', total = false, streak = 0 } = figure || {}
og = [kind: event, title, handle: handle || nil, subtitle: 'Public accountability in the Atmosphere']
if !nameOnly: event streak && streak → value String(streak), unit 'days'; else valueText → value period ? `${valueText} ${period}` : valueText
link = shareUrl(og + [ref: ref || nil, to])         // ref last after stripping (2.0.5)
message = logPostText({ trackerName: name, kind: substrate, valueText, period, total, streak, note, event, custom: share?.message, includeStreak: !nameOnly })
embed = logCardEmbed({ link, trackerName: name, event, valueText, period, streak, nameOnly })
{ message, embed, link, ogImageUrl: ogImageUrl(og) }
```

`trackerName` is the **untrimmed** `name` (a blank name `"  "` prints as is in
the message and the card title; only the OG title falls back to `My tracker`).

**Legacy (kept, still exported):** `challengeInviteText({ challengeName, unit, goalType })` =
`I started a league on ${APP_NAME}: “${name || 'a league'}”. Come compete for ${how}.`,
`how` = streak `the longest streak`, limit `staying under the cap`, unit
`the most ${unit}`, else `the top spot`; `challengeCardEmbed({ link, challengeName, description })`
= title `${challengeName || 'League'} · ${APP_NAME}`, description
`description || 'Join this league and track together in the Atmosphere.'`.
The new UI uses the private `challengeInviteMessage` / `challengeInviteEmbed`,
identical with `challenge` for `league` (`“a challenge”`, `Challenge · ${APP_NAME}`,
`Join this challenge and track together in the Atmosphere.`).

- `referralInviteText()` = `I’m tracking my habits and goals on ${APP_NAME}, an open app in the Atmosphere where your data stays yours.`
  (with the placeholder: `I’m tracking my habits and goals on Ethogram, an open app in the Atmosphere where your data stays yours.`).
- `inviteCardEmbed({ link, handle })`: `who = handle ? '@' + handle minus leading @ : ''`;
  title `collapseWS(`Join ${who} on ${APP_NAME}`)` trimmed (`Join on Ethogram` without a handle);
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
`{ kind: 'challenge', message: challengeInviteMessage({ challengeName: v.name, unit: figureUnit(v.template || {}), goalType: v.goal?.type }), mentions: cleanMentions(mentions), embed: challengeInviteEmbed({ link, challengeName: v.name, description: v.description }), link, ogImageUrl: ogImageUrl(og), subject: challenge?.uri || nil }`.
(changed: `unit` is `figureUnit(template)`, 07: composed once for everyone in
the inviter's units, `"Come compete for the most mi."`; a free-text template
reads its unit as stored, untrimmed, as before (`' km '` → `Come compete for
the most  km .`). `rankDescriptor` in the subtitle reads the same way, 2.23.)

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
- **`datasetShareLine(tracker, rows = [])`** (new export): a form's answer as
  one line of the summary's post (the check-in summary, 11, builds the
  answer's `text` with it). Every figure reads from each row's PUBLIC value
  (08's `broadcastValue`, never the joined row), fact 18:

```
list = Array.isArray(rows) ? rows : []; empty → ''
isWorkout(tracker) → workoutShareLine(tracker, list)
namer = namingField(tracker.value.fields || [])                     // 04 dataset.js
inSpace(tracker) || (namer && !fieldOnBroadcast(tracker, namer)) → pluralize(list.length, 'row')   // "2 rows"
names = list.map((e, i) => { fv = (broadcastValue(tracker, e)?.fields || []).find(x => x?.key === namer?.key)
                             jsTrim(String(fv?.text || fv?.choice || '')) || `Row ${i + 1}` })
→ [...new Set(names)].join(', ')                                     // each name once, first-seen order

workoutShareLine(tracker, list):
  sport = sportOf(tracker); count = countWords(list.length, sport)   // workout.js: "2 runs", "1 run"
  col = tracker.value.fields.find(f => f?.key === 'distance')
  inSpace(tracker) || !col || !fieldOnBroadcast(tracker, col) → count
  read = list.map(e => rowReading(tracker, { value: broadcastValue(tracker, e) || {} })).filter(Boolean)
  far = read.filter(r => r.distance > 0 && r.distanceText); none → count
  list.length === 1 → r = far[0]; !sport.past → r.text
                      else `${sport.past} ${r.distanceText}${r.movingText ? ` in ${r.movingText}` : ''}`
  total = Σ far.distance                                              // record numbers, base metres
  text = measuredFigure(tracker, total, { field: 'distance' }); !text → count
  → `${sport.past ? sport.past + ' ' : ''}${text} across ${count}`
```

  `"Ran 10.2 km in 52:10"`, `"Ran 15.2 km across 2 runs"`, `"Swam 1,500 m in
  28:00"`, `"Rode 24.3 km in 1:00:00"`, imperial `"Ran 6.34 mi in 52:10"`; a
  sport the app doesn't know has no `past`, so one row reads its row figure
  (`"10.2 km · 52:10 · 5:07 /km"`) and several `"15.2 km across 2 workouts"`.
  A moving time that is not public drops `" in 52:10"` (`rowReading` reads
  only what `broadcastValue` kept); a distance that is not public, or in a
  space, or no row saying how far, posts the count. The composer is the
  owner, so the post is composed once in the owner's units with their pin
  (D-25). `isWorkout`, `sportOf`, `countWords`, `rowReading` (`{ distance,
  distanceText, movingText, text }`) are `workout.js`'. Swift (09's
  `Workout`, C-183): `Workout.isWorkout(tracker)` and
  `Workout.rowReading(tracker, fields:viewer:)` through the `TrackerRef?`
  overloads; the sport is resolved once, `let sport =
  Workout.sportEntry(of: tracker)` (the fallback has no `past`), and the
  count is `Workout.countWords(Double(list.count), sport)`.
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
  og `[kind: 'log', title, subtitle: names ? clip(names.join(' · '), 120) : nil, handle, ...summaryRoute(shown)]`
  (new: `route` then `color` after `handle`, both or neither);
  link to `to || profileSharePath` (the same `og` keys, then `ref`, then `to`); embed title `${title} · ${APP_NAME}`, description
  `names ? `${clip(names.join(', '), 200)}. ${TAGLINE}` : TAGLINE`;
  `omitted` nil when empty; `omittedAll: shown.isEmpty ? true : nil`.
  An answer may now carry `route` (a workout's PUBLIC route polyline, its
  public entry's, 08's `broadcastRoute`; never a part's).
- `summaryRoute(shown)` (private, new): `routed = shown.filter(a => typeof
  a.route === 'string' && a.route && routeVisibility(a.tracker) === 'public')`
  (08: the tracker's routes still Public in effect); `routed.length !== 1` →
  `{}`; `route = ogRouteParam(routed[0].route)` (2.21); `route` → `{ route,
  color: colorIdOf(routed[0].tracker) }` (`trackerGlyph.js`, specified by 05;
  Swift `TrackerLabels.colorIdOf(tracker).rawValue`: C-23 makes `colorIdOf`
  return a `TrackerLabel`, `.grey` when unlabelled, so the param is a label
  id or `grey`),
  else `{}`. No answer with a route, or more than one, and the
  summary's params are exactly as before. The post's words never carry a
  route, and nor does any other payload here (`accountabilityPost` and
  auto-share, boards, charts, invites).
- `referralInvitePayload({ session, to = '/' })`: `ref = refOf(session)`; none → nil;
  og `[kind: 'referral', title: `Join ${handle ? '@' + handle : 'me'} on ${APP_NAME}`, subtitle: TAGLINE, handle]`
  (the brackets of the placeholder encode as `%5B`/`%5D` in the link);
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
- `composeBlocker({ payload, message, mentions, online = true, signedIn = true })`
  in order: space → `{ space, 'This is in a private space, so it can’t go on Bluesky.' }`;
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

- `clip`, `APP_NAME` and `APP_TAGLINE` are 2.16's: a board's card ends with the
  sentence every card ends with.
- Every `widgetTile` call takes the `now` the tile drew with (a new trailing
  `now = new Date()` on all four functions), so the post says what the
  person was looking at. In Swift every `ShareBoard` function that draws a
  tile takes that same `now`, with `cal`, `locale` and `viewer` (3.10).
- **`chartHeldBack(widget, tracker, entries = [])`** (new export): is a chart of
  a PUBLIC tracker held back from a post because its figure would read
  something that is not public (fact 18)?

```
!widget || !tracker → false
type = widget.value.type || 'line'; cfg = widget.value.config || {}; reads = []
basis = cfg.basis || 'count'
basis 'field' && cfg.fieldKey  → !fieldOnBroadcast(tracker, cfg.fieldKey) → true; reads.push(cfg.fieldKey)
basis 'rollup' && cfg.fieldKey → inputs = rollupInputs(tracker, cfg.fieldKey)
                                 rollupVisibility(tracker, cfg.fieldKey).visibility !== 'public'
                                   || !inputs.every(f => fieldOnBroadcast(tracker, f)) → true
                                 reads.push(...inputs.map(f => f.key))
NO_GOAL_LINE = { 'stat', 'distribution', 'heatmap' }
readsGoal = leadStat(tracker, type, cfg) === 'rate' || (!!cfg.showGoal && !NO_GOAL_LINE.has(type))
readsGoal → !goalOnBroadcast(tracker) → true; reads.push(...goalInputs(tracker).map(f => f.key))
reads empty → false
→ entries.some(e => partKeysOf(e).some(k => reads.has(k)))     // a row keeps a column it reads in its part
```

  The fieldPrivacy names are 08's (`partKeysOf` is `FieldPrivacy.partKeys(of:)`);
  `leadStat(tracker, type, cfg)` is 05's (`dashboard.js`, now exported: the
  tile's lead figure, `'rate'` the rate the goal was met). The last line
  catches a column made public after rows were written: the figure would be
  worked out from a part. False for every chart of a tracker with no column
  visibility and no part (anything but a form reads no column).
- `chartShareable(widget, tracker, entries, now)`: both, `shareableTracker(tracker)`,
  (new) `!chartHeldBack(widget, tracker, entries)`,
  `m = widgetTile(widget, tracker, broadcastRows(tracker, entries), now)` not `missing` and `jsTrim(String(m.value || ''))` non-empty.
  (new) Every `widgetTile` call in this file passes `broadcastRows(tracker,
  entries)` (08: each row's public values, never the joined row), not
  `entries`; `chartHeldBack` itself reads the raw `entries` (it needs their
  parts). And every one builds its tile for others (`forOthers`; Swift
  `viewer.forOthers`), so a chart's post is in American English (00 C-274).
- `chartLine(widget, tracker, entries, now)` =
  `${clip(m.heading, 40)}: ${clip(value, 30)}${m.note ? ` (${clip(m.note, 40)})` : ''}`
  with `value = jsTrim(`${m.value}${m.unit ? ' ' + m.unit : ''}`)`.
- `chartSharePayload({ widget, tracker, entries, session, now })`: not shareable → nil;
  `widgetSharePayload({ heading: m.heading, headline: { value: m.value, unit: m.unit || nil, sublabel: m.note || nil }, session, tracker })`.
- `boardSharePayload({ dashboard, widgets, trackers, entriesByTracker, session, now })`:
  no dashboard or in a space → nil; `name = boardName(dashboard)`; charts =
  `boardCharts(dashboard, widgets)` each with its tracker (`w.value.tracker`) and
  entries; `shown` = shareable ones; none → nil; `omitted` = unique names
  (`jsTrim || 'A tracker'`) of charts whose tracker exists and is not shareable
  or (new) `chartHeldBack(c.w, c.tracker, c.entries)` (a chart whose tracker is
  gone is neither shown nor named);
  `message = fitPostLines({ head: `${name}:`, lines: shown.map(chartLine) })`;
  `headings` = unique tile headings of `shown` (tiles over `broadcastRows`); og
  `[kind: 'log', title: name, subtitle: clip(headings.join(' · '), 120), handle]`;
  link `shareUrl(og + [ref: handle || did, to: profileSharePath(session)])`;
  embed title `${name} · ${APP_NAME}`, description `${clip(headings.join(', '), 200)}. ${APP_TAGLINE}`;
  `{ kind: 'log', message, embed, link, ogImageUrl, subject: dashboard.uri || nil, omitted: nil when empty }`.

### 2.19 `shareLog.js`

- `goalPeriodWords(goal)`: needs `scope === 'current'`; day `today`, week
  `this week`, month `this month`, rolling `in the last ${Number(rollingWindowDays) || 7} days`; else `''`.
- `withUnit(n, unit) = formatNum(n) + (unit ? ' ' + unit : '')`.
- **A post's figures are in American English** (2026-12-26, 00 C-274): the
  whole of `logShareFigure` runs inside `format.js#forOthers`, and in Swift
  every figure below, `withUnit`'s and "x of y"'s too, prints in
  `viewer.forOthers.locale`. Its dates ("since 1 Jan") stay the writer's.
- **`logShareFigure(tracker, entries, { valueScaled = null, now })`**
  → `{ valueText: '', period: '', total: false, streak: 0 }` by default:

```
number:
  valueScaled != null → valueText = measuredFigureStored(t, valueScaled) ?? withUnit(fromStored(valueScaled, scale), unit); return
  goal streak → streak = habitStreak(entries, habitPeriod(t), habitTarget(t), now); return
  s = deriveGoalStatus(t, entries, { now }); indeterminate or current null/non-finite → return
  u = s.unit || unit
  measured = s.unit !== 'days' && isMeasured(t)                         // new: a limit of 0 counts clean days
  mf(n, o) = measured ? measuredFigure(t, n, o) : null                  // new (07)
  goal reach: agg = aggregation || 'latest'
     sum  → Number(s.target) > 0 → valueText = measured ? `${mf(s.current, { bare: true })} of ${mf(s.target, { trim: true })}`
                                                        : `${formatNum(s.current)} of ${withUnit(s.target, u)}`
            else → valueText = mf(s.current) ?? withUnit(s.current, u)
            since = countFromDay(goal, 'sum', t)                        // P9.3: 04 goals.js, a day key or ''
            period = goalPeriodWords(goal) || (since ? `since ${dayText(since, now)}` : '')   // dayText: 04 goalPace.js
            total = !period
     mean → valueText = `${mf(s.current) ?? withUnit(s.current, u)} avg`; period = goalPeriodWords(goal)
     else → valueText = mf(s.current) ?? withUnit(s.current, u)
  other → valueText = mf(s.current) ?? withUnit(s.current, u)
time:
  goal streak → streak = habitStreak(dailyItemCounts(entries), habitPeriod(t), habitTarget(t), now)
  valueScaled != null → valueText = formatDuration(valueScaled); return     // UNPADDED "1h 6m"
  secs = dailyDurationTotals(entries).find(date === local today)?.value || 0
  secs > 0 → valueText = formatDuration(secs)
list, dataset, game, project → defaults
```

**A total counting from its start** (P9.3, D-30) says from when. The
goal engine already counts only from the start day (04 §2.6.5:
`deriveGoalStatus` gives the tracker to `deriveReach`), so the figure is
the figure since then, and `period` names the day:
`Books since 1 Jan: 7 of 24 books` (the post, 2.16's `logPostText`),
`14.1 of 20 km since 12 Oct` (the card's description and the OG
`value`). Only a total with no window and no start is `total` ("so
far"). The goal's post (2.16's `event goal`: 02's auto-share when the
goal is met, 02 §5.15) puts the same period after the name: `Hit my
goal on Pages since 1 Dec: 3 of 3.` (en-US `since Dec 1`), its card
`Goal reached: Pages`, `3 of 3 since 1 Dec · Track anything in your
life, alone or with friends.`. A goal counting every entry has no period there
(`Hit my goal on Steps: 5 of 3.`; `event goal` never reads `total`),
and a record (`valueScaled`) none (`New best on Run: 10.2 km.`).

- `countFromDay(goal, 'sum', t)` is `''` unless the goal is a `reach`
  with `countFrom === 'start'` and no `scope === 'current'`; else
  `stampDay(goal.startDate)`, or with no `startDate` the tracker's
  `createdAt` day (`stampDay` reads a noon-UTC stamp as its date and any
  other ISO as the reader's local day, so a `startDate` written at local
  midnight reads as that day to a reader in the writer's zone; 5.17's
  vectors are London's).
- A window wins: a goal with `scope: 'current'` and a period says its
  period ("this week") and `countFromDay` is `''` anyway. The lexicon's
  four periods (`day`, `week`, `month`, `rolling`) all have words; a
  `scope: 'current'` with any other period (`'year'`, not a valid record)
  windows nothing in the engine (every entry) and is `total` ("so far").
- `since` is a day key, and the engine compares it with the entries'
  dates as strings. A `startDate` the noon pattern reads but no calendar
  holds (`2026-13-45T12:00:00Z`, not a lexicon `datetime`) gives
  `dayText` `''`, so the period is `since ` with no day after it, in the
  JS and the port alike (a record no valid write makes). A noon stamp on
  a day V8 rolls (`2026-02-30T12:00:00.000Z`) reads `since 2 Mar` in
  both, since 04 §2.12.1's `parseDayKey` rolls it as V8 does. Any other
  instant V8 rolls (`2026-02-30T00:00:00.000Z`) is `''` from Swift's
  `stampDay` (04 §2.12.1; C-115, C-180), and so is a number or a form
  01's `JSDate` refuses (`5`, `'2026-10'`, `'2026/10/18'`, which V8 reads
  as 1 May 2001, 1 Oct and 18 Oct in London). Swift then counts from the
  tracker's `createdAt` day and names it, where the JS counts from the
  day V8 reads (2 Mar for the instant) and names that (5.17); no writer
  of this app stores one.
- `dayText(day, now)` (04 §2.21.9) is the day's
  `toLocaleDateString(undefined, { month: 'short', day: 'numeric' })`,
  with `year: 'numeric'` when its year is not `now`'s: en-GB `1 Jan`,
  `1 Dec 2025`; en-US `Jan 1`, `Dec 1, 2025`. The device locale (the
  composer's), never en-US by rule.
- Only the `sum` branch reads it: a `mean` keeps `goalPeriodWords` alone
  (no "since"), and `latest` and the other goals have no period.

(new) A measured amount prints through 07: the post is composed once for
everyone in the composer's units (D-25), and the composer is the tracker's
owner, so the viewer is the owner's and their pin is honoured (`"14.10 of 20
km"`, `"10.20 km"`, imperial `"8.76 of 12.43 mi"`, `"6.34 mi"`). The status's
figures are record numbers (base units). A form, a workout included, posts
no figure here (`"Logged Running"`), and its share triggers are cadence only,
so nothing private can reach an auto-share post; any later figure for a form
must read only public inputs from `broadcastRows` (the web's TRAP note).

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
  (`AppConfig.webAppURL`'s absolute string, trailing `/` stripped), `""`
  when unset (in the app a configuration error, C-35; fact 17).
- `ogImageUrl(params)` = `${origin}/api/og?${qs(params)}`.
- `shareUrl({ ref, ...params })` = `${origin}/s?${qs({ ...params, ref: ref ? String(ref) minus one leading '@' : undefined })}`.
  `qs` per 2.0.5; `ref` is last.
- `buildAppLink({ ref, path = '/', params = {} })`: `usp` with `ref` first
  (minus `@`) when truthy, then `params` (skipping null and `''`); `p = path`
  with a leading `/` added when missing; `${origin}${p}${qs ? '?' + qs : ''}`.
  Used by `referralService.inviteLink`. `usp.set` replaces a repeated key
  (a `ref` in `params` would win over the referrer); no caller passes one
  (`buildInviteLink` is its one caller, with Friends' and Invites' params),
  so the port's ordered list gives the JS's output for every call (settled
  by the fold).
- The display fields are `kind, title, subtitle, value, unit, handle`, and
  (new, P8.6) `route` and `color`, which only the check-in summary sends
  (2.16's `summaryRoute`). `hue` is gone: nothing here sends it, and both web
  functions accept and ignore it from older links (`/s` no longer copies it
  into its `og:image`). `value` and `unit` arrive as display text already in
  the sharer's units (D-25); the card converts nothing.
- **`ogRouteParam(polyline)`** (new export) = `coarseRoute(polyline, {
  maxPoints: 80, precision: 4 }) || undefined` (`route.js`, the routes spec,
  09: a coarse copy of the STORED public route, which was trimmed before it
  was written; at most 80 points at precision 4, cutting a little more off
  each end, `OG_ROUTE_EXTRA_TRIM = 25` metres, so the coarser rounding stays
  clear of the trim, at most `OG_ROUTE_MAX_CHARS = 600` characters, fewer
  points if needed; `coarseRoute` returns null for a malformed line or one
  under 2 points before or after that cut, and then this is nil, so no
  `route` key is added). Pass only 08's `broadcastRoute` polyline, never a
  track or a private route: the param is world-readable in the link. Swift:
  `AppLinks.ogRouteParam(_ polyline: String?) -> String?` (3.10) =
  `WorkoutRoute.coarseRoute(polyline, maxPoints: 80, precision: 4)` (09),
  nil for nil, `''` or a malformed line.

**What the web origin does with these URLs** (`api/og.js`, `api/share.js`;
Vercel functions on the web app's origin, not ported: the iOS app only builds
the URLs, and `PostService` uploads the `/api/og` PNG as a card's thumb, 03):

- `/api/og` draws a 1200×630 PNG in Concept D's light colours (P7.2): the
  brand mark and `APP_NAME` top left; `@handle` top right unless the title
  already contains `@handle` (case-insensitive, so a referral's `Join @handle
  on Ethogram` names it once); then the kind's label in the caption voice,
  the title, the figure (`value`, with `unit` after or under it) and the
  `subtitle`. Labels: `challenge` Challenge, `invite` Invitation, `log`
  Progress, `goal` Goal reached, `record` Personal record, `streak` Streak,
  `referral` Invitation, `profile` Profile; any other kind reads Progress
  (own keys only); no `kind` at all is the plain app card, no label, with
  `APP_TAGLINE` as the title. Fields are cut to 80 (title), 120 (subtitle), 64
  (value), 16 (unit) and 40 (handle) UTF-16 units, at the last space in the
  second half when there is one, then `…`. No status on the card. Nothing
  the app builds sends `kind: 'invite'` (`OGKind` has no such case); the
  referral invite sends `referral`.
- (new, P8.6, `docs/OG.md` "The route") A `route` param is accepted only as
  a string of 2 to `ROUTE_MAX = 1200` characters, every one in ASCII 63 to
  126 (`/^[\x3f-\x7e]+$/`, an encoded polyline's), never clamped (a cut
  polyline would draw a wrong line), that decodes at precision 4 to at least
  2 points (`route.js#decodePolyline`); anything else draws no route and the
  card is exactly as before. An accepted route is drawn as a line in a
  360×360 box right of the body (gap 48, so the text wraps at `1056 − 360 −
  48 = 648` instead of 1056, the body and the box feet-level), projected by
  `route.js#projectRoute` with pad `11 + 8/2 + 2 = 17` (no route when every
  point is in one place): stroke 8, round caps and joins, no fill; the end a
  dot (r 9, filled), the start a ring over it (r 11, white fill, stroke 6).
  No map, no tiles, nothing fetched. `color` is the tracker's label id, the
  ONE place a tracker's colour reaches the card, read as an own key only
  (`Object.hasOwn`; anything else, `__proto__` included, is grey): `brick`
  `#C8432B`, `slate` `#2563C9`, `mustard` `#A87508`, `moss` `#1F7A50`, `plum`
  `#5B47D6`, `kraft` `#8A6F4A`, `grey` `#6B6A75` (the light `--<label>-mark`
  tokens, copied); the text stays ink.
- `/s` answers with the meta an unfurler reads, then redirects a person into
  the app: page `<title>` `${title} · ${APP_NAME}` (or `APP_NAME` alone);
  `og:title` and `twitter:title` `title || APP_NAME`; `description`,
  `og:description`, `twitter:description` `subtitle || APP_TAGLINE`;
  `og:site_name` `APP_NAME`; `og:image` the `/api/og` URL rebuilt from those
  of the eight display fields that are set, in the order `kind, title,
  subtitle, value, unit, handle, route, color` (`route` and `color` new).
  Someone who sees the page itself (scripts and meta refresh
  off) sees the mark and one link, `Continue to Ethogram`.

**Where a `/s` link lands: `AppLinks.shareDestination(query:)`.** `api/share.js`
computes the in-app address inside its handler; the port needs the same
answer when the app receives a `/s` link (a universal link once I-7 exists),
so 11's link handler (§1.3) turns `/s?…` into this address before it routes:

```
to  = query['to'] || '/'
ref = (query['ref'] || '') minus one leading '@'
dest = resolve(to.startsWith('/') ? to : '/') on the web origin   // WHATWG URL: dot segments removed, '\' read as '/'
dest on another origin ('//host/x', '/\host/x')  → dest = '/'
delete 'session', 'did', 'signin', 'error' from dest's query      // the OAuth trip's CALLBACK_PARAMS (03)
ref non-empty → set dest's 'ref' = ref (replacing a 'ref' inside `to`)
→ dest.path with a leading run of '/' collapsed to one, + ('?' + dest.query when not empty)
  // the query re-serialized as 2.0.5 form encoding; any '#fragment' dropped
```

A `to` that names another site lands on Home; a share link can never carry a
session into the app. Swift: Foundation does not read `\` as `/` (a
browser's URL parser does, for http and https, in the path), so first replace
each `\` before the first `?` or `#` of `to` with `/`; then resolve against
the configured origin with `URL(string:relativeTo:)` and `standardized` (dot
segments), compare hosts, and land on `/` when the parse fails. That gives
the JS answers: `/\host/x` → `//host/x` → off-site → `/`; `/a\b` → `/a/b`.
The answer is a path, so the origin only decides what is off-site; with no
origin configured, resolve against a fixed placeholder
(`https://app.invalid`). As for any URL the app receives (11 §1.3),
`ref` is captured (02's pending referral), the callback params are
never read (03 owns sign-in: only the `ASWebAuthenticationSession`
completion hands the app a callback), and the path is routed with 11's
`RouteParser`, which reads `Permalinks.parseRecordRoute` (2.22). Signed out,
a profile, tracker, challenge or check-in path opens its public page (D-22,
11's `publicPageOf`). The order is C-96's: `CallbackQuery.stripped`,
`ReferralService.captureRef`, `AppLinks.shareDestination(query:)` for `/s`
on this origin, then `RouteParser`.

Reading and writing the query in Swift: `query` is the link's raw query
(`URLComponents.percentEncodedQuery`, never `queryItems`, which leaves `+`
as `+`) read with `FormURLEncoding.decodeForm` (2.0.5), as `api/share.js`
reads `new URL(req.url).searchParams`. `query['to']` and `query['ref']` are
the first pair with that name, as `searchParams.get` returns. `dest`'s own
query (from `to`) is read the same way and written back with
`FormURLEncoding.query(items:)`, so an empty value stays `key=`
(`/x?a=&b` → `/x?a=&b=`).

### 2.22 `permalinks.js`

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
decodeSeg(s) = decodeURIComponent(s), or null where it throws (a malformed escape such as '%E0%A4%A')
segs[0] === 'space':
    decoded = segs.map(decodeSeg); any null → null
    [_, authority, type, skey, actor, nsid, rkey, suffix, section] = decoded
    any of the first six missing → null
    suffix === 'edit' → { kind: 'record-edit', actor, nsid, rkey, space: { authority, type, skey }, section: section || null }
    else              → { kind: 'record', actor, nsid, rkey, space, suffix: suffix || null }
segs[0] !== 'profile' or segs.length < 2 → null
actor = decodeSeg(segs[1]); null → null
actor.toLowerCase() === 'edit' → null          // your own profile's editor, in any case: /profile/Edit, /profile/%45dit
length 2 → { kind: 'profile', actor, tab: null }
length 3 and PROFILE_TABS.has(segs[2]) → { kind: 'profile', actor, tab: segs[2] }       // raw, not mapped
nsid = segs[2]; rkey = segs[3]; no rkey → { kind: 'profile', actor, tab: null }
suffix = segs[4] || null; suffix 'edit' → { kind: 'record-edit', actor, nsid, rkey, space: null, section: segs[5] || null }
else { kind: 'record', actor, nsid, rkey, space: null, suffix }       // any suffix string kept ("weird")
```

  Only the actor (profile) or every segment (space) is percent-decoded; the
  nsid, rkey and suffix of a profile-form path stay raw
  (`/profile/did:plc:me/<nsid>/r%E0%A4%A` is a record with rkey
  `r%E0%A4%A`). A malformed escape in a decoded segment now returns nil in
  the JS too (it used to throw `URIError` to the router), so Swift's
  `URIComponent.decode` (nil where JS throws) matches it exactly: no
  deviation is left. The `edit` test lowercases the decoded actor (the
  router matches `/profile/edit` in any case, escaped or not), so
  `/profile/Edit` and `/profile/%45dit` are the editor, never someone named
  Edit; `/profile/edit/followers` is nil as before (the actor test comes
  first).
- 11's `publicPageOf` (D-22, `app/nav.js`) builds on this function (through
  `recordTarget`) and on `FriendsProfile.profileTab`: which signed-out
  addresses are public pages is 11's to specify; this file specifies only the
  parse it reads.
- `isFlowPath(pathname, { firstRun = false, busy = false })`: `firstRun || busy` → true;
  `p = '/' + path with leading/trailing '/' runs stripped`; true for
  `/trackers/new` and `/trackers/new/…`; `^/check-in/[^/]+(/done)?$`;
  `^/check-ins/[^/]+$`; `p.split('/')` of exactly three parts `['', 'profile', s]`
  with `decodeSeg(s)?.toLowerCase() === 'edit'` (`/profile/Edit`,
  `/profile/EDIT/`, `/profile/%45dit`; a malformed escape is not); `/friends/groups/new`;
  `/friends/groups/new-group`; or `parseRecordRoute(p).kind === 'record-edit'`.
  `null` → `'/'` → false. Its one web caller is the update deferral
  (`hooks/useAppUpdater.js`), which the port does not have (the web's update
  gate, PR #164, is not ported: the App Store updates a native app); keep it
  for parity, it has no iOS caller yet.
- `composerForCollection(nsid)`: dataset `formComposer`, time `timeEntry`, game
  `scorecard`, list `logComposer`, else nil.

### 2.23 `challenge.js`

- **`rankDescriptor(value)`**: no value → `Shared`; project → `Most milestones`;
  `unit = figureUnit(value.template || {})` (07: a measured template's unit in
  the reader's system, "Most km" or "Most mi"; the template is a bare spec
  with no uri, so nobody reads a pin; a free-text one is `tpl.unit || ''`
  as stored, untrimmed, as before: 07's `figureUnit` returns it raw, and only
  the whole phrase below is trimmed, so `' km '` reads `Most  km`, two
  spaces); no goal type → `Track together`; streak →
  `Longest streak`; reach → decrease `trim(`Lowest ${unit}`)` else
  `trim(`Most ${unit || 'progress'}`)`; range → `Best adherence`; limit →
  `trim(`Least ${unit || 'usage'}`)`; else `Ranked by goal`.
- **`challengeProgressFor(cv, tracker, entries, { substrateOf, deriveGoalStatus })`**:
  nil without cv or tracker; then (new) `problem = challengeCountProblem(tracker,
  cv.goal)` (08: the column or total the goal is bound to is private on this
  tracker) → the **stopped status**, before any entry is read:

```
stoppedStatus(goal, problem) = {
  type: goal?.type || 'none', met: null, progress: null, current: null, target: null,
  min: null, max: null, unit: '', direction: goal?.direction ?? null, label: '',
  indeterminate: true, stopped: { code: problem.code, key: problem.key, label: problem.label } }
```

  Swift: 04's `GoalStatus` gains `stopped: ChallengeCountProblem?` (nil
  everywhere else; C-153; it joins `GoalStatus` with K2.4a or K2.8), and
  the stopped status is 04's public memberwise `GoalStatus.init` (every
  field defaulted as the JS `shape` is; 04 §3.5) with `stopped` set:
  `var s = GoalStatus(type: jsTruthy(t) ? jsString(t) : "none", unit: "",
  direction: Units.isNullish(d) ? nil : jsString(d), label: "",
  indeterminate: true); s.stopped = problem`, where `t` and `d` are the
  challenge goal's raw `type` and `direction` (`v.goal?.raw["type"]`,
  `v.goal?.raw["direction"]`). They are read raw, as 04's engine echoes
  a goal's `type` and `direction`: an unknown word as it is, any other
  value its `String()` (type `5` reads `"5"`, the JS `5`). The
  `GoalType` and `GoalDirection` lenses would read an unknown word as
  nil. `met`, `progress`, `current`, `target`, `min` and `max` keep the
  init's nils. No direction is filled in, where the engine's own reach
  fills in `"increase"`: a goal with none reads nil (5.15).
  Otherwise `start = startDate ? String(startDate).slice(0, 10) : '0000-00-00'`,
  `end` likewise `'9999-12-31'`; project → `{ type: 'project', met: total > 0 && done >= total, progress: total ? done / total : null, current: done, target: total, unit: 'milestones', label: `${done} / ${total} milestones`, indeterminate: false }`
  with `done` = manual (`done && !trackerUri`) steps; else `within` = entries
  with `start <= date <= end`, and the shim:

```
own = tracker.value?.goal
shim = tracker
if (goal && goal.type)                         → { ...tracker, value: { ...tracker.value, goal } }
else if (own && (own.countFrom || own.startDate)) →
    const { countFrom, startDate, ...rest } = own
    { ...tracker, value: { ...tracker.value, goal: rest } }
deriveGoalStatus(shim, within)
```

  `goal` is `cv.goal`. A challenge counts over its own days, never from
  the tracker's start (P9.3): with no challenge goal the tracker's own
  goal is read without `countFrom` and `startDate`, so 04's
  `countFromDay` is `''` and every entry in the window counts (a Books
  total counting from 15 Oct reads 2 on its page and 5 in an October
  challenge). Either field alone is enough to strip both (a truthy
  `countFrom`, `'all'` too, or a `startDate`); `deadline`, `checkpoints`
  and every other field stay. The tracker itself is never changed. A
  challenge goal replaces the whole goal (a challenge's `#goal` has no
  `countFrom`, `startDate` or `checkpoints`). No `now` is passed: the engine defaults it; Swift
  passes the caller's `now`.
- **`challengeStoppedWords(status, trackerName)`** (new): `st = status?.stopped`;
  none → `''`; `label = trim(String(st.label || st.key || '')) || 'What it
  counts'`; `name = trim(String(trackerName || '')) || 'your tracker'`; →
  `${label} is private now, so ${name} doesn’t count here.` (U+2019).
- **`rankParticipants(rows)`**: stable sort by `status.progress` desc; both null
  → 0, null last. A stopped status (progress null) sorts last.
- `TEMPLATE_KEYS = ['inputMethod', 'unit', 'scale', 'dimension', 'rating', 'vocabulary', 'categories', 'fields', 'rollups', 'milestones']`
  (10; `dimension` new). `metrics` is deliberately not a key (a tracker's
  metrics are its owner's), nor a column's `visibility`; a workout's
  `entryMode` and `sport` are not keys either but ride by `withWorkout`.
- `CHALLENGE_SUBSTRATES = ['number', 'time', 'list', 'dataset', 'project']` (SUBSTRATE_ORDER minus game).
- `pickTemplate(v)`: copies each template key whose value is `!== undefined`
  (a stored JSON `null` IS copied: `{ unit: null }` stays). Swift: copy the raw
  `JSONValue` when the key is present, including `.null`. Then, in order (new):
  1. `dimension` is deleted (when present at all, `null` included) unless
     `isDimension(tpl.dimension) && isMeasured(v)` (07: a measured amount, not
     a counter, not connected): a counter's or a connected tracker's stray
     dimension, or `dimension: null`, never rides.
  2. `fields` and `rollups`: when an array and some item has a `unitOverride`
     key (`!== undefined`), every item is mapped through `unpinned` (a
     non-object, or one without the key, as is; else the object without
     `unitOverride`). The owner's pin never rides (fact 19).
  3. `fields` (an array) = `stripForTemplate(fields)` (08: each column without
     `visibility`).
  4. `isWorkout(v)` (`workout.js`) → `withWorkout(tpl, v)`: `{ inputMethod (only
     when present), entryMode: 'workout', sport (only when
     `storedSportOf(v)` is non-empty), ...the rest in order }`, so the keys
     read `inputMethod, entryMode, sport, unit, …` as the lexicon's
     `#template` declares them. A cricket game's `entryMode` never rides.
  The template's top-level `unitOverride` is not a key, so a tracker's pin
  never rides. `storedSportOf` is the stored sport trimmed (`' run '` →
  `run`); an unknown sport rides as stored.
- `templateFromTracker(t)` = `pickTemplate(t.value || {})`.
- `templateFromDraft(draft, buildFields)`: no `buildFields` → throws
  `TypeError('templateFromDraft needs the buildFields serializer')`;
  `rec = buildFields({ ...d, name: d.name || ' ', description: '', visibility: 'public' })`;
  `pickTemplate(rec || {})`. Swift: `buildFields` is a required closure, so the
  throw becomes a compile-time requirement.
- `buildTemplate({ tracker, challenge, draft, icon }, buildFields)`: tracker →
  `{ icon: t.value.icon (when truthy), ...templateFromTracker(t) }` (icon key
  first); challenge → its stored `template`, with `fields` (when an array)
  through `stripForTemplate`, the SAME object when nothing was stripped
  (`fields !== t.fields` decides; an older record's column `visibility` never
  rides); else
  `templateFromDraft({ ...draft, icon }, buildFields)` (the icon reaches
  buildFields but is not a template key).
- `metricFor({ tracker, challenge, draft }, { serializeFields, serializeRollups })`:
  `clampScale(s) = max(0, min(6, Number(s) || 0))` (no trunc: `2.5` stays);
  `measured(out, dim)` = `dim` falsy → `out`; else `{ ...out, scale: base.scale,
  unit: base.unit, dimension: base.dimension }` with `base = measureFields(dim)`
  (07: the dimension's base unit and scale whatever the source says, never a
  pin). Spread order: `scale` and `unit` keep their places, `dimension` is
  appended last. `workoutKeys(v)` = `isWorkout(v)` ? `{ entryMode: 'workout',
  sport? }` (sport only when `storedSportOf(v)` is non-empty) : `{}`, spread
  right after `inputMethod`:
  tracker → `measured({ substrate, inputMethod: v.inputMethod || null, ...workoutKeys(dataset ? v : null), scale, unit: v.unit || '', rating: v.rating || null, fields: v.fields || [], rollups: v.rollups || [] }, measureFor(tracker)?.dimension)`;
  challenge → the same from `template` with `substrate: challenge.value.substrate`,
  `workoutKeys(substrate === 'dataset' ? template : null)`, and the dimension
  only for a number substrate (`measureFor(template)?.dimension`; a dataset
  template's columns carry their own);
  draft → `fields = serializeFields ? serializeFields(cfg.fields || []) : cfg.fields || []`;
  `numericKeys` = keys of fields whose type is number/rating/duration/toggle;
  `rollups = (serializeRollups ? serializeRollups(cfg.rollups || [], numericKeys, fields) : cfg.rollups) || []`
  (the serializer now also gets the serialized `fields`, so a total can infer
  its dimension, 05 `inferRollupDimension`);
  `measured({ substrate: d.substrate, inputMethod: d.inputMethod, ...workoutKeys(dataset ? d : null), scale: clampScale(cfg.scale), unit: cfg.unit || '', rating: cfg.rating || null, fields, rollups }, d.inputMethod === 'value' && isDimension(cfg.dimension) ? cfg.dimension : null)`.
  Key order, then: `substrate, inputMethod, [entryMode, sport], scale, unit,
  rating, fields, rollups, [dimension]`.
- **`goalAggregation(goal, substrate)`**: not reach → nil; list, game or
  `basis: 'count'` → `sum`; else `aggregation || 'latest'`.
- **`compatibleTrackers(challenge, trackers, spaceOf = defaultSpaceOf)`**
  (`defaultSpaceOf(r) = r.space || spaceOfUri(r.uri) || null`):

```
v = challenge.value; no substrate → []
tpl = v.template || {}; want = goalAggregation(v.goal, substrate); here = spaceOf(challenge) || null
bound = goal && basis in {field, rollup} && goal.key ? goal : null
tplInput = inputFamily(tpl.inputMethod, substrate)
tplDim = measureFor(tpl)?.dimension || null        // 07; the template is a bare spec
tplWorkout = substrate === 'dataset' && isWorkout(tpl); tplSport = tplWorkout ? storedSportOf(tpl) : null
keep t when ALL of:
  !t.value.archivedAt; substrateOf(t) === substrate
  tplWorkout → isWorkout(t), and tplSport → storedSportOf(t) === tplSport
               // a plain form never counts for a workout's challenge, nor a swim for a run;
               // a template naming no sport takes any workout; a workout still counts for a plain form's
  substrate !== 'project' → inputFamily(t.inputMethod) === tplInput, and for 'rating' ratingSpan(t) === ratingSpan(tpl)
  dim = measureFor(t)?.dimension || null
  tplDim || dim → tplDim === dim                 // measured: both store the base unit and scale; a pin is ignored
  else unitKey(t.unit) === unitKey(tpl.unit)     // trim + lowercase
       and clampScale(t.scale) === clampScale(tpl.scale)
  have = goalAggregation(t.goal, substrate); !(want && have && want !== have)
  !bound || carriesBound(t.value, tpl, bound)
  (spaceOf(t) || null) === here
  here || t.value.visibility === 'public'
  !challengeCountProblem(t, goal)                // 08: the goal's column or total is private on t (off your profile counts)
INPUT_FAMILY = { toggle: 'yes-no', counter: 'amount', value: 'amount', timer: 'amount', rating: 'rating', clock: 'clock',
                 note: 'entries', composer: 'entries', choice: 'entries', form: 'form', scorecard: 'scorecard' }
DEFAULT_INPUT = { number: 'value', time: 'clock', list: 'note', dataset: 'form', game: 'scorecard' }
inputFamily(m, s) = (m || DEFAULT_INPUT[s]) ? INPUT_FAMILY[that] || that : null
ratingSpan(r) = `${isFinite(Number(r?.min)) ? Number(r.min) : 1}..${isFinite(Number(r?.max)) ? Number(r.max) : 5}`
                // note Number(undefined) is NaN → default; Number(null) is 0 → "0"
dimOf(f) = (f.type || 'number') === 'number' && isDimension(f.dimension) ? f.dimension : null
sameField(a, b): both; (type || 'number') equal;
                 da = dimOf(a), db = dimOf(b); da || db → da === db (a measured column never matches a free one)
                 else unitKey equal; clampScale equal; rating type → ratingSpan equal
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
  `laterUnknown: 'It can only move later until who has joined can be read.'`
  (the end's lock while who joined is unknown: it says why without claiming
  anyone joined).
- `othersJoined(count, ownerIn = false)`: `count == null` or not finite → nil;
  `max(0, trunc(n) - (ownerIn ? 1 : 0))`.
- `measuredOpts(v)` (private, new) → `FigureOpts?`: number →
  `isMeasured(tpl) ? {} : nil`; dataset → `goalFigureOpts(tpl, v.goal)` (07);
  else nil. The template has no uri: the viewer's own system, never a pin.
- `movingTarget(v)` (private, new): dataset, `goal.basis === 'field'`, and
  `isMovingField(tpl, the template column with goal.key)` (`workout.js`).
- `targetField(v)`: no target → nil; time or `movingTarget` → `{ kind: 'hours', value: jsRound(raw / 3600 * 100) / 100, unit: 'hours', step: 0.5 }`;
  (new) `o = measuredOpts(v)` → `shown = (number ? storedToDisplayNumber(tpl, raw)
  : recordToDisplay(tpl, fromStored(raw, goalStoredScale(tpl, goal)), o)) ?? 0`;
  `{ kind: 'amount', value: Number(shown.toFixed(figureDecimals(tpl, o))), unit: figureUnit(tpl, o), step: figureStep(tpl, o) }`
  (a number goal is stored at the template's scale, a dataset goal at its
  column's, a rollup's at 0; `toFixed` then `Number` drops trailing zeros:
  100 km reads `{ amount, 100, km, 0.1 }`, imperial `{ amount, 62.14, mi, 0.1 }`;
  Swift `jsToFixed` then `jsNumber`);
  list/dataset/count → `{ kind: 'count', value: trunc(raw), unit: dataset ? (sportOf(tpl)?.plural ?? 'rows') : 'entries', step: 1 }`
  (a workout's count in its sport's plural, `runs`);
  else `{ kind: 'amount', value: fromStored(raw, scale), unit: jsTrim(tpl.unit || ''), step: scale ? 1 / 10^min(scale, 2) : 1 }`
  (`scale = clamp6(tpl.scale)`).
- `targetToStored(v, real)`: `t = Number(real)` finite `> 0` else nil; time or
  `movingTarget` → `jsRound(t * 3600)`; (new) `measuredOpts(v)` → dataset ?
  `goalTyped(tpl, goal, t)` : `displayToStoredNumber(tpl, t)` (07: typed in the
  viewer's unit, stored in the base: 50 mi → `80467200`, 50 lb → `226796`);
  counts → `trunc(t)`; else `toStored(t, clamp6(tpl.scale))`.

  A form bound to a FREE-TEXT column or a total (`basis` field or rollup,
  not measured, not the moving time) still takes the `count` branch in both
  functions, as it did before `ddecb23`: a kcal column at scale 1 with
  target 50005 edits as `{ count, 50005, rows, 1 }` and a typed 12.5 stores
  12, while 2.8's `whatWords` reads the same challenge as `Reach 5,000.5
  kcal`. Port it as the JS does (item 12 in section 6; I-64 asks
  whether the web should change).
- **`editModel(challenge, { now, others })`**:

```
phase = phaseOf(v, now); today = dayKey(now); start, end = dayOf(...)
nobody = others === 0; joinReason = others == null ? LOCK.unknown : LOCK.joined
start: ended → {false, LOCK.ended}; active → {false, LOCK.started}; !nobody → {false, joinReason}; else {true, '', min: today}
end:   ended → {false, LOCK.ended}
       floor = max string of [start, active ? today : ''] (non-empty), else today
       nobody → {true, '', min: floor}
       else   → {true, others == null ? LOCK.laterUnknown : LOCK.laterOnly, min: end && end > floor ? end : floor}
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
untouched = !!measuredOpts(v) && model.target && typedNumber(draft.target) === Number(model.target.value)
target editable && !untouched && draft.target not undefined/null/'':
    stored = targetToStored(v, draft.target)
    a count, or a free amount whose step is 1, and the typed figure not whole → target 'The target is a whole number, 1 or more.'
    !(stored > 0) → target 'Give it a target above 0.'      // nil, and one too small to be stored as anything but 0
    stored !== Number(goal.targetValue) → fields.goal = { ...goal, targetValue: stored }
```

  `untouched` (new): a measured target left as it was shown writes nothing,
  because read back from the viewer's unit it would not be the stored figure
  (62.14 mi is not 100 km to the metre). The draft's target is read by
  `typedNumber` (04 §2.12.1: `" 62.14 "` and `"62,14"` → 62.14, `"1,500"` →
  1500 in English); one of `''` or
  `null` is `0` there and `undefined` is NaN, and neither equals a target
  above 0 (Swift's nil takes either reading: the outcome is the same).

  Swift: `ChallengeEditDraft.target` is the field's `String?` and
  `targetToStored` takes a `Double?`, so `editFields` converts with
  `typedNumber(draft.target)` after the nil/empty test: `"abc"` →
  NaN → nil → `Give it a target above 0.`; `" 12 "` → 12 (JS `Number` trims).

  `description: undefined` means "remove the key" (store `updateChallenge`).
- `leaveModel({ challenge, participation, tracker, entries = [], participations = [], nameOf = null })`
  → `{ copy, entries, label, also, note }`: `copy` =
  tracker, `participation.value.joinedVia === 'clone'`, challenge uri, and
  `tracker.value.source.uri === challenge.uri`; `n` = entries count (an array)
  or `max(0, trunc(Number(entries) || 0))`; count words `nothing logged yet` /
  `1 entry` / `${n.toLocaleString()} entries`; `label = copy ? `Also delete my copy (${count})` : ''`.
  A copy is public and set up like its challenge, so another challenge that
  counts the same thing picks it by default (D-3); deleting it takes it out
  of those too, and the checkbox says so:

```
others = copy ? unique, in order, of participations
                  .filter(p => p.value.tracker === tracker.uri && p.value.challenge && p.value.challenge !== challenge.uri)
                  .map(p => p.value.challenge)
              : []
name   = others.length === 1 && nameOf ? jsTrim(String(nameOf(others[0]) || '')) : ''
note   = others.length === 0 ? ''
       : others.length > 1   ? `It also counts for ${others.length} other challenges.`
       :                       `It also counts for ${name || 'another challenge'}.`
also   = others.length
```

  `participations` are your own participation records (the store's);
  `nameOf(uri)` names another challenge where the caller can (`''` when it
  cannot). Not a copy → `also 0`, `note ''`, whatever the participations.

### 2.25 `challengeView.js`

- `clamp01(n)`: finite → clamp to 0...1; else 0.
- `fmtDate`, `windowText`, `whenText` and `challengeWindow` had no caller but
  the checks (every screen says `Groups.whenWords`, fact 5) and are gone from
  both apps (2026-12-26).
- `heroReading(status, fmt = formatNum, { target = fmt, unit } = {})`: (new)
  `status?.stopped` → `{ big: nil, unit: '', paired: false }`; `u = unit ??
  (status.unit || '')` (`??`: a caller's `unit: ''` stays `''`); `cur`, `tgt`
  finite and `tgt > 0` → `{ big: `${fmt(cur)} of ${target(tgt)}`, unit: u, paired: true }`;
  cur finite → `{ big: fmt(cur), unit: u, paired: false }`; else `{ big: nil, unit: '', paired: false }`.
  `target` formats the target (a measured one trims: `14.10 of 100`), `unit`
  replaces the status's (the status keeps the record's; the reading is the
  viewer's). `readingFormat` gives the three together.
- `readingText(status, fmt, opts = {})`: `r = heroReading(status, fmt, opts)`;
  nil big → `''`; else `big` + (unit ? ' ' + unit : '').
- **`paceLine(v, status, lifecycle, now = new Date(), { withTarget = false } = {})`**
  (P9.2 and P9.3, D-30; drawn under your figure on the challenge and after
  the gap on Home's card, which passes `withTarget: true`; both pass
  `groups.js#phaseOf`'s phase as the lifecycle, fact 5): `''` unless
  lifecycle is `active`, the status is a `reach` not coming down
  (`direction !== 'decrease'`), not met, not stopped or indeterminate, and
  it counts (`counts` = `goal.basis === 'count'`, a list or a game) or sums
  (`(goal.aggregation || 'latest') === 'sum'`), with `v.startDate` and
  `v.endDate`. Then `fig = groups.js#challengeFigure(v)` (2.8) and
  `goalPace.js#challengePaceWords({ current: status.current, target:
  status.target, startDay: dayOf(v.startDate), endDay: dayOf(v.endDate),
  now, fig, whole: counts, reaches: withTarget ? fig(status.target) : '' })`
  (04 §2.21.10; Swift `GoalPace.challengePaceWords`, 04 §3.12; its dates
  are `groups.js#dayOf` days, today `dayKey(now)`; it reads
  `Number(current)` and `Number(target)`, so a null status figure is 0
  and an absent one is NaN, `''`):
  - `''` when current or target is not finite, `target <= 0`,
    `current >= target`, `endDay < startDay`, or today is outside the
    window.
  - The line runs from 0 at the start of the first day to the target at
    the end of the last (`paceAlong` over `[{ x: 0, y: 0 }, { x:
    daysFrom(startDay, endDay) + 1, y: target }]` at `t =
    daysFrom(startDay, today)`; a count compares whole numbers). It is
    behind only when that shows: a count behind by 1 or more, else a gap
    `fig` prints with a digit 1 to 9 ("0.0 km" behind reads as on pace).
    `there` = `reaches ${reaches}` with `withTarget`, else `gets you
    there`.
  - On its last day, with something left: `${behind ? 'Behind the pace' :
    'On pace'}, ${fig(remaining)} today ${there}.`
  - On pace: `On pace, ${fig(projected)} at this rate.` once a tenth of
    its days have gone (3 to 14; `projected` the rate since the start
    carried to the end, whole for a count) and the projection reaches the
    target, `On pace.` when it falls short, `''` before then (the doc
    comment over `challengeView.js#paceLine` says "On pace." until then;
    the code and check-social-models say `''`, and the port follows them).
  - Behind: `Behind the pace, ${rateWords(remaining, daysLeft, fig)}
    ${there}.` (`rateWords`: per day, week or month, of those the days
    left hold, the first whose amount reads 1 or more in the reader's
    unit, as `fig(x, { places: 1 })` "17.9 km a day"; else the lot over
    the time left, `${fig(remaining)} in ${span}`, `span` the days under
    21, else `jsRound(days / 7)` weeks under 61, else `jsRound(days /
    30.44)` months: "1.5 km in 14 days"; the periods are 1, 7 and 30.4375
    days, a period longer than the days left skipped).

  `fig` prints a count in its nouns ("3 runs", "12 rows", "4 matches",
  "30 entries"; whole, but a rate with `places` keeps its place, "1.1
  runs a day", so the words never promise less than gets there), a time
  or moving time as a duration ("2h 30m"), a measured template in the
  viewer's unit, else the challenge's unit, whole at 100 or more and one
  place below: "On pace, 462 km at this rate.", "Behind the pace, 17.9 km
  a day gets you there.".

  Swift: `GoalPace.challengePaceWords` takes `Double`s and the window's
  days as `String?`. `paceLine` passes `s.current ?? 0` and `s.target ??
  0` (04's `GoalStatus` nil is the JS null, which `Number` reads as 0:
  a null current with 150 to go reads "Behind the pace, 28.6 km a day
  gets you there.", a null target `''`), `Groups.dayOf(v.startDate)` and
  `Groups.dayOf(v.endDate)` (`""` is no day, the JS `!startDay`), `fig =
  Groups.challengeFigure(v, locale:, viewer:)`, `whole: counts`,
  `reaches: withTarget ? fig(s.target ?? 0) : ""` and the injected
  `cal`. A window day the regex passes but no calendar holds
  (`2026-13-45`, `2026-00-01`) says `''` in Swift (C-237, 00 §7; owner
  04); the JS prints "Behind the pace, 250 km in NaN months gets you
  there.".
- `AMOUNT_GOALS = ['reach', 'range', 'limit']` (private).
- `readingOpts(v, status)` (private) → `FigureOpts?`: `t = v.template`; no `t`,
  no status, or substrate not number/dataset → nil; `v.goal?.type` →
  `statusFigureOpts(t, status, v.goal)` (07: nil for a streak, the days-clean
  limit and a count); else number, `status.type === 'none'` and
  `isMeasured(t)` → `{}` (a measured amount with no goal reads its latest);
  else nil.
- `valueFormatter(substrate, status, template = null, goal = null)`: (new)
  `o = template ? readingOpts({ substrate, template, goal: goal || (number && AMOUNT_GOALS.includes(status?.type) ? { type: status.type } : null) }, status) : null`;
  `o` → `(n) => measuredFigure(template, n, { ...o, bare: true })` (`"14.10"`);
  else time, status without unit, type reach or limit → `formatDurationPadded`;
  else `formatNum`. Without a template nothing converts (the old behaviour).
- `readingFormat(v, status)` (new export) → `{ fmt, target, unit }`:
  `o = readingOpts(v, status)` → `{ fmt: n => measuredFigure(tpl, n, { ...o, bare: true }), target: n => measuredFigure(tpl, n, { ...o, bare: true, trim: true }), unit: figureUnit(tpl, o) }`;
  else `fmt = valueFormatter(v.substrate, status)` (no template), `{ fmt, target: fmt, unit: undefined }`.
  `readingText(status, ...readingFormat(v, status))` reads `14.10 of 100 km`
  (metric) or `8.76 of 62.14 mi` (imperial) for the same record figures.
  Swift: the formatters are only called with finite numbers, so
  `measuredFigure(...) ?? ""` stands in for the JS `null`.
- `challengeCount(total, active, joined)` = `${total} challenge(s)` +
  ` · ${active} running` + ` · ${joined} joined` (each when truthy).

### 2.26 `spacesCreate.js`

- `groupMembersToAdd(owner, members)`: `[owner, ...members]`, skip falsy and
  repeats; owner first.
- **`runGroupSteps(plan, resume, ops)`** (async):

```
uri = resume?.uri || null
pending = resume ? [...resume.pending] : groupMembersToAdd(plan.owner, plan.members)
named = !!resume?.named
out(failed, error) = { uri, failed, pending: copy, named, error }
if !uri: try uri = (await ops.createSpace()) || null catch e → out('space', e); !uri → out('space', null)
while pending non-empty: try await ops.putMember(uri, pending[0]) catch e → out('members', e); pending.removeFirst()
if !named && jsTrim(plan.name): try await ops.writeName(uri); named = true catch e → out('name', e)
out(null, null)
```

  Swift: `ops` is a protocol `GroupStepOps: Sendable` with three `async throws`
  methods (or a struct of `@Sendable` closures); `error: (any Error)?`.

### 2.27 `spacesView.js`

- `spaceGate(sp = {}, { online = true })`: `supported` → `ready`; status idle
  or checking → `checking`; reason `backend` →
  `{ off, backend, 'Not switched on for this app yet', 'This app’s server hasn’t turned private spaces on, so everything you track stays on the public network for now.', after: 'Once it does, sign out and back in to use them.' }`;
  reason `pds` → `{ off, pds, 'Your account’s server doesn’t offer them yet', 'A private space is kept by the server that hosts your account, and most don’t offer one yet. Everything still works on the public network, and this turns on by itself once yours does.' }`;
  else `{ off, null, 'Couldn’t check just now', online ? 'The check didn’t get an answer. Check again in a moment.' : 'You’re offline. Checking needs a connection.', after?: 'If it keeps happening, sign out and back in.' }`
  with `after` only when online and refused (`errorStatus` 401/403 or `/scope/i` in `error`).
- `recheckWords(before, sp, { online, answered })`: gate checking → `{ '', false }`;
  not answered → `${g.off && reason == null ? 'Still no answer.' : 'Couldn’t check just now.'} Try again in a moment.`;
  same state and reason → `Checked. Nothing has changed.`; else quiet
  `Checked. Private spaces work here now.` (ready) / `Checked. ${title}.`.
- `spacesRowValue(sp)`: not supported → idle/checking/no reason → `''`, else
  `Not available`; supported → groups ? `${n} group(s)` : `Just you`.
- `trackersInSpace(trackers, space, spaceOf)`: no space → `[]`; trackers with a
  uri and `spaceOf(t) === space` (archived included).
- `personalWords({ exists = false, count = 0, forms = 0, columns = null, routes = 0 })`
  (changed: a space holding only a form's private columns, or a workout's
  routes, never reads empty):

```
!exists → 'Not made yet'
n = Number(count) > 0 ? Number(count) : 0                 // "2" counts as 2
c = Number(columns) > 0 ? Number(columns) : 0
f = columns == null && Number(forms) > 0 ? Number(forms) : 0   // `forms`, the older reading, only without `columns`
r = Number(routes) > 0 ? Number(routes) : 0
none of n, c, f, r → 'Nothing in it yet'
parts = [n ? plural(n, 'tracker'), c ? plural(c, 'column') : f ? `private columns of ${plural(f, 'form')}`,
         r ? `routes of ${plural(r, 'workout')}`] (the present ones)
words = parts.length > 1 ? `${parts[0..<last].join(', ')} and ${last}` : parts[0]
→ words with its first UTF-16 unit uppercased                // "Routes of 1 workout", "2 trackers and 3 columns"
```

  `columns` is a count of columns (the section lists them under their forms,
  `formsWithPrivateColumns`); `columns == null` is JS loose equality (nil or
  absent; `0` is not null, so `columns: 0` with `forms: 2` reads nothing for
  forms). Swift (3.8): `count`, `forms` and `routes` are `Int` (0 or less
  reads as none) and `columns` is `Int?` (nil = JS null or undefined); every
  caller passes counts, so the JS reading of a string (`count: "2"` →
  `2 trackers`, 5.16) is JS-only and has no Swift case.
- `namesWords` (re-exported from 04's `format.js`): names in a list,
  `jsTrim` each, empty ones dropped; more than 3 → first three joined `, `
  + ` and ${n - 3} more`; 2 or 3 → `a, b and c`; one → it; none → `''`.
- `columnsAndRoutes(columns)` (private): none → `Routes`; 1 or 2 →
  `namesWords([...columns, 'routes'])` (`Heart rate and routes`,
  `Heart rate, Calories and routes`); more →
  `${columns[0]}, ${columns[1]}, ${n - 2} more and routes`.
- **`formsWithPrivateColumns(trackers, spaceOf)`** (new export): Just you's
  rows for the forms outside a space that keep columns, or a workout's
  routes, in your personal space:

```
for t in trackers (skip without uri, skip when spaceOf(t)):      // archived included: their values are still there
  keys = privateFieldKeys(t); routes = hasPrivateRoutes(t)          // 08
  !keys.length && !routes → skip
  columns = keys.map(k => jsTrim(String(field(k)?.label || '')) || k)   // field by key in t.value.fields
  push { uri, name: jsTrim(name) || 'Untitled', columns, routes,
         subtitle: routes ? columnsAndRoutes(columns) : namesWords(columns), tracker: t }
→ sorted by jsLocaleCompare(a.name, b.name)                         // stable for equal names
```

  A tracker in a space keeps every column there already, so it is a
  `trackersInSpace` row, never one of these.
- `groupRowWords({ mine, members })`: `Yours` / `You’re a member`, + ` · ${n} member(s)` when `Number(members) > 0`.
- `GROUP_NAME_MAX = 100`, `GROUP_ABOUT_MAX = 300`.
- `groupDraftHasContent(d)`: trimmed name or description, or any member.
- `newGroupProblem(d, { online, supported })`: unsupported →
  `{ null, 'Groups need private spaces, which aren’t available on this account.' }`;
  blank name → `{ 'name', 'Give the group a name.' }`; offline →
  `{ null, 'You’re offline. Making a group needs a connection.' }`; else nil.
- `cleanGroupDraft(d, myDid)`: `name = jsTrim(clampText(jsTrim(name), 100, 200))`;
  `description` likewise `(300, 600)`, omitted when empty; members = DIDs
  (string or `{ did }`) starting `did:`, excluding `myDid`, deduped, in order.
- `newGroupWhy(d, { online, supported, tried, outcome })`: unsupported → its
  problem message; offline → `You’re offline. Making a group needs a connection.`;
  outcome `none` → `Nothing was made. Try again.`; tried and a problem whose
  field is not `name` → its message; else `''`.
- `afterFailedCreate(before, after, { listed = true })`: not listed → `unsure`;
  fresh = groups with uri, `mine`, not in before; 1 → `{ made, uri }`; more →
  `unsure`; none → `none`. `halfMadeGroup` = the made uri or nil.
- `halfMadeWords({ failed, pending, owner, picked })`: `left` = pending minus
  owner; failed name → picked > 0 ?
  `Everyone you picked is in it, but its name didn’t save, so it shows as “A private group” for now.` :
  `It’s made, but its name didn’t save, so it shows as “A private group” for now.`;
  `left === 0` → `Setting it up stopped part way, so it has no name yet.`;
  `who` = `left >= picked` ? (picked 1 → `the person you picked isn’t`, else
  `the ${picked} people you picked aren’t`) : `${left} of the ${picked} people you picked ${left === 1 ? 'isn’t' : 'aren’t'}`;
  `Adding people stopped part way, so ${who} in it yet, and it has no name yet.`
- `deleteGroupWords({ trackers })`: none →
  `{ 'Everyone loses access to the group, its challenges and what they keep in it. What their apps have already synced can’t be recalled.', 'Delete' }`;
  else names (`jsTrim || 'Untitled'`), `named` = more than 3 → first three +
  ` and ${n - 3} more`; 2...3 → `a, b and c`; one → it; entries Σ
  `Number(entries) || 0`; `withEntries = entries ? `, with ${n === 1 ? 'its' : 'their'} ${plural(entries, 'entry', 'entries')}` : ''`;
  one → `Your tracker in it, ${named}, goes too${withEntries}.`; several →
  `Your ${n} trackers in it (${named}) go too${withEntries}.`; then
  ` Everyone else loses access to the group, its challenges and what they keep in it. What their apps have already synced can’t be recalled.`;
  button `Delete it and ${plural(n, 'tracker')}`.
- `boardRows(ranked, v, { hrefFor, days = false })` (`groups.js`; one for a
  challenge's page, a group's board and the featured challenge): `order =
  rankOrder(v)`; `vals` = the currents that read as a figure (`num`, so not
  `null`); `top = vals ? (asc ? min : max) : 0`; `fmt = fmtFor(v, days || goal
  is a streak ? 'streak' : 'reach')`; per row: `cur = num(current)`;
  `fraction = cur == null ? null : asc ? (cur > 0 ? top / cur : 1) : top > 0 ? cur / top : 0`,
  clamped 0...1; `{ id: r.id || r.did, rank, name: you ? 'You' : name || 'A member', value: cur == null ? '' : fmt(cur), fraction, you, href: you || !did || !hrefFor ? nil : hrefFor(did, r) }`.
  A figure that couldn't be read has no value and no bar, and never counts as
  the leader's (00 C-252): `[a 1, b 4 you, c null]` on `{number s1, limit 5}`
  → fractions `[1, 0.25, nil]`.
- `groupPlace(ranked)`: you on it, at least 2 rows, your current non-null →
  `{ strong: ordinal(rank), rest: `of ${n}` }`.
- `boardLine(ranked, v)`: `together = togetherWords(ranked, v)`;
  `what = boardNote(v, { days: streak })`; `together ? `${together}. ${what}` : what`.
- (since `ddecb23`, no code change here) `boardRows`, `groupPlace` and
  `boardLine` read through 2.8's `fmtFor`, `togetherWords` and `boardNote`,
  so a measured challenge's group board prints in the viewer's units
  (`"14.10"`, `"214 km together. Totals in km, …"`) and a moving-time one as
  durations; each Swift function takes `viewer:` for that (fact 19). A
  member whose tracker stopped counting (fact 20) has `current: null`, so
  their row reads `''` with no bar (the rows come from
  `useSpaceLeaderboard.js`, which scores members with `challengeProgressFor`,
  through `useGroups.js#useGroupBoard`, `current: r.status?.current ?? null`).
  `challengeCountProblem` is nil for a tracker in a space (08), so a group
  board's rows never stop in practice; the `null` path is the same one an
  unread member takes.
- `remoteSpaceWhy(reason)` (verbatim):

```
unsupported: 'It’s kept in a private space, and private spaces aren’t available on this account.'
personal:    'It’s kept in someone’s own private space, which only they can open.'
offline:     'It’s kept in a private space. Opening it needs a connection.'
refused:     'It’s kept in a private space, and only its members can open it. This account isn’t one of them.'
signin:      'It’s kept in a private space. Sign in again to open it.'
signedout:   'It’s kept in a private space, which only its members can open once signed in.'
missing:     'It isn’t in the private space any more. Its owner may have deleted it.'
partial:     'It’s kept in a private space, and its owner’s server didn’t answer. Try again later.'
default:     'It’s kept in a private space, and it couldn’t be read just now. Try again later.'
```

  `signedout` is a visitor's (no one signed in, D-22's public pages): the
  callers name it before any read (`hooks/useSpaceRecord` skips the read
  with it, right after a malformed URI's `missing`; a group challenge's page
  opened signed out uses its line); `spaceReadReason` never returns it.
- `spaceReadReason(e)`: nil → `error`; code `FRONTEND_SESSION_INVALID` /
  `OAUTH_SESSION_MISSING` or message `Not authenticated` → `signin`; status 403
  or 401, or `/not a member|forbidden/i` in the message → `refused`; else `error`.
- The not-encrypted sentence is never worded in this module: every surface
  that offers a space renders `SpaceCopy.notEncrypted` (01) verbatim, now
  D-8's words, `A space limits who can ask for the data. It isn’t encrypted: the server that hosts your account, and any app you sign in to, can still read it.`
  Nothing in 2.27 changes with it.

---
## 3. Swift mapping

**As built (2026-12-25).** The code blocks below were written before the
files. Where a name, a type or a parameter differs from the Swift file, the
file is right; the differences the build noted are in this spec's log
("As built", at the end). The behaviour in §1 and §2, as corrected there, is
binding on both.

### 3.1 Files

All under `ios/Packages/TrackerKit/Sources/TrackerKit/`. Foundation only.
Tests under `ios/Packages/TrackerKit/Tests/TrackerKitTests/`, each suite in
the folder of its source file (00 §4.6): `Util/Core/` for 5.1 (built),
`Util/Social/…` and `Util/Routing/` for the rest.

| Path | Ports | Main types |
|---|---|---|
| `Util/Core/JSText.swift` | 2.0.1 (shared with 01, 02, 03, 04, 05); built (K1.1) | `JSText` (`isWhitespace`, `trim`, `trimEnd`, `collapseWS`, `removeAllWhitespace`, `utf16Count`, `utf16Prefix`, `utf16LastIndex`, `scalars`, `scalarPrefix`, `utf8Count`, `clampText`, `utf8Equal`) |
| `Util/Core/JSLocaleNumber.swift` | 2.0.2; built (K1.1) | `JSLocaleNumber.fixed(_:digits:locale:)` (`toLocaleString()` with no options is 04's `JSFormat.formatNum`; `plain` is gone, 00 §5) |
| `Util/Core/FormURLEncoding.swift` | 2.0.5; built (K1.1) | `FormURLEncoding.encode(_:)`, `.queryDroppingEmpty(_:)` (og.js, appLink.js), `.query(items:)` (03's), `.decodeForm(_:)` (WHATWG), `URIComponent.encode(_:)` (encodeURIComponent), `URIComponent.decode(_:) -> String?` |
| `Util/Social/Feed/FeedItem.swift` | `feed.js`, `feedItem.js` | `FeedItem`, `FeedItemKind`, `FeedDay`, `FeedItem.buildFeed`, `FeedItem.forEntry`, `FeedItem.fromRecords`, `FeedItem.mine`, `FeedItem.running`, `FeedItem.entries(from:)`, `FeedItem.tracker(fromRow:)`, `FeedWords` |
| `Util/Social/Feed/FriendsFeed.swift` | `friendsFeed.js` | `FriendsFeed`, `FeedOccurrence`, `FeedCardModel` (was `FeedCard`, 00 §5), `CardLikes`, `CardFigures`, `ThreadReading`, `EntryName`, `CardWords`, `CardChip`, `CardNote`, `CardRoute` (new), `CardGate`, `ItemCounts` |
| `Util/Social/Feed/FriendsOccurrences.swift` | `friendsOccurrences.js` | `FriendsOccurrences` |
| `Util/Social/Friends/FriendsProfile.swift` | `friendsProfile.js` | `FriendsProfile`, `ProfileTab` (`Codable`), `CountWords`, `TrackerTile`, `TileQuoteModel` (was `TileQuote`), `DiscoverKind`, `DiscoveryRowLite` (protocol view of 03's `DiscoveryRow`) |
| `Util/Social/Friends/FriendsGroups.swift` | `friendsGroups.js` | `FriendsGroups`, `ChallengeEntry`, `ChallengeFigure`, `Rank` |
| `Util/Social/Friends/FriendsBluesky.swift` | `friendsBluesky.js` | `FriendsBluesky`, `BlueskySuggestion` |
| `Util/Social/Challenges/Challenge.swift` | `challenge.js` | `Challenge` (namespace), `ChallengeLifecycle`, `ChallengeMetric`, `ParticipantRow` |
| `Util/Social/Challenges/ChallengeEdit.swift` | `challengeEdit.js` | `ChallengeEdit`, `EditLock`, `TargetField`, `EditModel`, `EditFieldState`, `ChallengeEditDraft`, `ChallengeEditFields`, `FieldChange`, `EditProblem`, `LeaveModel` |
| `Util/Social/Challenges/ChallengeReadings.swift` | `challengeView.js` | `ChallengeReadings` (13-screens calls it `ChallengeView`; renamed, section 6), `HeroReading`, `ReadingFormat` (new) |
| `Util/Social/Groups/Groups.swift` | `groups.js` (words, window, measure, rule, colour, ranks, standing) | `Groups`, `WindowDays`, `Phase`, `RankOrder`, `RankedRow`, `Standing`, `BoardMeasure`, `GroupChoice`, `RowLine` |
| `Util/Social/Groups/GroupsJoin.swift` | `groups.js` (joining) | `JoinModel`, `JoinOption`, `JoinCheckin`, `ActionMain` |
| `Util/Social/Groups/GroupsDraft.swift` | `groups.js` (starting one) | `ScratchKind`, `ChallengeDraft`, `DraftMetric`, `MetricTarget` (new), `WinOption`, `DraftProblem`, `DraftStep`, `TakePart`, `ChallengeFields` |
| `Util/Social/Groups/GroupsNotes.swift` | `groupsNotes.js` | `GroupsNotes`, `ChallengeNote`, `ChallengeNoteInput` (was `NoteInput`) |
| `Util/Social/Spaces/SpacesView.swift` | `spacesView.js` | `SpacesView`, `SpaceGateInput`, `SpaceGate`, `RecheckWords`, `PrivateFormRow` (new), `GroupDraft`, `CleanGroupDraft`, `NewGroupProblem`, `FailedCreate`, `DeleteGroupWords`, `GroupBoardRow`, `RemoteSpaceReason` |
| `Util/Social/Spaces/SpacesCreate.swift` | `spacesCreate.js` | `GroupPlan`, `GroupStepOps`, `GroupStepsResult`, `GroupStepFailure`, `SpacesCreate.runGroupSteps` |
| `Util/Social/Engagement.swift` | `engagement.js` | `extension Engagement` (the 01-model enum), `Relationship` (03-services), `LikeCount` |
| `Util/Social/Moderation.swift` | `moderation.js` | `Moderation`, `ReportType`, `ReportTarget`, `ReportSubject`, `ReportFailure`, `PersonRef` |
| `Util/Social/Notifications.swift` | `notifications.js` | `Notifications`, `NotificationRow`, `NotificationType`, `NotificationTarget`, `NotificationDay` |
| `Util/Social/EffectiveProfile.swift` | `profile.js` | `EffectiveProfile`, `ProfileSessionLite` (13-screens calls it `Profile.effective`; renamed, section 6) |
| `Util/Social/Referrals.swift` | `referrals.js` | `Referrals`, `ReferralStep`, `ReferralCount`, `InvitesModel`, `InviteAnswer` |
| `Util/Social/AppViewState.swift` | `referrals.js`' `state` (00 §3.16, C-70) | `AppViewState` (`dark`, `unknown`, `live`, `offline`) |
| `Util/Social/Share/RichText.swift` | `richtext.js` | `RichText`, `RichSegment`, `Facet`, `FacetFeature`, `RichTextResult`, `ExternalEmbed`, `PostBudget` |
| `Util/Social/Share/ShareText.swift` | `shareText.js` | `ShareText`, `SharePayload`, `ShareKind`, `ShareSession`, `ShareFigure`, `ShareEvent`, `SummaryAnswer` |
| `Util/Social/Share/ShareCompose.swift` | `shareCompose.js` | `ShareCompose`, `ComposeMention`, `MentionStatus`, `DraftBudget`, `ComposeBlocker` |
| `Util/Social/Share/ShareBoard.swift` | `shareBoard.js` (12-screens lists `Boards/ShareBoard.swift`; one file, section 6) | `ShareBoard` |
| `Util/Social/Share/ShareLog.swift` | `shareLog.js` | `ShareLog` |
| `Util/Social/Share/ShareTriggers.swift` | `shareTriggers.js` | `ShareTriggers`, `TriggerOption` |
| `Util/Social/Share/OG.swift` | `og.js`, `appLink.js`, `api/share.js`'s landing rule | `AppLinks` (origin; instance methods `ogImageURL(_:)`, `shareURL(_:ref:)`, `buildAppLink(ref:path:params:)`, `shareDestination(query:)`, as 3.10; static `ogRouteParam(_:)`, new), `OGKind` |
| `Util/Routing/Permalinks.swift` | `permalinks.js` | `Permalinks`, `SplitURI`, `SpaceAddress`, `RecordRoute`, `ComposerKind` |

Conventions (as 04): value types, `Sendable`, no global mutable state, `now`
/ `cal: JSCalendar` / `locale: Locale` as parameters with JS-like defaults
(`now: Date = Date()`, `cal: JSCalendar = .current`, `locale: Locale = .current`),
`nil` for JS `null`/`undefined`, `String` raw values equal to the JS strings,
copy strings as `static let` with the exact characters. 00's C-31 overrides
the defaults: in TrackerKit `now`, `cal` and `locale` have none, and nor does
`viewer: UnitsViewer` (C-156); the fold dropped the 51 old defaults
the signatures below still showed (`now: Date = Date()`, `cal: JSCalendar
= .current`, `locale: Locale = .current`), so none is left.
No account is held anywhere either: every DID, handle, session and own-records
reading is an argument, the active account's (fact 22).

No new file is needed for this update: every new export fits a file above.
The new dependencies are 07's `Util/Measure/{Units,Figures,FigureHelpers}`,
08's `Util/Privacy/FieldPrivacy.swift`, and 09's
`Util/Workouts/WorkoutRoute.swift` (`route.js`) and
`Util/Workouts/Workout.swift` (`workout.js`, 09 §3.6). `AppViewState` has a
file of its own (00 §4, C-70), not a place in `Referrals.swift`.

### 3.2 Core text, numbers, URL encoding

Built in K1.1 (`Sources/TrackerKit/Util/Core/`, tests in
`Tests/TrackerKitTests/Util/Core/`, 5.1); the public surface as built, which
00 §3.10 also lists:

```swift
// Util/Core/JSText.swift
public enum JSText {
    /// ECMAScript WhiteSpace + LineTerminator (2.0.1). Not U+0085, U+180E or U+200B.
    public static func isWhitespace(_ s: Unicode.Scalar) -> Bool
    public static func trim(_ s: String) -> String          // String#trim (the pseudocode's jsTrim)
    public static func trimEnd(_ s: String) -> String       // String#trimEnd (jsTrimEnd)
    public static func collapseWS(_ s: String) -> String    // replace(/\s+/g, ' ')
    public static func removeAllWhitespace(_ s: String) -> String   // replace(/\s+/g, '')
    public static func utf16Count(_ s: String) -> Int
    /// s.slice(0, n) in UTF-16 units (a negative n counts from the end); a cut inside a pair drops the high surrogate.
    public static func utf16Prefix(_ s: String, _ n: Int) -> String
    /// s.lastIndexOf(needle) as a UTF-16 offset, -1 when absent.
    public static func utf16LastIndex(of needle: Character, in s: String) -> Int
    public static func scalars(_ s: String) -> [Unicode.Scalar]
    public static func scalarPrefix(_ s: String, _ n: Int) -> String
    /// UTF-8 bytes (TextEncoder; richtext.utf8Len reads it, nil as "").
    public static func utf8Count(_ s: String) -> Int
    /// trackerDraft.js#clampText: whole grapheme clusters, at most `graphemes` and at most `bytes` UTF-8 bytes.
    public static func clampText(_ s: String, graphemes: Int, bytes: Int = .max) -> String
    /// JS === on strings (code units, not canonical equivalence).
    public static func utf8Equal(_ a: String, _ b: String) -> Bool
}
// JS String(x) of a JSON value is 01's free function `jsString(_:)` (Util/Core/JSCoercion.swift),
// not a JSText member (00 §5).

// Util/Core/JSLocaleNumber.swift
public enum JSLocaleNumber {
    /// toLocaleString(locale, { minimumFractionDigits: d, maximumFractionDigits: d }) (2.0.2):
    /// shortest decimal, half away from zero in decimal, zero padded, grouped, keeps "-" on a negative that rounds to 0.
    /// At or past 1e21 every digit is printed (no exponent): C-159, shared with 07's formatNumberIn.
    /// NaN prints "NaN", ±∞ "∞" / "-∞"; `digits` is held to 0…100. The locale's symbols are read from its
    /// identifier alone and cached per identifier behind a Mutex (C-78).
    public static func fixed(_ n: Double, digits: Int, locale: Locale) -> String
    // toLocaleString() with no options is 04's JSFormat.formatNum(_:locale:): `plain` is gone (00 §5),
    // and `enGB(_:)` went before it (referrals.countWords follows the device locale, 2.0.2).
}

// Util/Core/FormURLEncoding.swift
public enum FormURLEncoding {
    /// application/x-www-form-urlencoded byte serializer (URLSearchParams).
    public static func encode(_ s: String) -> String
    /// URLSearchParams#toString over typed values (03's QueryItems): a nil value drops the pair, "" stays `key=`.
    public static func query(items: QueryItems) -> String
    /// Pairs in order; a nil or "" value drops the pair (og.js#qs, appLink.js).
    public static func queryDroppingEmpty(_ pairs: [(String, String?)]) -> String
    /// The WHATWG form parser (URL#searchParams): one leading "?" dropped, "+" → space, lenient %XX, bad UTF-8 → U+FFFD.
    public static func decodeForm(_ query: String) -> [(String, String)]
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
    // since ddecb23 (C-160): what FigureHelpers.itemTracker reads; each key only when the JS sets it
    public var dimension: String?            // raw; never on a connected tracker's item
    public var unitOverride: String?         // the owner's pin, raw; read only for the owner (07)
    public var entryMode: String?            // "workout" only (a cricket game's never rides)
    public var sport: String?                // raw as stored (untrimmed); only with entryMode "workout"
    public var connection: JSONObject?       // what a connected tracker counts, for its unit beside one (05 unitFor)
    public var route: String?                // a PUBLIC route's polyline only (fact 18); nil = no `route` key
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

    /// The figures holder's input (07 FigureItemFields, C-160): tracker, trackerUri, uri,
    /// inputMethod, unit, scale, dimension, unitOverride, fieldSchema (raw: `fieldSchema?.map(\.json)`),
    /// entryMode, sport, connection. `FigureHelpers.itemTracker(item.figureFields)` is the JS `itemTracker(item)`.
    public var figureFields: FigureItemFields { get }
    /// The same holder as 08's TrackerRef (3.4): `tracker`, else a RepoRecord with uri, rkey "", collection "".
    public var holderRecord: TrackerRef { get }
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
                     now: Date, includeUnlisted: Bool = false,
                     totalOf: ((TrackerRef, [EntryRef], String, Date) -> String?)? = nil) -> [FeedItem]
    /// runningItem
    static func running(_ clock: RunningClock?, trackers: [TrackerRef], now: Date, did: String? = nil,
                        cal: JSCalendar) -> FeedItem?
    /// entriesFromItems
    static func entries(from items: [FeedItem]) -> [String: [EntryRef]]
    /// trackerFromRow
    static func tracker(fromRow row: DiscoveryRow?) -> TrackerRef?
    /// broadcastItemFields (new): the public columns' values of an AppView or PDS row (2.2); nil stays nil.
    static func broadcastItemFields(schema: [JSONValue]?, _ fields: [JSONValue]?) -> [JSONValue]?
}

public enum FeedWords {
    public static func words(_ s: String?, max: Int = 22) -> String
    public static func isTextPayload(_ item: FeedItem?) -> Bool
    public static func isNotes(_ item: FeedItem?) -> Bool
    public static func entryText(_ item: FeedItem?, locale: Locale,
                                 viewer: UnitsViewer) -> String                               // feedEntryText
    public static func who(_ item: FeedItem?, myDid: String?) -> String                        // whoOf
    public static func track(_ item: FeedItem?) -> String                                      // trackOf
    public static func engagementWord(_ item: FeedItem?) -> String
}
```

`FeedItem` replaces the 03-services placeholder `public struct FeedItem { /* every key of §2.8.7 */ }`:
`FeedService.enrichEntries` fills it (CodingKeys equal the JS keys, so the
snapshot and the AppView row decode the same way).

Since `ddecb23`: `fromRecords` takes the tracker's `uri` and `space` too (the
JS builds `routeKey`'s holder from `tracker?.uri || ev.tracker` and
`tracker?.space`): `fromRecords(entryURI:entry:tracker:trackerURI:trackerSpace:profile:did:rkey:)`,
the two new parameters defaulting to nil. `buildFeed`, `forEntry`, `fromRecords`
and `mine` set `dimension`/`unitOverride` only from a tracker that is not
connected; `fromRecords` and `mine` filter `fields` (2.2) and set `route` only
through 08's `broadcastRoute`. Encoding omits each new key when nil, so an
item without them round-trips byte for byte as before. `entryText` takes
`viewer:` (07's figures; fact 19). The private
`shownFields` builds 08's `TrackerRef` from `item.tracker` when present (its
`uri` and `space`), else `uri: itemTracker(...).uri`, no space, and `value =
["fields": .array(schema)]`.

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

public struct FeedCardModel: Sendable, Hashable, Identifiable {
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
public struct ThreadReading: Sendable, Hashable { public var loaded: Bool; public var likeCount: Int; public var replies: Int
    public var liked: Bool = false }      // the thread's own reading of your like of the lead (useThread's `liked`)
public struct ItemCounts: Sendable, Hashable { public var likeCount: Int; public var likedByMe: Bool; public var commentCount: Int }
public struct EntryName: Sendable, Hashable { public var short: String; public var long: String }
public struct CardChip: Sendable, Hashable { public var id: String; public var text: String; public var color: String }   // label id or "grey"
public struct CardNote: Sendable, Hashable { public var id: String; public var tracker: String; public var color: String; public var text: String }
public struct CardRoute: Sendable, Hashable { public var polyline: String; public var color: String; public var label: String }   // new; color a label id or "grey"
public struct CardWords: Sendable, Hashable { public var meta: String; public var chips: [CardChip]; public var notes: [CardNote]; public var shown: Bool
    public var route: CardRoute? }       // new: nil = no `route` key (no public route on the card)
public struct CardGate: Sendable, Hashable { public var allowed: Bool; public var reason: String; public var needsEdge: Bool }

public enum FriendsFeed {
    public static let sessionGapMin = 15.0       // .infinity keeps one person's entries together whatever the day
    public static let ratingWords = ["Awful", "Low", "Okay", "Good", "Great"]
    public static let weekday = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    public static let month = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    public static let spaceReason = "Likes and replies aren’t available in a private space yet."
    public static let limitedReason = "Responses are limited here."

    public static func itemTime(_ item: FeedItem?) -> Double?
    public static func whenWords(_ ms: Double?, now: Date, cal: JSCalendar) -> String
    public static func checkinWords(_ name: String?) -> String
    public static func amountText(_ stored: Double?, scale: Double? = 0, unit: String = "", locale: Locale) -> String
    /// nil = do not show the item (a recorded miss on a yes/no).
    public static func itemReading(_ item: FeedItem?, locale: Locale, viewer: UnitsViewer) -> String?
    public static func itemNote(_ item: FeedItem?, locale: Locale, viewer: UnitsViewer) -> String
    /// `holder`: the item's tracker for 07's units and 08's fieldOnBroadcast (nil: each column's own visibility).
    public static func rowWords(_ schema: [FieldDef], _ fields: [FieldValue], holder: TrackerRef? = nil,
                                locale: Locale, viewer: UnitsViewer) -> String
    /// dates.js#routeDayWords, re-exported: forwards to 04's `Dates(cal:words:).routeDayWords(day, now:)`.
    public static func routeDayWords(_ day: String?, now: Date, dates: Dates) -> String
    /// cardRoute (new): the newest public route on a card, the lead first.
    public static func cardRoute(_ card: FeedCardModel?, now: Date, dates: Dates, viewer: UnitsViewer) -> CardRoute?
    public static func occurrenceIndex(records: [OccurrenceRecord], config: CheckinsValue?, model: CheckinModel)
        -> @Sendable (FeedItem?) -> FeedOccurrence?
    public static func clusterItems(_ items: [FeedItem], occurrenceOf: (FeedItem) -> FeedOccurrence? = { _ in nil },
                                    gapMin: Int = 60, leads: Set<String>? = nil, cal: JSCalendar) -> [FeedCardModel]
    /// `known`: the store has read your likes (`own == .known`); `unliked`: subjects you took back this session.
    public static func cardLikes(_ card: FeedCardModel?, likes: [LikeRef], known: Bool = true, unliked: Set<String>? = nil) -> CardLikes
    public static func answerableItem(_ it: FeedItem?) -> Bool
    public static func hasCounts(_ it: FeedItem?) -> Bool
    public static func withCounts(_ items: [FeedItem], counts: [String: ItemCounts]?) -> [FeedItem]
    /// `known`: the AppView has answered; `likesKnown` / `unliked`: cardLikes' `known` / `unliked`.
    public static func cardFigures(_ card: FeedCardModel?, likes: [LikeRef], known: Bool = true, likesKnown: Bool = true,
                                   unliked: Set<String>? = nil, thread: ThreadReading? = nil,
                                   needThread: Bool = false, countsReady: Bool = true, threadCount: Int = 0) -> CardFigures
    public static func listWords(_ names: [String]) -> String
    public static func entryNames(_ items: [FeedItem], locale: Locale, viewer: UnitsViewer) -> [EntryName]
    public static func offProfileWords(_ off: [String], total: Int) -> String?
    public static func cardWords(_ card: FeedCardModel?, now: Date, cal: JSCalendar, locale: Locale,
                                 viewer: UnitsViewer) -> CardWords
    /// No viewer → not allowed, reason "" (signed out). `own` is 05's OwnRecordsState for your follows.
    public static func cardGate(_ card: FeedCardModel?, viewerDid: String?, follows: (String?) -> Bool = { _ in false },
                                edge: Bool? = nil, own: OwnRecordsState = .known) -> CardGate
    public static func mergeOwnItems(_ appItems: [FeedItem], _ ownItems: [FeedItem]) -> [FeedItem]
    public static func dailyTarget(_ tracker: TrackerValue?) -> Double?     // the value: decorateAppItem has no TrackerRef to pass
    /// decorateOwnItem; `tracker` may be a synthetic value (decorateAppItem).
    public static func decorateOwnItem(_ item: FeedItem, tracker: TrackerValue?, defaultEngagement: String? = nil) -> FeedItem
    public static func decorateAppItem(_ item: FeedItem) -> FeedItem
}
```

`dailyTarget` takes the tracker value's `goal` and `scale` (decorateAppItem
builds a `TrackerValue` from the item's `goal`, `rating`, `scale`).

**The item's holder as 08's `TrackerRef`** (since `ddecb23`). The JS hands
`itemTracker(item)` to both 07 (figures) and 08 (`fieldOnBroadcast`,
`broadcastFields`), and to `workout.js`. Swift: 07 takes
`FigureHelpers.itemTracker(item.figureFields)` (a `FigureHolder`); 08 and the
workout port take `FeedItem.holderRecord`, `item.tracker` when the item has
one (your own item: the store record, its `space` included), else
`RepoRecord(uri: trackerUri ?? uri ?? "", rkey: "", collection: "", space: nil,
value: <the FigureHolder's value>)`. `collection: ""` because the JS holder
carries no `substrate`: 08's `FieldPrivacy` then reads it by its fields and
`isWorkout` by its `entryMode`, as the JS does. One computed property on
`FeedItem`, next to `figureFields`.

The workout calls (09's `Workout`, C-183) take that same holder through
their `TrackerRef?` overloads, which is `WorkoutSubject(item.holderRecord)`:
`Workout.isWorkout(item.holderRecord)`, `Workout.rowFigure(item.holderRecord,
fields: shown, viewer:)`, `Workout.rowReading(…)?.distanceText`, and the
sport resolved once, `Workout.sportEntry(of: item.holderRecord)`, for
`"A \(sport.noun)"` and `Workout.routeLabel(sport, day:distance:)`. The
subject keeps the holder's `uri` (`collection: ""` gives no substrate, so
`isWorkout` reads `entryMode`, as the JS's `{ uri, value }` does). That
`uri` is how `rowReading`'s 07 holder knows the owner, who reads their pin
on their own item. 09 §3.6 first wrote a feed item's subject
`WorkoutSubject(holder: value)`, which drops the `uri`; it now names the
record form too (section 6 item 13; settled by the fold).

`entryNames` reads `itemReading` and `itemNote`, so it takes `viewer:` too.
`itemNote` passes `holder: item.holderRecord` to `rowWords`.
`cardRoute`'s `i !== lead` compares positions, not values (2.3).

### 3.5 Friends occurrences, profile, groups, Bluesky

```swift
// Util/Social/Feed/FriendsOccurrences.swift
public enum FriendsOccurrences {
    public static func localDay(_ ms: Double, cal: JSCalendar) -> String
    public static func dayAfter(_ day: String?) -> String
    public static func occurrenceCursor(id: String?, latest: String?) -> String
    public static func isOccurrenceOf(_ rkey: String?, id: String?) -> Bool
    public static func checkinIds(_ config: CheckinsValue?, max: Int = 8) -> [String]
    /// Ordered (first-seen DID order): [(did, newestDay)].
    public static func authorsToRead(_ items: [FeedItem], viewerDid: String?, timeOf: ((FeedItem) -> Double?)? = nil,
                                     cal: JSCalendar) -> [(did: String, day: String)]
    public static func pageFor(id: String, records: [OccurrenceRecord]) -> [OccurrenceRecord]
}

// Util/Social/Friends/FriendsProfile.swift
public enum ProfileTab: String, CaseIterable, Sendable, Codable { case trackers, checkIns = "check-ins", badges, followers, following }
public struct CountWords: Sendable, Hashable { public var figure: String; public var noun: String }
public struct TileQuoteModel: Sendable, Hashable { public var text: String; public var date: String? }
public struct TrackerTile: Sendable, Hashable {
    public var uri: String?; public var color: String; public var title: String
    public var value: String?; public var unit: String; public var note: String; public var quote: TileQuoteModel?
}
public struct DiscoverKind: Sendable, Hashable { public var value: String; public var label: String; public var substrate: String; public var method: String?
    public var mode: String? }           // new: "generic" (A form) | "workout" (A workout); nil elsewhere
public enum FriendsProfile {
    public static let profileTabs: [(value: ProfileTab, label: String)]   // Trackers, Check-ins, Badges
    public static let peopleTabs: [ProfileTab]                              // followers, following
    public static let discoverKinds: [DiscoverKind]                         // DISCOVER_KINDS (11), order kept
    public static func profileTab(_ param: String?) -> ProfileTab?
    public static func isPeopleTab(_ tab: ProfileTab?) -> Bool
    public static func countWords(_ n: Double?, known: Bool, noun: String, locale: Locale) -> CountWords
    public static func levelChip(xp: Double?) -> String
    public static func streakWords(_ s: StreakResult?) -> String             // or (length, unit)
    public static func bestStreak(showStreak: Bool?, config: CheckinsValue?, records: [OccurrenceRecord], now: Date,
                                  model: CheckinModel) -> (length: Int, unit: SchedulePeriod)?
    public static func latestEntry(_ entries: [EntryRef]) -> EntryRef?
    public static func trackerTile(_ row: DiscoveryRow, entries: [EntryRef], now: Date, partial: Bool = false,
                                   dates: Dates, locale: Locale, viewer: UnitsViewer) -> TrackerTile
    public static func kindWords(_ row: DiscoveryRow) -> String
    public static func discoverTile(_ row: DiscoveryRow) -> TrackerTile
    /// `tile` is `tileBase(row)`; a row's `isWide` is the web's `wide`.
    public static func discoverDetails(_ row: DiscoveryRow, now: Date, cal: JSCalendar, locale: Locale,
                                       viewer: UnitsViewer) -> DiscoverDetails
    public static func matchesKind(_ row: DiscoveryRow, kind: String) -> Bool
    public static func tileLabel(_ tile: TrackerTile?) -> String
    public static func tileNames(_ rows: [DiscoveryRow], titleOf: ((DiscoveryRow) -> String?)? = nil,
                                 ownerOf: ((DiscoveryRow) -> String?)? = nil) -> [String]
}
```

`DiscoveryRow` is 03-services' (`uri, did, handle, kind, name, description,
icon, unit, saveCount, createdAt, record`). Tiles read `record` through
`TrackerValue(raw: record ?? [:])`.

Since `ddecb23`: the measured tile and goal read through 07 with
`FigureHolder(uri: row.uri, value: record)` (the row's `uri` names the owner,
so the owner reads their pin); the workout tile, `kindWords` and
`matchesKind` hand 09's `Workout` (through its `TrackerRef?` overloads,
C-183) and 08's `fieldOnBroadcast` a
`RepoRecord(uri: row.uri ?? "", rkey: "", collection: <dataset nsid>, value:
record)`, the JS `{ uri, substrate: 'dataset', value }` (for
`matchesKind` always a dataset collection: only the two `mode` kinds,
both `substrate: 'dataset'`, reach `isWorkout`, after the substrate
check; settled by the fold); the tile's
`sportOf(t)` is `Workout.sportEntry(of:)` on it, resolved once.
`workoutWeek` is
05's (`trackerPage.js`), passed the same holder, `entries` and `now`.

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
                                        cal: JSCalendar) -> [ChallengeEntry]
    public static func featuredChallenge(_ entries: [ChallengeEntry]) -> ChallengeEntry?
    public static func featuredFromDiscovery(_ items: [OpenChallenge], now: Date, cal: JSCalendar) -> ChallengeEntry?
    public static func featuredLine(_ entry: ChallengeEntry?, locale: Locale) -> String
    public static func firstName(displayName: String?, handle: String?) -> String
    public static func featuredKicker(_ entry: ChallengeEntry?, locale: Locale, cal: JSCalendar) -> String
    /// nil for a stopped status (indeterminate); a measured template in the viewer's units (fact 19).
    public static func challengeFigure(_ entry: ChallengeEntry?, status: GoalStatus?, rank: Rank? = nil, locale: Locale,
                                       viewer: UnitsViewer) -> ChallengeFigure?
    public static func figureText(_ fig: ChallengeFigure?) -> String
    public static func membersText(_ n: Double?) -> String
    public static func rankOf(_ rows: [RankedRow]) -> Rank?
}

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
    public var substrate: String?; public var inputMethod: String?
    public var entryMode: String?; public var sport: String?      // new: a workout's ("workout", the stored sport trimmed)
    public var scale: Double
    public var unit: String; public var rating: RatingDef?; public var fields: [JSONValue]; public var rollups: [JSONValue]
    public var dimension: String?                                 // new: set only when it measures (base unit and scale then)
}
public struct ParticipantRow: Sendable, Hashable { public var id: String; public var status: GoalStatus? }   // rankParticipants input (+ caller payload)
public enum Challenge {
    public static let templateKeys = ChallengeTemplate.templateKeys
    public static let substrates: [Substrate] = [.number, .time, .list, .dataset, .project]     // CHALLENGE_SUBSTRATES
    public static func rankDescriptor(_ v: ChallengeValue?, viewer: UnitsViewer) -> String     // "Most km" / "Most mi"
    /// challengeProgressFor: the goal engine is injected (04's GoalEngine). The stopped status
    /// (stopped = FieldPrivacy.challengeCountProblem) comes back before any entry is read.
    /// With no challenge goal, the tracker's own goal is read without countFrom and startDate (P9.3, 2.23):
    /// the challenge counts over its own days. The tracker passed in is not changed.
    public static func progress(_ v: ChallengeValue?, tracker: TrackerRef?, entries: [EntryRef], now: Date,
                                engine: GoalEngine) -> GoalStatus?
    /// challengeStoppedWords (new): "" unless status.stopped.
    public static func stoppedWords(_ status: GoalStatus?, trackerName: String?) -> String
    public static func rankParticipants<T>(_ rows: [T], progress: (T) -> Double?) -> [T]
    public static func templateFromTracker(_ t: TrackerRef?) -> JSONObject
    /// buildFields: 05's builder, `{ Drafts.buildFields($0, now: now, system: viewer.system) }` (00 §5).
    public static func templateFromDraft(_ draft: TrackerDraft, buildFields: (TrackerDraft) -> JSONObject) -> JSONObject
    public static func buildTemplate(tracker: TrackerRef? = nil, challenge: ChallengeRef? = nil, draft: TrackerDraft? = nil,
                                     icon: String = "", buildFields: (TrackerDraft) -> JSONObject) -> JSONObject?
    public static func metric(tracker: TrackerRef? = nil, challenge: ChallengeRef? = nil, draft: ChallengeMetricDraft? = nil,
                              serializeFields: (([JSONValue]) -> [JSONValue])? = nil,
                              serializeRollups: (([JSONValue], [String], [JSONValue]) -> [JSONValue]?)? = nil) -> ChallengeMetric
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
`GoalStatus` is 04's, built through its public memberwise init (every
field defaulted; 04 §3.5). The project branch builds one with `type:
"project"`, `unit: "milestones"`, `label: "<done> / <total> milestones"`;
the stopped status is 2.23's. `engine` is the caller's
`GoalEngine(cal:viewer:)` (04 §3.5).

Since `ddecb23`:
- 04's `GoalStatus` gains `public var stopped: ChallengeCountProblem? = nil`
  (08's type: `code` `"private"`, `key`, `label`), set only by
  `Challenge.progress` (C-153); every reader of a challenge status
  tests it first (`standingFor`, `boardSelfValue`, `heroReading`; and
  `challengeFigure` through `indeterminate`). The field joins
  `GoalStatus` with K2.4a (08's type) or K2.8 (`Challenge.progress`);
  the rest of `GoalStatus` is built (K2.2, `8075ecc8`), and stays
  Hashable with it.
- `templateKeys` is 01's `ChallengeTemplate.templateKeys`, which now lists
  `dimension` after `scale` (10 keys). `pickTemplate` then applies 2.23's four
  steps on the raw `JSONObject`; `withWorkout` rebuilds the object so
  `entryMode` and `sport` follow `inputMethod` (Swift's `JSONObject` is
  unordered, so the key order is only observable when the caller serializes
  through an ordered encoder: tests compare by value, plus one assertion on
  the key list where 5.15 gives it).
- `metric(...)`: `measured(out, dim)` reads `Units.measureFields(dim, picked:
  nil, system: .metric)` (no pick, so the system does not matter); `dim` is
  `Figures.measureFor(FigureHolder(tracker))?.dimension` (tracker),
  `measureFor(FigureHolder(uri: nil, value: template))` for a number
  challenge, and `cfg["dimension"]` for a `value` draft whose dimension
  `Units.isDimension` accepts. `serializeRollups` now also receives the
  serialized fields (05's `serializeRollups(rollups, numericKeys, fields)`).
- `compatibleTrackers` needs no viewer: `measureFor` only reads what a record
  measures, never a unit. It calls 08's `challengeCountProblem(t, goal:)`
  and 09's `Workout.isWorkout` / `Workout.storedSportOf`: on each tracker
  through the `TrackerRef?` overloads, on the template as
  `WorkoutSubject(jsObject: template)` (the JS passes the bare template
  object, `modeHolder`'s third shape). `storedSportOf` stays a `String?`
  (the stored id, trimmed): a sport the app doesn't know still matches
  only itself, so it is compared as a string, never resolved.

```swift
// Util/Social/Challenges/ChallengeEdit.swift
public enum EditLock: String, Sendable {
    case started = "Fixed once it starts.", ended = "Fixed: it has ended.", joined = "Fixed once someone else has joined."
    case unknown = "Fixed until who has joined can be read.", laterOnly = "Someone else has joined, so it can only move later."
    case laterUnknown = "It can only move later until who has joined can be read."
}
public enum TargetKind: String, Sendable { case amount, hours, count }
public struct TargetField: Sendable, Hashable { public var kind: TargetKind; public var value: Double; public var unit: String; public var step: Double
    public var editable: Bool = false; public var reason: String = "" }   // a measured target: value in the viewer's unit at its places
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
    public var also: Int; public var note: String }      // other challenges of yours that count with the copy, and the line that says so
public enum ChallengeEdit {
    public static func othersJoined(_ count: Double?, ownerIn: Bool = false) -> Int?
    public static func targetField(_ v: ChallengeValue, viewer: UnitsViewer) -> TargetField?
    public static func targetToStored(_ v: ChallengeValue, _ real: Double?, viewer: UnitsViewer) -> Int?
    public static func editModel(_ c: ChallengeRef, now: Date, others: Int? = nil, cal: JSCalendar,
                                 viewer: UnitsViewer) -> EditModel
    /// A measured target typed back as shown writes no goal (2.24 `untouched`).
    public static func editFields(_ c: ChallengeRef, draft: ChallengeEditDraft, model: EditModel,
                                  viewer: UnitsViewer) -> (fields: ChallengeEditFields?, problem: EditProblem?)
    public static func leaveModel(challenge: ChallengeRef?, participation: ParticipantRef?, tracker: TrackerRef?, entries: Int,
                                  participations: [ParticipantRef] = [], nameOf: ((String) -> String?)? = nil,
                                  locale: Locale) -> LeaveModel
}

// Util/Social/Challenges/ChallengeReadings.swift
public struct HeroReading: Sendable, Hashable { public var big: String?; public var unit: String; public var paired: Bool }
/// readingFormat (new): `unit` nil = the status's own (JS undefined).
public struct ReadingFormat: Sendable {
    public var fmt: @Sendable (Double) -> String
    public var target: @Sendable (Double) -> String
    public var unit: String?
}
public enum ChallengeReadings {
    public static func clamp01(_ n: Double) -> Double
    /// `target` nil = `fmt`; `unit` nil = the status's (`??`: "" stays ""). Stopped → big nil.
    public static func heroReading(_ s: GoalStatus?, fmt: (Double) -> String, target: ((Double) -> String)? = nil,
                                   unit: String? = nil) -> HeroReading
    public static func readingText(_ s: GoalStatus?, fmt: (Double) -> String, target: ((Double) -> String)? = nil,
                                   unit: String? = nil) -> String
    /// readingText(s, format): the ReadingFormat's three passed through.
    public static func readingText(_ s: GoalStatus?, format: ReadingFormat) -> String
    /// P9.2 (2.25): "" when it says nothing; else GoalPace.challengePaceWords(current: s.current ?? 0,
    /// target: s.target ?? 0, startDay: Groups.dayOf(v.startDate), endDay: Groups.dayOf(v.endDate), now: now,
    /// fig: fig, whole: counts, reaches: withTarget ? fig(s.target ?? 0) : "", cal: cal) (04 3.12),
    /// fig = Groups.challengeFigure(v, locale: locale, viewer: viewer). The challenge page and Home's card pass
    /// ChallengeLifecycle(Groups.phaseOf(v, now: now, cal: cal)) (3.7; fact 5).
    public static func paceLine(_ v: ChallengeValue?, status s: GoalStatus?, lifecycle: ChallengeLifecycle, now: Date,
                                withTarget: Bool = false, cal: JSCalendar, locale: Locale, viewer: UnitsViewer) -> String
    public static func valueFormatter(substrate: String?, status: GoalStatus?, template: JSONObject? = nil, goal: Goal? = nil,
                                      locale: Locale, viewer: UnitsViewer) -> @Sendable (Double) -> String
    public static func readingFormat(_ v: ChallengeValue?, status: GoalStatus?, locale: Locale,
                                     viewer: UnitsViewer) -> ReadingFormat
    public static func challengeCount(total: Int, active: Int, joined: Int) -> String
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
    /// rowLine: D12's row subtitle in its parts; `words` is "<rule> · <when>" (or `rule` alone).
    public struct RowLine: Sendable, Hashable { public var rule: String; public var when: String; public var words: String }

    public static let nameMax = 100
    // small words
    public static func ordinal(_ n: Double?) -> String
    public static func peopleWords(_ n: Int) -> String
    public static func memberWords(_ n: Int) -> String
    public static func joinedCount(_ n: Double?, locale: Locale) -> String
    // window
    public static func dayOf(_ iso: String?) -> String
    public static func dayIso(_ key: String?) -> String?
    public static func phaseOf(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> Phase
    public static func windowDays(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> WindowDays
    public static func whenWords(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> String
    public static func longDay(_ key: String, words: DateWords, cal: JSCalendar) -> String
    public static func dayMonth(_ key: String, words: DateWords, cal: JSCalendar) -> String
    public static func monthOf(_ key: String, words: DateWords, cal: JSCalendar) -> String
    public static func dayRange(_ start: String, _ end: String, words: DateWords, cal: JSCalendar) -> (from: String, to: String)
    public static func wholeMonth(_ v: ChallengeValue?, cal: JSCalendar) -> Bool
    // measure (new: 2.8 "What a challenge measures")
    /// challengeMeasured: a measured amount, not a count of days. No viewer: it reads what the template measures.
    public static func challengeMeasured(_ v: ChallengeValue?) -> Bool
    /// challengeUnit: the viewer's unit when measured ("km" / "mi"), else the template's (or bound column's) words; "" for time or a moving goal.
    public static func challengeUnit(_ v: ChallengeValue?, viewer: UnitsViewer) -> String
    // pace (P9.2, 2.8)
    /// challengeFigure: the figure ChallengeReadings.paceLine prints (04's GoalFigureFormatter, 3.12): a REAL record
    /// number in the challenge's nouns or units, and its amount in the reader's unit. `places` rounds every branch but
    /// a time or moving goal ("2h 30m"); `bare` and `trim` change nothing. Not FriendsGroups.challengeFigure.
    public static func challengeFigure(_ v: ChallengeValue?, locale: Locale, viewer: UnitsViewer) -> GoalFigureFormatter
    // rule
    public static func fmtFor(_ v: ChallengeValue?, kind: String? = nil, locale: Locale,
                              viewer: UnitsViewer) -> (Double?) -> String
    public static func hasTarget(_ v: ChallengeValue?) -> Bool
    public static func whatWords(_ v: ChallengeValue?, locale: Locale, viewer: UnitsViewer) -> String
    public static func ruleLine(_ v: ChallengeValue?, words: DateWords, cal: JSCalendar, viewer: UnitsViewer) -> String
    public static func ruleSentence(_ v: ChallengeValue?, now: Date, words: DateWords, cal: JSCalendar, viewer: UnitsViewer) -> String
    public static func rowLine(_ v: ChallengeValue?, now: Date, words: DateWords, cal: JSCalendar,
                               viewer: UnitsViewer) -> RowLine   // was rowSubtitle (→ .words)
    // colour
    public static func hashLabel(_ key: String?) -> TrackerLabel      // one of the six, never .grey (C-23)
    public static func challengeColor(_ c: ChallengeRef?, tracker: TrackerRef? = nil) -> String          // label id or "grey"
    public static func colorTrackerFor(_ c: ChallengeRef?, tracker: TrackerRef?, trackers: [TrackerRef],
                                       spaceOf: ((String?, String?) -> String?)? = nil) -> TrackerRef?
    public static func challengeEmoji(_ v: ChallengeValue?, trackerEmoji: String? = nil) -> String   // challengeGlyph until D-37
    // ranks
    public static func rankOrder(_ v: ChallengeValue?) -> RankOrder
    public static func rankRows(_ rows: [RankedRow], _ v: ChallengeValue?) -> [RankedRow]
    /// A days board passes a days formatter ("3 days") and unit "" (2.8); nil fmt is fmtFor(v), nil unit challengeUnit(v).
    /// A measured gap subtracts the two figures as they read (2.8 gapWords), so it needs the viewer.
    public static func gapWords(_ ranked: [RankedRow], _ v: ChallengeValue?, fmt: ((Double?) -> String)? = nil, unit: String? = nil,
                                viewer: UnitsViewer) -> String
    // standing
    public static func daysLogged(_ entries: [EntryRef], _ v: ChallengeValue?, now: Date, misses: Bool = false,
                                  cal: JSCalendar) -> (done: Int, of: Int)
    /// nil when status.stopped (step 0).
    public static func standingFor(v: ChallengeValue?, status: GoalStatus? = nil, board: [RankedRow]? = nil,
                                   entries: [EntryRef]? = nil, now: Date, cal: JSCalendar, locale: Locale,
                                   viewer: UnitsViewer) -> Standing?
    public static func boardMeasure(_ v: ChallengeValue?) -> BoardMeasure?
    /// Record numbers only, so no viewer; nil when status.stopped.
    public static func boardSelfValue(_ v: ChallengeValue?, status: GoalStatus? = nil, entries: [EntryRef]? = nil, now: Date,
                                      cal: JSCalendar) -> Double?
    public static func boardValue(_ v: ChallengeValue?, status: GoalStatus?, locale: Locale, viewer: UnitsViewer) -> String
    public static func eyebrowFor(space: Bool = false, atGroup: Bool = false, visibility: String?, count: Int? = nil) -> String
    public static func boardNote(_ v: ChallengeValue?, days: Bool = false, viewer: UnitsViewer) -> String
    public static func togetherWords(_ rows: [RankedRow], _ v: ChallengeValue?, locale: Locale, viewer: UnitsViewer) -> String
    // groups
    public static func tidTime(_ key: String?) -> Double?
    public static func groupChoices(_ groups: [(uri: String, name: String?, skey: String?)], words: DateWords) -> [GroupChoice]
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

/// A phase where a lifecycle is read (ChallengeReadings.paceLine): case for case, never fails.
public extension ChallengeLifecycle {
    init(_ phase: Groups.Phase)      // .upcoming → .upcoming, .active → .active, .ended → .ended
}
```

**A phase passed as a lifecycle.** Home's challenge card and the
challenge page pass `phaseOf`'s phase where `challengeView.js` names a
lifecycle: `paceLine(v, status, phaseOf(v, now), now, { withTarget: true })`
(`HomeChallenge.jsx` lines 90 and 153), and `paceLine(v, status, phase,
now)` with `phase = phaseOf(v, now)` (`Challenge.jsx` lines 582 and
756). `Groups.Phase` and `ChallengeLifecycle` hold the same three
values, so Swift converts with `ChallengeLifecycle(phase)`, which never
fails (no `rawValue` lookup, no force unwrap). One initializer, not
an overload of `paceLine` taking `Groups.Phase`: each
reader of a lifecycle keeps one signature, and a later one takes a phase
the same way. It is declared in `Groups.swift` (section 4's step 7),
which already reads `Challenge.swift` (step 6), so `Challenge.swift`
names nothing of `Groups`. `FriendsGroups.challengeEntries` converts the
same way.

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
    static func joinable(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> Bool
    static func notInvited(_ c: ChallengeRef?, viewerDid: String?) -> Bool
    static func actionWords(_ main: ActionMain?, name: String?) -> String
    /// No viewer: a measured challenge names its dimension ("measures distance"), any other its template's own unit.
    static func qualifyWords(_ c: ChallengeRef?, tracker: TrackerRef?, words: DateWords, cal: JSCalendar) -> String
    static func copyWords(alsoAsks: String = "") -> String
    /// boardScope reads challengeUnit ("November km" / "November mi").
    static func joinSentence(_ c: ChallengeRef?, words: DateWords, cal: JSCalendar, viewer: UnitsViewer) -> String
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
    public var dimension: String? = nil                                 // new: a scratch amount's Measures (Units.isDimension), else nil
    public var win: String? = nil; public var target: String = ""; public var name: String = ""
    public var start: String; public var end: String; public var `where`: DraftWhere = .public
    public var group: String? = nil; public var groupName: String = ""; public var invitees: [Mention] = []; public var takePart: Bool = true
}
public struct DraftMetric: Sendable, Hashable {
    public var substrate: Substrate; public var inputMethod: String?; public var unit: String; public var scale: Int; public var rating: RatingDef?
    public var dimension: String? = nil      // new: set only when it measures; unit and scale are then the base's (Units.measureFields)
    public var entryMode: String? = nil      // new: "workout" from a workout tracker (words only; the template carries the record's)
    public var sport: String? = nil          // new: the stored sport trimmed, when there is one
}
/// metricTarget (new): how an amount target is typed. `decimals` nil = the field's own.
public struct MetricTarget: Sendable, Hashable { public var unit: String; public var step: Double; public var decimals: Int? }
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
    /// No viewer: Units.measureFields(dim, picked: nil, …) gives the base whatever the system.
    static func metricOf(_ d: ChallengeDraft?, trackers: [TrackerRef]) -> DraftMetric?
    static func winOptions(_ m: DraftMetric?, viewer: UnitsViewer) -> [WinOption]          // "Most km" / "Most mi"
    static func targetKind(_ m: DraftMetric?) -> TargetKind
    static func metricTarget(_ m: DraftMetric?, viewer: UnitsViewer) -> MetricTarget
    /// A measured reach target is typed in the viewer's unit and stored in the base (Figures.displayToStoredNumber).
    static func goalForWin(_ win: String?, _ m: DraftMetric?, target: String? = nil, viewer: UnitsViewer) -> JSONObject?   // key order kept
    static func scratchTemplate(_ m: DraftMetric?) -> JSONObject                             // + dimension when it measures
    static func defaultDates(now: Date, cal: JSCalendar) -> (start: String, end: String)
    static func emptyDraft(now: Date, cal: JSCalendar) -> ChallengeDraft
    /// Reads only winOptions' ids, which no viewer changes, so it takes none (a private winIDs(m)).
    static func draftProblem(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], now: Date, step: DraftStep? = nil,
                             cal: JSCalendar) -> DraftProblem?                   // step nil = 'all'
    static func draftBlocker(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], now: Date, step: DraftStep? = nil) -> String
    static func bindsAsIs(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> Bool
    static func takePartWords(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> TakePart
    static func setupLeaves(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> Bool
    static func challengeFields(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], myDid: String? = nil,
                                viewer: UnitsViewer) -> ChallengeFields?
    static func draftRule(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], words: DateWords, cal: JSCalendar,
                          viewer: UnitsViewer) -> String
}

// Util/Social/Groups/GroupsNotes.swift
public struct ChallengeNoteInput: Sendable, Hashable { public var uri: String?; public var did: String?; public var text: String?; public var createdAt: String? }
public struct ChallengeNote: Sendable, Hashable, Identifiable { public var id: String; public var uri: String?; public var did: String?; public var text: String; public var createdAt: String; public var mine: Bool }
public enum GroupsNotes {
    public static let noteMax = 1500
    public static func mergeNotes(read: [ChallengeNoteInput], kept: [ChallengeNoteInput], myDid: String?) -> [ChallengeNote]
    public static func noteAuthor(_ note: ChallengeNote?, displayName: String?, handle: String?, space: Bool = false) -> String
    public static func notesPrivacy(visibility: String?, space: Bool = false) -> String
}
```

**`Mention` is `Hashable`** (C-69): 03 declares `public struct Mention:
Sendable, Hashable, Codable`, so `ChallengeDraft: Hashable` (here,
`invitees: [Mention]`) and `SharePayload: Hashable` (3.10, `mentions:
[Mention]?`) synthesize. Synthesized `Hashable` can only be added in the
file that declares the type, which is why the fix was 03's.

**The viewer (since `ddecb23`).** Every function above that prints or reads
a measured figure takes `viewer: UnitsViewer` with no default (C-150;
07's C-156): `challengeUnit`, `fmtFor`, `whatWords`, `ruleLine`,
`ruleSentence`, `rowLine`, `gapWords`, `standingFor`, `boardValue`,
`boardNote`, `togetherWords`, `joinSentence`, `winOptions`, `metricTarget`,
`goalForWin`, `challengeFields` and `draftRule`. The JS reads the store's
units viewer implicitly; the Swift screen passes the one it has. A challenge
reads through its template (a bare spec, `FigureHolder(uri: nil, value:
template)`), so a pin never applies (07's `Figures` with `owner: nil`).
`measure(v)` (private) is `FigureHelpers.goalFigureOpts(holder, goal:)`
(07; JS `figureHelpers.js`, which `groups.js` imports), else
`FigureOpts()` (the JS's `{}`) for a number template
`Figures.isMeasured(holder)`, else nil; it is the same for every viewer,
which is why `challengeMeasured`, `qualifyWords`, `metricOf`,
`boardSelfValue` and `draftProblem` take none. `movingGoal` and
`workoutSport` read 09's `Workout.isMovingField` and `Workout.sportOf` on
the bare template, `WorkoutSubject(jsObject: template)` (C-183).
`workoutSport` keeps `sportOf`'s `Sport?` (nil when the template is not a
workout, the fallback for an unknown sport), and that `Sport` is what
`Workout.countWords` and the "Most runs" words take.

`ChallengeDraft.scale` is a `Double`: the JS keeps what the field typed
(`scale: '1'` in check-groups) and `clamp6` coerces it with `Number`, so the
screen converts the text with `jsNumber` (NaN → 0) before storing it;
`emptyDraft` holds `0`, as the JS. `target` stays a `String` (the JS keeps
`''` and tests `typedNumber(target) > 0`, so `"2,5"` is 2.5 and `"1,500"` 1500
in English; every reader of a draft takes the viewer's `locale:`). `goalForWin` returns a `JSONObject`,
which is unordered (C-33): a test against the JS output compares semantically
(`JSONValue ==`), never the serialized key order.

### 3.8 Spaces

```swift
// Util/Social/Spaces/SpacesCreate.swift
public struct GroupPlan: Sendable, Hashable { public var owner: String?; public var members: [String]; public var name: String }
public enum GroupStepFailure: String, Sendable, Codable { case space, members, name }
public struct GroupStepsResult: Sendable {
    public var uri: String?; public var failed: GroupStepFailure?; public var pending: [String]; public var named: Bool
    public var error: (any Error)?          // not Hashable; tests read failed/pending/named/uri
}
public protocol GroupStepOps: Sendable {
    func createSpace() async throws -> String?
    func putMember(_ uri: String, _ did: String) async throws
    func writeName(_ uri: String) async throws
}
public enum SpacesCreate {
    public static func groupMembersToAdd(owner: String?, members: [String?]) -> [String]
    public static func runGroupSteps(_ plan: GroupPlan, resume: GroupStepsResult?, ops: some GroupStepOps) async -> GroupStepsResult
}

// Util/Social/Spaces/SpacesView.swift
public struct SpaceGateInput: Sendable, Hashable {       // SpaceStore's state, as spaceGate reads it
    public var status: String?; public var supported: Bool; public var reason: String?
    public var error: String?; public var errorStatus: Int?; public var groupCount: Int
    public init(status: String?, supported: Bool, reason: String?, error: String?, errorStatus: Int?, groupCount: Int)
}   // the store side is 02's `SpaceStore.gateInput: SpaceGateInput` (00 §5); the screens pass it, the active account's (fact 22)
public enum SpaceGateState: String, Sendable { case checking, ready, off }
public struct SpaceGate: Sendable, Hashable { public var state: SpaceGateState; public var reason: String?; public var title: String?; public var line: String?; public var after: String? }
public struct RecheckWords: Sendable, Hashable { public var text: String; public var quiet: Bool }
public struct GroupDraft: Sendable, Hashable { public var name: String; public var description: String; public var members: [String] }  // members: DIDs or "did" strings
public struct CleanGroupDraft: Sendable, Hashable { public var name: String; public var description: String?; public var members: [String] }
public struct NewGroupProblem: Sendable, Hashable { public var field: String?; public var message: String }
public enum FailedCreate: Sendable, Hashable { case made(String), none, unsure }
public struct DeleteGroupWords: Sendable, Hashable { public var description: String; public var button: String }
public struct GroupBoardRow: Sendable, Hashable { public var id: String; public var rank: Int; public var name: String; public var value: String; public var fraction: Double; public var you: Bool; public var href: String?; public var trackerURI: String? { get } /* href when it is an address (01 isAtURI): the tracker a press opens; nil: a profile */ }
/// formsWithPrivateColumns' row (new): Just you's row for a form outside a space that keeps
/// private columns, or a workout's routes, in the personal space.
public struct PrivateFormRow: Sendable, Hashable, Identifiable {
    public var uri: String; public var name: String          // name trimmed, else "Untitled"
    public var columns: [String]                             // the private columns' labels trimmed, else their keys
    public var routes: Bool                                  // FieldPrivacy.hasPrivateRoutes
    public var subtitle: String; public var tracker: TrackerRef
    public var id: String { uri }
}
public enum RemoteSpaceReason: String, Sendable { case unsupported, personal, offline, refused, signin, signedOut = "signedout", missing, partial, error }
public enum SpacesView {
    public static let groupNameMax = 100, groupAboutMax = 300
    public static func spaceGate(_ sp: SpaceGateInput, online: Bool = true) -> SpaceGate
    public static func recheckWords(before: SpaceGate?, _ sp: SpaceGateInput, online: Bool = true, answered: Bool = true) -> RecheckWords
    public static func spacesRowValue(_ sp: SpaceGateInput) -> String
    public static func trackersInSpace(_ trackers: [TrackerRef], space: String?, spaceOf: (TrackerRef) -> String?) -> [TrackerRef]
    /// `columns` nil = not counted (then `forms` reads); `forms` and `routes` 0 = none (2.27).
    public static func personalWords(exists: Bool, count: Int, forms: Int = 0, columns: Int? = nil, routes: Int = 0) -> String
    /// Sorted by name with `jsLocaleCompare` (01); a tracker in a space is never one of these.
    public static func formsWithPrivateColumns(_ trackers: [TrackerRef], spaceOf: (TrackerRef) -> String?) -> [PrivateFormRow]
    /// format.js#namesWords, re-exported: forwards to 04's `JSFormat.namesWords`.
    public static func namesWords(_ names: [String?]) -> String
    public static func groupRowWords(mine: Bool, members: Int?) -> String
    public static func groupDraftHasContent(_ d: GroupDraft) -> Bool
    public static func newGroupProblem(_ d: GroupDraft, online: Bool = true, supported: Bool = true) -> NewGroupProblem?
    public static func cleanGroupDraft(_ d: GroupDraft, myDid: String?) -> CleanGroupDraft
    public static func newGroupWhy(_ d: GroupDraft, online: Bool = true, supported: Bool = true, tried: Bool = false, outcome: String? = nil) -> String
    public static func afterFailedCreate(before: [String], after: [(uri: String, mine: Bool)], listed: Bool = true) -> FailedCreate
    public static func halfMadeGroup(before: [String], after: [(uri: String, mine: Bool)]) -> String?
    public static func halfMadeWords(failed: GroupStepFailure?, pending: [String], owner: String?, picked: Int) -> String
    public static func deleteGroupWords(trackers: [(name: String?, entries: Int)]) -> DeleteGroupWords
    // in Groups: public static func boardRows(_ ranked: [RankedRow], _ v: ChallengeValue?, days: Bool = false,
    //     hrefFor: ((String, RankedRow) -> String?)? = nil, locale: Locale, viewer: UnitsViewer) -> [GroupBoardRow]
    public static func groupPlace(_ ranked: [RankedRow]) -> Groups.Standing?          // kind unused ("")
    public static func boardLine(_ ranked: [RankedRow], _ v: ChallengeValue?, locale: Locale, viewer: UnitsViewer) -> String
    public static func remoteSpaceWhy(_ reason: RemoteSpaceReason?) -> String
    public static func spaceReadReason(status: Int?, code: String?, message: String?) -> RemoteSpaceReason   // nil error → .error
}
```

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
    static func canEngage(ownerDid: String?, viewerDid: String?, mode raw: String?, rel: Relationship? = nil) -> Bool   // nil or "" viewer → false
    static func needsOwnerEdge(_ raw: String?) -> Bool
    static func needsViewerEdge(_ raw: String?) -> Bool                          // followers, mutuals (raw)
    /// FOLLOWS_UNKNOWN / FOLLOW_WAITS: entries for `.failed` and `.offline` only (`[own] ?? ""` reads the JS `[own] || ''`).
    static let followsUnknown: [OwnRecordsState: String]
    static let followWaits: [OwnRecordsState: String]
    static func blockedReason(_ raw: String?) -> String
    /// `known` false: the AppView's likedByMe stands for yours unless `unliked` holds `uri` (2.10).
    static func likeCountWithLocal(likeCount: Int?, likedByMe: Bool?, uri: String?, likes: [LikeRef],
                                   known: Bool = true, unliked: Set<String>? = nil) -> LikeCount
}
```

The two tables as Swift: `followsUnknown[.failed]` =
`Likes and replies wait for who you follow, which couldn’t be loaded.`,
`followsUnknown[.offline]` = `Likes and replies wait for who you follow, which loads when you’re back online.`;
`followWaits[.failed]` = `Who you follow couldn’t be loaded.`,
`followWaits[.offline]` = `Who you follow loads when you’re back online.`;
no `.wait` or `.known` entry (05's `OwnRecordsState` has exactly `known`,
`wait`, `offline`, `failed`; it must be `Hashable` to key them).

`Relationship` is 03-services' (`viewerFollowsOwner: Bool?`, `ownerFollowsViewer: Bool?`).

```swift
// Util/Social/Moderation.swift
public enum ReportType: String, CaseIterable, Sendable, Codable { case account, tracker, entry, comment, challenge }
public struct ReportTarget: Sendable, Hashable, Codable {
    public var type: String; public var did: String?; public var uri: String?; public var collection: String?
    public var handle: String?; public var name: String?; public var label: String?; public var trackerName: String?; public var noun: String?
}
public struct PersonRef: Sendable, Hashable { public var did: String?; public var handle: String?; public var name: String?; public var avatar: String? }   // did, avatar: 13's (C-70); whoWords and personWords read handle and name only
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
    public var actorDid: String?; public var actorHandle: String?; public var groupName: String?
    public var subjectUri: String?; public var subjectCollection: String?
    public var record: JSONObject?; public var indexedAt: String?; public var createdAt: String?
    // CodingKeys: actor_did, actor_handle, group_name, subject_uri, subject_collection, indexed_at, created_at
}
public enum NotificationTarget: Sendable, Hashable { case profile(did: String, handle: String?), challenge(String), activity(String), group(ref: String), record(String) }
public struct NotificationDay: Sendable, Hashable { public var key: String; public var label: String; public var today: Bool; public var count: Int; public var countText: String; public var rows: [(n: NotificationRow, at: Date?)] }
public enum Notifications {
    public static let typeWord: [String: String]      // TYPE_WORD
    public static func time(_ n: NotificationRow?) -> Double          // ms; 0 when both fields empty; NaN when unparseable
    public static func text(_ n: NotificationRow?) -> String
    public static func target(_ n: NotificationRow?) -> NotificationTarget?
    public static func clock(_ n: NotificationRow?, cal: JSCalendar) -> String
    public static func groupByDay(_ rows: [NotificationRow], now: Date, cal: JSCalendar, words: DateWords) -> [NotificationDay]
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

// Util/Social/AppViewState.swift (its own file, 00 §4; C-70)
public enum AppViewState: String, Sendable { case dark, unknown, live, offline }   // offline: 13's profile screens only

// Util/Social/Referrals.swift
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
    public static func referralSteps(badges: [Badge] = Leveling.badges, tiers: [(min: Int, name: String)] = ReferralLadder.tiers) -> [ReferralStep]
    public static func stepWords(_ s: ReferralStep?) -> String
    public static func peopleWords(_ n: Int) -> String
    public static func nextStep(_ count: Double?, steps: [ReferralStep]) -> NextStep?
    /// The figure is formatNum(c) in `locale` (no longer pinned to en-GB).
    public static func countWords(count: Double? = 0, state: AppViewState = .dark, online: Bool = true, loading: Bool = false, failed: Bool = false,
                                  locale: Locale) -> ReferralCount
    public static func invitesModel(count: Double? = 0, state: AppViewState = .dark, online: Bool = true, loading: Bool = false, failed: Bool = false,
                                    badges: [Badge] = Leveling.badges, tiers: [(min: Int, name: String)] = ReferralLadder.tiers,
                                    locale: Locale) -> InvitesModel
    public static func answerWords(_ a: InviteAnswer?, name: String?, offline: Bool = false, followed: Bool = false) -> String
    public static func inviteQuestion(_ name: String?) -> String
}
```

(Tuples inside `Hashable` structs do not compile; use small named structs
`ReferralBadge { id, name }` and `InvitesProgress { value, max, words }`. The
sketches above show the shape.)

`AppViewState.offline` (C-70) is 13's, for the profile screens. `countWords`
tests only `.dark` and `.unknown`, as the JS tests `'dark'` and `'unknown'`, so
`.offline` reads as `.live` here. The invites page says offline through
`online: false`, never through `state`.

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
public struct ShareFigure: Sendable, Hashable { public var valueText = ""; public var period = ""; public var total = false; public var streak = 0 }
public struct SummaryAnswer: Sendable, Hashable {
    public var tracker: TrackerRef?; public var text: String; public var entries: [EntryRef] = []
    public var route: String? = nil      // new: a workout's stored PUBLIC polyline (the entry's), never a part's
}
public enum ShareText {
    public static var appName: String { AppInfo.name }        // APP_NAME: read, never copied
    public static var tagline: String { AppInfo.tagline }     // APP_TAGLINE, "Track anything in your life, alone or with friends."
    public static let groupsPath = "/friends/groups", boardPath = "/trackers/board"
    public static let summaryAnswerMax = 60
    public static func logPostText(trackerName: String?, kind: String?, valueText: String?, streak: Int?, note: String?, custom: String?,
                                   includeStreak: Bool = true, event: ShareEvent = .log, period: String = "", total: Bool = false) -> String
    public static func logCardEmbed(link: String, trackerName: String?, event: ShareEvent = .log, valueText: String?, streak: Int?,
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
    /// The message's unit is Figures.figureUnit(template) in the composer's units (D-25: "the most mi").
    public static func challengeInvitePayload(challenge: ChallengeRef?, value: ChallengeValue? = nil, mentions: [ComposeMention?] = [],
                                              session: ShareSession? = nil, to: String? = nil, links: AppLinks,
                                              viewer: UnitsViewer) -> SharePayload?
    public static func reportSharePayload(title: String?, widgetCount: Int = 0, session: ShareSession? = nil, to: String? = nil,
                                          dashboard: DashboardRef? = nil, links: AppLinks) -> SharePayload?
    public static func widgetSharePayload(heading: String?, headline: (value: String, unit: String?, sublabel: String?)?,
                                          session: ShareSession? = nil, to: String? = nil, tracker: TrackerRef? = nil, links: AppLinks) -> SharePayload?
    public static func shareableAnswer(_ a: SummaryAnswer?) -> Bool
    /// datasetShareLine (new): a form's answer line from each row's PUBLIC value (FieldPrivacy.broadcastValue),
    /// a workout's in its sport's words ("Ran 10.2 km in 52:10"); "" with no rows.
    public static func datasetShareLine(_ tracker: TrackerRef?, rows: [EntryRef], locale: Locale,
                                        viewer: UnitsViewer) -> String
    public static func fitPostLines(head: String = "", lines: [String], tail: String = "") -> String
    /// og gains summaryRoute's `route` and `color` (TrackerLabels.colorIdOf(tracker).rawValue, C-23) when exactly
    /// one shown answer has a route and FieldPrivacy.routeVisibility(tracker) == .public.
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
    // Static functions (00 §5): each but chartHeldBack takes the `now`, `cal`, `locale` and `viewer` the tiles drew with (2.18)
    // and hands them to 05's `Dashboard` functions (`widgetTile`, `boardCharts`, `boardName`).
    /// chartHeldBack (new): the chart reads a column, total or count whose input isn't public (2.18).
    public static func chartHeldBack(_ w: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef]) -> Bool
    /// Now also false when chartHeldBack; the figures read FieldPrivacy.broadcastRows.
    public static func chartShareable(_ w: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef],
                                      now: Date, cal: JSCalendar, locale: Locale, viewer: UnitsViewer) -> Bool
    public static func chartLine(_ w: WidgetRef, tracker: TrackerRef, entries: [EntryRef],
                                 now: Date, cal: JSCalendar, locale: Locale, viewer: UnitsViewer) -> String
    public static func chartSharePayload(widget: WidgetRef?, tracker: TrackerRef?, entries: [EntryRef], session: ShareSession?,
                                         links: AppLinks, now: Date, cal: JSCalendar, locale: Locale,
                                         viewer: UnitsViewer) -> SharePayload?
    public static func boardSharePayload(board: DashboardRef?, widgets: [WidgetRef], trackers: [TrackerRef],
                                         entriesByTracker: [String: [EntryRef]], session: ShareSession?,
                                         links: AppLinks, now: Date, cal: JSCalendar, locale: Locale,
                                         viewer: UnitsViewer) -> SharePayload?
}
```

`Dashboard` is 05's namespace in `Util/Boards/Dashboard.swift` (`widgetTile`,
`boardCharts`, `boardName`; 12-screens only lists it), so this file does not
re-derive tiles; the board record is `board: DashboardRef` (the JS
`dashboard`), as 00 §5 renames it.

```swift
// Util/Social/Share/ShareLog.swift
public enum ShareLog {
    public static func goalPeriodWords(_ g: Goal?) -> String
    /// A measured tracker's valueText is Figures.measuredFigure in the composer's units (2.19).
    /// A reach summed: period = goalPeriodWords(goal), else "since \(GoalPace.dayText(since, now:, cal:, locale:))"
    /// when since = engine.countFromDay(goal, agg: "sum", tracker: t) is not "" (P9.3), else "" and total.
    public static func logShareFigure(_ t: TrackerRef?, entries: [EntryRef], valueScaled: Int? = nil, now: Date,
                                      engine: GoalEngine, metrics: Metrics, locale: Locale, cal: JSCalendar,
                                      viewer: UnitsViewer) -> ShareFigure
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
    public var origin: String                         // AppConfig.webAppURL's absolute string, trailing "/" stripped; "" when unset (C-35)
    public init(origin: String?)
    public func ogImageURL(_ params: [(String, String?)]) -> String       // "<origin>/api/og?<qs>"
    public func shareURL(_ params: [(String, String?)], ref: String?) -> String    // "<origin>/s?<qs>&ref=<ref minus @>"
    public func buildAppLink(ref: String?, path: String = "/", params: [(String, String?)] = []) -> String
    /// Where api/share.js sends someone who opens a /s link (2.21): a path (and query) on this
    /// origin, CALLBACK_PARAMS dropped, `ref` set from the link's own `ref` minus one "@"; "/" for anything off-site.
    public func shareDestination(query: [(String, String)]) -> String
    /// og.js#ogRouteParam (new): a stored public polyline made coarse for the card (09's WorkoutRoute.coarseRoute
    /// at 80 points, precision 4, ogExtraTrim 25, at most ogMaxChars 600); nil = send no key.
    public static func ogRouteParam(_ polyline: String?) -> String?
}
public enum OGKind: String, Sendable { case log, goal, record, streak, challenge, referral, profile }   // the kinds the app sends (api/og.js also labels `invite`)
```

**Since `ddecb23`.** The iOS app builds the `/api/og` and `/s` URLs; it
never draws the card. `api/og.js`' route drawing (2.21, the box, the stroke,
the colours) and `api/share.js`' forwarding stay web functions, so nothing in
Swift ports them (I-63). `ogRouteParam` is one call to 09's
`WorkoutRoute.coarseRoute` (`route.js`): until that port lands, a summary
with a route simply carries no `route` key (the card without a line, which
is what the web sends whenever the coarse line comes back null).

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
    public static func parseRecordRoute(_ pathname: String?) -> RecordRoute?
    public static func isFlowPath(_ pathname: String?, firstRun: Bool = false, busy: Bool = false) -> Bool
    public static func composer(forCollection nsid: String?) -> ComposerKind?
}
```

---
## 4. Port order and dependencies

| Step | Files | Needs (this file / other specs) | Unblocks |
|---|---|---|---|
| 1 | `JSText`, `JSLocaleNumber`, `FormURLEncoding` / `URIComponent` (built, K1.1) | 01 `jsNumberString`, 04 `formatNum` | every module below |
| 2 | `RichText`, `AppLinks` (`OG.swift`) | 1 | `PostService.sendComposedPost` (03), every share payload |
| 3 | `Engagement` extension, `Moderation`, `Notifications`, `EffectiveProfile` | 1, 01 enums, 04 `DateWords`, 05 `OwnRecordsState` | cards, thread, report sheet, You |
| 4 | `Permalinks` | 01 `SpaceURI`, `TrackerCollection` | router, Universal Links, share paths |
| 5 | `FeedItem` (+ `buildFeed`, `FeedWords`) | 1, 01 lenses, 04 `formatReading`, `formatDurationPadded`, `GameModel.resultWord`; 07 `Figures`, `FigureHelpers` (`FigureItemFields`); 08 `FieldPrivacy` (`fieldOnBroadcast`, `broadcastFields`, `broadcastValue`, `broadcastRoute`); 09 `Workout` (`isWorkout`, `sportEntry(of:)`, `rowFigure`, `rowReading`) | `FeedService.enrichEntries` (03) must produce this type |
| 6 | `Challenge` (`challenge.js`) | 01 lenses, 04 `GoalEngine` (04 §4 step 8, built in K2.2), `Rollup`; 07 `Units.measureFields`, `Figures.measureFor`, `figureUnit`; 08 `challengeCountProblem`, `stripForTemplate`; 09 `Workout` (`isWorkout`, `storedSportOf`) | Groups, FriendsGroups, store `challengeSelfProgress`, `joinChallengeByClone` |
| 7 | `ChallengeReadings`, `Groups` (+ `GroupsJoin`, `GroupsDraft`), `ChallengeEdit`, `GroupsNotes` | 4 (none), 6, 04 `JSCalendar`, `DateWords`, `Scale`; 07 `Figures` (the goal helpers, `displayToStoredNumber`, `figureStep`, `figureDecimals`); 09 `Workout` (`sportOf`, `countWords`, `isMovingField`); 05 `Drafts.buildFields` (closure); 04 `GoalPace` (`challengePaceWords`) and `GoalFigureFormatter` (04 §4 step 8, built in K2.2; 04 §3.12: `ChallengeReadings.paceLine` and `Groups.challengeFigure` read them, P9.2) | Groups screen, challenge page, New challenge, Home rail, intents |
| 8 | `FriendsOccurrences`, `FriendsFeed` | 5, 3, 04 `CheckinModel`, `DatasetSchema.fieldDisplay`, `TrackerLabels`, `Dates.routeDayWords`, 05 `OwnRecordsState`; 07 `Figures`; 08 `FieldPrivacy`; 09 `Workout` (`sportEntry(of:)`, `routeLabel`, `rowReading`) | Friends feed, activity page |
| 9 | `FriendsProfile`, `FriendsGroups`, `FriendsBluesky` | 5, 6, 7, 04 `Dates.weekWindow`, `Leveling`, `LevelWords`, `CheckinModel.streak`; 07 `Figures`; 09 `Workout` | profile, Discover, groups strip |
| 10 | `SpacesCreate`, `SpacesView` | 7 (`fmtFor`, `rankOrder`, `togetherWords`, `boardNote`, `ordinal`), 04 `JSFormat.namesWords`, 08 `privateFieldKeys`, `hasPrivateRoutes`, 1 (`JSText.clampText`) | `SpaceStore.createGroupSteps` (02), Settings spaces, group board |
| 11 | `ShareText`, `ShareCompose`, `ShareTriggers`, `ShareLog`, `ShareBoard` | 2, 6 (`rankDescriptor`), 01 `AppInfo`, 04 `GoalEngine` (`countFromDay`), `GoalPace.dayText` (04 §4 step 8, built in K2.2; P9.3), `Metrics`, `Analytics`, `DatasetSchema.namingField`; 07 `Figures`; 08 `FieldPrivacy` (`broadcastValue`, `broadcastRows`, `routeVisibility`, `rollupInputs`, `goalInputs`); 09 `Workout` and `WorkoutRoute.coarseRoute` (for `AppLinks.ogRouteParam`); 05 `Dashboard` | composer, auto-share (02 `maybeAutoShare`), invites, board share |
| 12 | `Referrals` | 04 `Leveling.badges`, 03 `ReferralService.tiers`, 13 `YouSettings.badgeLook` | Invites page, referral prompt |

Within a step the files are independent. Port each with its tests from section
5 before the next step: steps 3, 5, 6 and 11 hold the privacy gates (fact 14).

**Since `ddecb23`** every step from 5 on also needs 07 (units and figures)
and 08 (field privacy) ported first, and the workout and route paths need
09's `WorkoutRoute` (`route.js`, 09 §4's R1 and R2) and `Workout`
(`workout.js`, 09 §3.6; its W1 and W2). A builder who reaches these steps before those are
ported does the plain paths first and leaves the workout branches (`workoutItemFigure`, `workoutTile`,
`workoutShareLine`, a sport's words in `Groups`, `cardRoute`,
`summaryRoute`, `ogRouteParam`) failing their 5.x cases, never stubbed to
pass.

The store (02) calls: `Challenge.progress`, `Challenge.compatibleTrackers`,
`Challenge.buildTemplate`, `ShareLog.logShareFigure`, `ShareText.accountabilityPost`,
`ShareTriggers.triggerFor`, `SpacesCreate.runGroupSteps`,
`FriendsFeed.decorateOwnItem`. The services (03) build `FeedItem` and call
`RichText.buildRichText` / `clampPostText`. 11's link handler calls
`AppLinks.shareDestination` for a `/s` link (C-96's order, 2.21). The App Intents (21) reuse
`Groups.standingFor`, `Groups.rowLine(…).words` (was `rowSubtitle`) and `FeedWords.entryText` for spoken
answers; Foundation Models (22) must route any generated share text through
`ShareCompose.composeBlocker` and the `ShareText` gates, never around them
(C-61, which adds `Engagement.canEngage`, `FeedItem.mine`'s filter,
`LeakRule` and `HealthGate.mayLeaveDevice`).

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
- **London is pinned in Swift, not by every bench.** `check-groups`,
  `check-sharing` and `check-spaces` re-run themselves under
  `TZ=Europe/London`, and `check-social-models` sets it before its first
  date. `check-friends` does not: it builds its fixture at
  `new Date('2026-10-18T20:20:00')` in the machine's zone. Its vectors here
  (5.8 to 5.12, 5.18's friends rows) were taken under `TZ=Europe/London`,
  as the header says, and assume the London artboard. Run that bench the
  same way: under `Pacific/Chatham` it fails one case (`challengeEntries`'
  `when` reads `12 days left` where 5.11 says `13 days left`). It passes 77
  under London, UTC and New York (Node 22, `2ac5180`). The Swift suites
  pin `cal` to London whatever the machine's zone, so they are not
  affected.
- **Platform data on Linux.** Linux's Foundation ICU and Node's differ in
  data the vectors here mostly avoid. Date words have U+202F or a space
  before PM, and en-GB's comma after the weekday comes and goes: compare
  them loosely, as 04's `JSFormatTests` do (00 §6.4 pitfall 12). en-GB's
  short September is `Sept` in Node and `Sep` on Linux; 06's only short
  September vector, `Sep 30`, is en-US, the same on both. Grouping differs
  past en-US and en-GB: no lakh for en-IN and hi-IN, and de-CH's U+2019.
  `JSLocaleNumber.fixed` prints `NaN` for NaN, not a localized word.
  Darwin's ICU decides on a device; only en-US and en-GB in London are
  vectors here.
- **Artboard fixture**: export `buildFixture(PREVIEW_DID, new Date(ARTBOARD_NOW)).snapshot`
  (and the `{ variant: 'dashboards' }` and `buildSpaceFixture` outputs) from
  `scripts/preview/fixture.mjs` as JSON test resources once (02-store §5.21
  does the same), decoded into `StoreSnapshot`. `PREVIEW_DID = 'did:plc:preview7harness7fixturez'`.
  The values the vectors below lean on, restated so most tests need no fixture:

```
autumn  = at://did:plc:preview7harness7fixturez/app.ethogram.challenge/3mwkx7bkl22k2
          { name: 'Autumn kilometres', description: 'Most km in October.', substrate: 'number',
            goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' },
            template: { inputMethod: 'value', unit: 'km', scale: 1 },
            startDate: '2026-10-01T11:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z', visibility: 'public' }
reading = …/app.ethogram.challenge/3mwigqe3t22k2
          { name: 'Read every day', description: '20 minutes a day in October.', substrate: 'time',
            goal: { type: 'streak', cadence: { frequency: 'daily' } },
            template: { inputMethod: 'clock', categories: ['Fiction', 'Non-fiction'] },
            startDate: '2026-10-01T11:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z', visibility: 'public' }
november = at://did:plc:someone/app.ethogram.challenge/3nov
          { ...autumn.value, name: '100 km in November', goal: { ...autumn.goal, targetValue: 1000 },
            startDate: '2026-11-01T12:00:00.000Z', endDate: '2026-11-30T12:00:00.000Z' }
Run     = at://did:plc:preview7harness7fixturez/app.ethogram.number/3mr2t7k2s22k2
          { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', icon: '🏃',
            goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200,
                    period: 'week', scope: 'current', cadence: { frequency: 'weekly' } }, visibility: 'public' }
Water   = { inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate',
            goal: { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } } }
check-ins: morning 'Morning' [Meditate, Weight]; evening 'Evening' [Water, Stretch, Mood, Run, Strength, Garden log]; mood-sample 'Mood' [Mood]
colours/visibility: Meditate moss, Stretch moss, Strength kraft (dataset), Reading mustard (time), Weight none,
                    Garden log mustard (list), Run brick, Mood plum UNLISTED, Water slate, Kitchen reno kraft (project, 9 steps, 5 manual done)
```

- **Social fixture** (`check-social-models.mjs`, inline, `NS = app.ethogram`,
  `DID = did:plc:alex`, `MIRA = did:plc:mira`, `SPACE = at:space/did:plc:alex/app.ethogram.personal/self`,
  `GROUP = at:space/did:plc:alex/app.ethogram.group/3kgroup`):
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


- **Since `ddecb23`: the viewer and the measured fixtures.** A vector that
  reads a measured figure names its viewer: `metric` / `imperial` =
  `UnitsViewer(system: .metric / .imperial, did: PREVIEW_DID)` (check-groups'
  `inUnits`, check-sharing's `asOwner`, check-friends' `asViewer(system, ME)`
  with `ME = PREVIEW_DID`); "as Mira" is the same with the friends fixture's
  `mira.did`, the owner of `miraRunItem`. Unless a vector says otherwise the
  viewer is `metric`. The fixtures these vectors add:

```
BASE_KM        = { inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance' }
measuredAutumn = autumn with template BASE_KM                     (check-groups)
measuredNov    = november with template BASE_KM, goal.targetValue 100000000
mRun           = Run with uri …/mrun, { unit: 'm', scale: 3, dimension: 'distance', unitOverride: 'mi' }
temp           = { substrate: 'number', goal: { type: 'reach', aggregation: 'mean' },
                   template: { inputMethod: 'value', unit: '°C', scale: 2, dimension: 'temperature' } }
workoutOf      = a public dataset { inputMethod: 'form', entryMode: 'workout', sport, fields: workout.js#workoutColumns(sport) }
                 (check-groups adds defaultMetrics(sport); check-friends adds color 'brick' and a per-column visibility)
mineRunning    = check-groups' workoutOf('wrun', 'run') with hr private and distance pinned 'mi'
RUN_FIELDS     = TEN = [{distance 10200000}, {moving 3130}, {hr 148}]   (check-friends, check-sharing)
FIVE           = [{distance 5000000}, {moving 1500}, {hr 151}]          (check-sharing)
miraRunItem    = Mira's Run feed item: value 5230000, unit 'm', scale 3, dimension 'distance', at 2026-10-18T19:10 (check-friends)
ride (stopped) = check-groups: a public form, columns distance (km, 1) and hr (Heart rate) private;
                 the challenge v = { dataset, goal reach field hr sum, template { form, the same columns, no visibility } },
                 window 2026-10-01 to 2026-10-31; rows a {distance 300, hr 150} on 10-05, b {200, 140} on 10-06
```

### 5.1 Core primitives (`JSTextTests`, `JSLocaleNumberTests`, `FormURLEncodingTests`)

- `JSText.collapseWS("  a \u{00A0}\u{3000} b\n")` → `" a b "`; `trim` of it → `"a b"`.
- `JSText.trim("\u{FEFF}x\u{0085}")` → `"x\u{0085}"` (U+0085 is not JS whitespace; U+FEFF is).
- `utf16Count("🏃🏽‍♀️")` → 7; `scalars("🏃🏽‍♀️").count` → 5; `"🏃🏽‍♀️".count` (Characters) → 1; `JSText.utf8Count("🏃🏽‍♀️")` → 17;
  `utf8Count("é")` → 2; `utf8Count("’")` → 3; `utf8Count("")` → 0 (it takes a `String`; `RichText.utf8Len(nil)` is 5.2's).
- `utf16Prefix("a😀b", 2)` → `"a"` (the cut splits the pair; the high surrogate is dropped).
- `JSLocaleNumber.fixed(1.005, digits: 2, en_US)` → `"1.01"`; `2.345` → `"2.35"`; `0.125` → `"0.13"`;
  `-0.004` → `"-0.00"`; `1234567 / 100` (12345.67) → `"12,345.67"`.
- `JSFormat.formatNum(2000.5, en_US)` (04's; `JSLocaleNumber.plain` is gone, 00 §5) → `"2,000.5"`; `1234.56789` → `"1,234.568"`.
- `FormURLEncoding.encode("a b+c/d?e=f&g~h*i-j_k.l!m'n(o)p")` → `"a+b%2Bc%2Fd%3Fe%3Df%26g%7Eh*i-j_k.l%21m%27n%28o%29p"`.
- `FormURLEncoding.encode("🏃 é ’")` → `"%F0%9F%8F%83+%C3%A9+%E2%80%99"`.
- `FormURLEncoding.queryDroppingEmpty([("kind","log"),("title","Run · km & “x”"),("value","0"),("subtitle",""),("handle",nil),("unit",nil)])`
  → `"kind=log&title=Run+%C2%B7+km+%26+%E2%80%9Cx%E2%80%9D&value=0"` (og.js#qs; `query(items:)`, 03's, would keep `subtitle=`).
- `FormURLEncoding.decodeForm("?to=%2Fprofile%2Falex&ref=%40alex&a+b=c+d&e")` → `[("to", "/profile/alex"), ("ref", "@alex"), ("a b", "c d"), ("e", "")]`;
  `decodeForm("%7eé%G1")` → `[("~é%G1", "")]` (WHATWG, as `new URL(…).searchParams`; Node 22's `new URLSearchParams(string)` gives `~�%G1`).
- `URIComponent.encode("did:plc:preview7harness7fixturez")` → `"did%3Aplc%3Apreview7harness7fixturez"`;
  `URIComponent.decode("a%3Ab")` → `"a:b"`; `decode("%E0%A4%A")` → nil.

- Since `ddecb23` (C-152; scratch Node 22 `toLocaleString`): `JSLocaleNumber.fixed(1e21, digits: 0, en_US)` →
  `"1,000,000,000,000,000,000,000"` and `fixed(1.5e21, digits: 2)` → `"1,500,000,000,000,000,000,000.00"` (never `"1e+21"`,
  which is what `toFixed` gives); the same one implementation 07 uses.

### 5.2 Rich text (`RichTextTests`; check-social-models "richtext", check-sharing "postService")

- `RichText.utf8Len("🏃🏽‍♀️")` → 17; `utf8Len("’")` → 3; `utf8Len(nil)` → 0 (`String(str || '')`; the
  count itself is `JSText.utf8Count`, 5.1).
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

- `links.shareURL([("kind","challenge"),("title","Autumn kilometres"),("to","/profile/did:plc:mira/app.ethogram.challenge/c1")], ref: "@alex.test")`
  → `"/s?kind=challenge&title=Autumn+kilometres&to=%2Fprofile%2Fdid%3Aplc%3Amira%2Fapp.ethogram.challenge%2Fc1&ref=alex.test"`.
- `links.ogImageURL([("kind","log"),("title","B"),("subtitle","1 chart"),("handle",nil)])` → `"/api/og?kind=log&title=B&subtitle=1+chart"`.
- `AppLinks(origin: "https://app.test/").shareURL([("title","x")], ref: nil)` → `"https://app.test/s?title=x"`.
- `buildAppLink(ref: "@alex", path: "invite", params: [("c","at://x"),("e","")])` → `"/invite?ref=alex&c=at%3A%2F%2Fx"`.
- `shareDestination(query:)` on `AppLinks(origin: "https://app.test")` (each row is the
  `location.replace` target `api/share.js` writes for `https://app.test/s?<query>`; `to` and `ref` shown decoded):

| `to` | `ref` | Destination |
|---|---|---|
| `/profile/did:plc:mira/app.ethogram.challenge/c1` | `alex.test` | `/profile/did:plc:mira/app.ethogram.challenge/c1?ref=alex.test` |
| (none) | (none) | `/` |
| `/profile/did:plc:me?session=abc&did=did:plc:evil&signin=n&error=e&tab=1` | `@alex.test` | `/profile/did:plc:me?tab=1&ref=alex.test` |
| `/profile/x?session=1&did=2` | (none) | `/profile/x` |
| `/profile/x?ref=old` | `new` | `/profile/x?ref=new` |
| `/\evil.test/x` | (none) | `/` |
| `//evil.test/x` | (none) | `/` |
| `///profile/x` | `@alex.test` | `/?ref=alex.test` |
| `/x/..//evil.test` | (none) | `/evil.test` |
| `https://evil.test/` | (none) | `/` |
| `profile/x` | (none) | `/` |
| `/friends#frag` | (none) | `/friends` |
| `/a\b` | `@alex.test` | `/a/b?ref=alex.test` |
| `/profile/x?tab=a\b` | (none) | `/profile/x?tab=a%5Cb` |
| `/profile/a b` | (none) | `/profile/a%20b` |
| `/profile/x/../y` | (none) | `/profile/y` |
| `/profile/did:plc:mira/app.ethogram.number/run/history` | `@alex.test` | `/profile/did:plc:mira/app.ethogram.number/run/history?ref=alex.test` |

- What `/s` itself writes for those (web only, recorded so the port's links
  are checked against it): `?kind=challenge&title=Autumn+kilometres&…` →
  page title `Autumn kilometres · Ethogram`, `og:title` `Autumn kilometres`,
  description `Track anything in your life, alone or with friends.`; `?title=x` →
  `x · Ethogram`; no title → `Ethogram` for both; `?kind=log&title=Run&hue=200&subtitle=s` →
  description `s`, `og:image` `https://app.test/api/og?kind=log&title=Run&subtitle=s`
  (`hue` dropped); the one link reads `Continue to Ethogram`.

- Since `ddecb23` (`OGTests`; check-sharing "routes", and scratch Node over `og.js`):
  `ogRouteParam(nil)`, `("")`, `("not a polyline!")` → nil (no `route` key); a two-point line → nil; the stored public route of a
  3 km straight line `{"polyline":"oakyH~lVo{A?","trimmed":500}` → nil, and of an L-shape (2.4 km north then 2.4 km east,
  a fix every 11 m, from 51.5, -0.12) `{"polyline":"ktjyH~lVcfB??_dD","trimmed":500}` → nil (each is
  `coarseRoute(...)` coming back null: under two points once the extra 25 m is cut). check-sharing's 600-point loop, stored
  public (508 characters, 139 points, beginning `atjyHnvVaCjA_CrAyBzA` and ending `wBsB`, `trimmed 500`) → 174 characters, 71 points:
  `i~l^dkAYPURSTQTKVGTCLAT?N@LLj@BP@P@PAn@O`DE`B?p@?l@Bh@Bj@Dd@Fb@J^HVLTJLNJPBNAFAHELGXYVa@Vi@Rm@Pm@b@{AJ]LWLQDEHAPAPBn@RRDTBRAPENMFIBGHYB[@[A]C_@Ea@Ig@Kg@Oe@Ww@Qc@We@Ua@Yc@W]W[`
  (that exact string; it decodes at precision 4 to 2 to 80 points, re-encodes to itself, and every point is at least 500 m from the
  original ends along the path and as the crow flies). The Swift test builds the loop's stored route with 09's
  `WorkoutRoute.storedRoute(_:visibility: .public)` (or reads the 508-character polyline from a resource).
- The `/s` page for `?kind=log&…&route=<p>&color=brick` keeps both in its `og:image`, which lists eight keys in the order
  `kind, title, subtitle, value, unit, handle, route, color` (check-sharing "routes: /s forwards route and color").

### 5.4 Engagement (`EngagementTests`; check-social-models, check-moderation, computed)

- The truth table of 2.10, all 49 cells, owner `did:o`, viewer `did:v`.
- `canEngage` with `rel: nil` for `[everyone, followers, following, mutuals, nobody, "bogus", nil]` →
  `[true, false, false, false, false, true, true]`; the same list signed out (viewer nil) → **all `false`**,
  also with `rel` `{true, true}`, also with viewer `""`, and with owner nil and viewer nil;
  viewer == owner → all `true`; owner nil, viewer `did:v` → `[true, false, false, false, false, true, true]`.
- `needsViewerEdge` for that list → `[false, true, false, true, false, false, false]`; `needsOwnerEdge` →
  `[false, false, true, true, false, false, false]`.
- `followsUnknown[.failed]` → `Likes and replies wait for who you follow, which couldn’t be loaded.`;
  `[.offline]` → `Likes and replies wait for who you follow, which loads when you’re back online.`;
  `[.wait]`, `[.known]` → nil. `followWaits[.failed]` → `Who you follow couldn’t be loaded.`;
  `[.offline]` → `Who you follow loads when you’re back online.`; `[.wait]` → nil.
- `blockedReason` for that list → `["", "Only followers can respond here.", "Only people the owner follows can respond here.", "Only mutuals can respond here.", "Responses are turned off here.", "", ""]`.
- `label` for that list → `["Everyone", "Followers", "People you follow", "Mutuals", "No one", "Everyone", "Everyone"]`.
- `effective(raw: nil)` → everyone; `effective(raw: "mutuals")` → mutuals; `effective(raw: "nope")` → everyone.
- `toSave("followers")` → followers; `toSave("")`, `toSave(nil)`, `toSave("whatever")` → everyone.
- `pickerOptions(default: "followers")` labels → `["Everyone", "Followers · your default", "People you follow", "Mutuals", "No one"]`;
  `default: nil` → first is `"Everyone · your default"`; `"bogus"` → exactly one label carries `your default`.
- No option label or help contains "comment"; the everyone help contains "reply"; the nobody help contains "new" and not "entirely".
- `likeCountWithLocal` (`ENTRY = at://did:plc:alex/app.ethogram.entry/r2`, local likes `[subject ENTRY]`):
  `{likeCount 2, likedByMe false}` → `{true, 3}`; `{3, true}` → `{true, 3}`; `{3, true}` with no local likes → `{false, 2}`;
  `{0, true}` no likes → `{false, 0}`; `{likeCount 1}`, uri ENTRY passed separately → `{true, 2}`; all nil → `{false, 0}`.
- Not known yet (`known: false`), item `{uri ENTRY, likeCount 3, likedByMe true}`: no local likes → `{true, 3}`;
  `unliked [ENTRY]` → `{false, 2}`; `unliked [ENTRY]` with local likes `[subject ENTRY]` → `{true, 3}`;
  `{likeCount 3, likedByMe false}` → `{false, 3}`; `{likeCount 3, likedByMe true}` with no uri at all → `{false, 2}`;
  the same item with `uri: ENTRY` passed separately → `{true, 3}`.

### 5.5 Moderation (`ModerationTests`; check-moderation)

Fixtures: `MIRA = did:plc:miraokafor`, `ME = did:plc:alexrivera`; account
`{ account, MIRA, handle 'miraokafor.bsky.social', name 'Mira Okafor' }`; tracker
`{ tracker, MIRA, uri at://MIRA/app.ethogram.number/3ktrk, collection, handle, name, label 'Morning run' }`;
entry `{ entry, MIRA, uri …/app.ethogram.entry/3kabc, collection, name 'Mira Okafor', label 'Run 8.4 km' }`;
reply `{ comment, MIRA, uri …/app.ethogram.comment/3kcom, collection, name 'Sam Lee', label 'Dry at last. Same loop tomorrow?' }`;
note = reply + `noun: 'note'`; challenge `{ challenge, MIRA, uri …/app.ethogram.challenge/3kchl, collection, label 'Autumn kilometres' }`.

- `whoWords({handle '@miraokafor.bsky.social'})` → `@miraokafor.bsky.social`; `{name 'Mira Okafor'}` → `Mira Okafor`; `{}`/nil → `this account`.
- `personWords({name 'Mira Okafor', handle})` → `Mira Okafor`; `{handle '@miraokafor.bsky.social'}` → `@miraokafor.bsky.social`;
  `{name 'Someone', handle 'sam.bsky.social'}` → `@sam.bsky.social`; `{name '@sam.bsky.social'}` → `this account`; `{}` → `this account`.
- `blockWords(following: true)` →
  `You won’t see each other’s check-ins, likes or replies here, and you’ll stop following them. They aren’t told, but blocks are public records, as on Bluesky.`;
  `following: false` (and the default) → without `, and you’ll stop following them`.
- `canReportTarget` true for each of the five by MIRA with viewer ME; false with `did: ME`; false for entry without uri,
  with `https://example.com`, type `post`, account without did; account with viewer nil → true; an entry at
  `at:space/did:plc:me/app.ethogram.group/3kgrp/<MIRA>/app.ethogram.entry/3kabc` → true.
- `reportSubject(account)` → `{account, MIRA}`; `(reply)` → `{comment, uri, MIRA, 'app.ethogram.comment'}`;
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
  `report-draft:entry:at://did:plc:miraokafor/app.ethogram.entry/3kabc`; `{tracker, did 'd'}` → `report-draft:tracker:d`; nil → `""`.
- Every title, detail, failure word and block line: no U+2014, no `!`, first character in `[A-Z“@]`.

### 5.6 Notifications (`NotificationsTests`; check-social-models, NOW_SOCIAL)

Rows (CH = at://did:plc:mira/app.ethogram.challenge/c1, ENTRY as 5.4):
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
- `{group_invite, group_name 'Thursday crew'}` → `Thursday crew invited you to join`, target its handle, else its DID;
  `{group_requests, record {count 3}, group_name}` → `3 people are waiting to join Thursday crew`; no handle and no DID → nil.
- `target(3)` → `.profile(did: MIRA, handle: "mira.test")`; `target(10)` → nil; `target(1)` → `.challenge(CH)`;
  `target(4)` → `.activity(ENTRY)`; `target(7)` → `.record(run.uri)`; `target(8)` → nil; `target(nil)` → nil;
  `{comment, subject at://x/app.ethogram.entry/1}` (no collection) → `.record`; `{comment, at://x/y/1, coll entry}` →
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
- `who({actorDid DID}, DID)` → `you`; `{actorHandle 'mira.test'}` → `@mira.test`; `{actorName 'Mira'}` → `Mira`; `{}` → `someone`.
- `track(t1)` → `Reading · Papers`; `track(g1)` → `Garden log`; `track({})` → `a tracker`.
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
- `fromRecords(entryURI: at://did:plc:mira/app.ethogram.entry/3kabc, entry {tracker at://did:plc:mira/app.ethogram.number/run, trackerKind number, date 2026-10-18, value 84, note 'Canal loop', createdAt at(18,20,12)}, tracker {name Run, inputMethod value, unit km, scale 1, color moss, engagement followers}, profile {handle mira.test, displayName 'Mira Okafor', avatar https://x/a.jpg})` →
  `actorDid MIRA, rkey "3kabc", id == uri == entryURI, actorName "Mira Okafor", actorHandle "mira.test", actorAvatar "https://x/a.jpg",
  name Run, unit km, scale 1, color moss, engagement followers, inputMethod value`, `entryText` → `8.4 km`, `type entry`, `substrate number`.
  With no tracker and no profile, `did: "did:plc:other", rkey: "r"` → `name "a tracker"`, handle/name nil, inputMethod nil,
  actorDid `did:plc:other`, rkey `r`. No entry → nil.
- `entries(from: [it (fields nil), {uri …/3kdef, trackerUri: track.uri (nil), date 2026-10-17, value 50}, {uri at://x/y/z}])` →
  one key `at://did:plc:mira/app.ethogram.number/run` with one entry
  `{ rkey "3kabc", value { date "2026-10-18", value 84, createdAt at(18,20,12), note "Canal loop", title "", choice "" } }` (no `fields` key).
- `tracker(fromRow: {uri at://a/b/c, kind time, record {name R}})` → `{uri, substrate time, value {name R}}`; `{}` → nil.
- `buildFeed` (one tracker, entries with createdAt `…T07:40:00.000Z` and one without): the one without sorts by its
  `"<date>T12:00:00"` string, days newest first.

- Since `ddecb23` (check-friends "units" and "workouts", check-social-models "feedItem"):
  - `feedItemFor`, `feedItemFromRecords`, `buildFeed` and `myFeedItems` over `mRun`'s record (`3kaaa`, 5230000 on 10-18) each
    carry `dimension: distance, unitOverride: mi`; over a free-text Run (km, 1), a connected `mRun` or `decorateOwnItem({ id })`
    with a free-text tracker → neither key; `decorateOwnItem({ id x, uri, trackerUri, number, value, m, 3, 5230000 }, mRun)` →
    `[distance, mi]`.
  - `feedEntryText(miraRunItem)` imperial → `3.25 mi`, metric → `5.23 km`.
  - A workout (`workoutOf(mira, 'run', 'Running')`, rows `RUN_FIELDS`): `feedItemFromRecords` → `[entryMode workout, sport run]`;
    no sport → `entryMode` only; Strength, a generic form and the private-fields Ride → neither key.
    `feedEntryText` → `10.2 km · 52:10 · 5:07 /km`; distance private, moving unlisted, hr unlisted → `A run`.
    Computed (scratch Node, `feedItemFromRecords` of Mira's row): a swim with every column private and one row
    `{distance 1500000}` → `A swim`, `fields` `[]`; sport `kayak` with no columns → `A workout`.
  - `broadcastItemFields(schema, "x")` → `"x"` (not an array: as given); the Ride's fields `[route, distance, hr 15x, kcal 6xx]` →
    `[route, distance]`; a schema with no visibility → the same array (identity).
  - Routes: `feedItemFromRecords` of a public-routes workout whose entry carries the stored public route → `route` = its polyline;
    routes private or off, an untrimmed route in the entry, no tracker record, an entry in a space, a plain form → no `route` key;
    `myFeedItems` likewise for both `includeUnlisted` values, never a part's route.

### 5.8 Friends feed (`FriendsFeedTests`; check-friends, NOW_FRIENDS)

Row builder (AppView row as `enrichEntries` shapes it): `row(person, name, color, substrate = number, inputMethod = value, value, unit = "", scale = 0, note = "", at, engagement = nil, choice, title, fields, fieldSchema, trackerUri)`
with `uri = at://<did>/app.ethogram.entry/3k<seq padded to 11>`, `trackerUri` default
`at://<did>/<collection>/<name lowercased, non-word removed>`, `date = at.prefix(10)`, `createdAt = indexedAt = at`
(local strings like `2026-10-18T20:05:00`), counts 0/false/0. People: `mira` (`did:plc:preview7friend7mira`), `jonas`.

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
  Two `Guitar` sessions (same trackerUri `at://j/time/g`, 1200 at 18:00 and 1500 at 18:12) → 1 card, chips `["Guitar 45m"]`,
  lines `18:00 · 20m`, `18:12 · 25m`; at 18:40 they are 2 cards (web D-59).
- Sittings (web D-59): 10:00 and 10:15 → 1 card, 10:00 and 10:16 → 2; 10:00, 10:12, 10:24, 10:36 → 1. A yes at 13:43 and
  again at 14:01, same day and note `Light Bringer` → 1 card of 1 item, `Reading · 13:43`, one line.
- Automatic figures (C-246; stamped `2026-10-18T12:00:00.000Z`): Mira's Songs heard at 16:57 over her Coffee logged at 16:39,
  Jonas's Posts heard at 13:29 over his Water logged at 07:23 → `Songs · 16:57`, `Coffee · 16:39`, `Posts · 13:29`,
  `Water · 07:23`; the 17th's heard at 21:10 → `Songs · Yesterday 21:10`, heard on the 18th at 08:02 → `Songs · Yesterday`, over
  what was logged at 22:00 on the 17th; with no `indexedAt`, `Songs · Today`. One of an amount in `posts` connected to
  `app.bsky.feed.post` → `Bluesky posts 1 post`, 2 → `2 posts`; with no `connection`, `1 posts`. Songs (15:47 or 16:20) and Posts (11:02) beside
  Reading (15:36) and Journal (15:48) → 2 cards; the counts' lead and id don't change with the count.
- Leads: `page1 = clusterItems(miraEvening[2...])`; `clusterItems(miraEvening, leads: Set(page1.map { $0.lead.uri }))` →
  same `id` and lead as `page1[0]`, 4 items; a fresh `clusterItems(miraEvening)` leads with `miraEvening[0]`.
- Likes over Mira's evening with counts `[3, 0, 0, 1]`, `likedByMe` on item 0, local likes `[item 0]`:
  `cardLikes` → `{true, 4, [item0]}`; no local likes → `{false, 3, []}`; local likes items 0 and 3 → `(true, 5, 2 uris)`.
- `cardFigures` (comments `[2, 0, 0, 0]`, local like item 0): `known: false` → likes/replies nil, liked true;
  default → `likes 4, replies 2`; `threadCount: 3` → replies 3; thread loaded `{likeCount 5, replies 4}` → `[6, 4]`;
  thread not loaded → likes 4. Not known yet: `cardFigures(m, [], likesKnown: false)` → `{liked true, [item0], 4, 2}`
  (the AppView's `likedByMe` on item 0 is yours).
- Before the store has read your likes (Mira's evening with counts `[3, 0, 0, 0]`, `likedByMe` on item 0, no local likes):
  `cardLikes(m, [], known: false)` → `{true, 3, [item0]}`; `known: true` → `{false, 2, []}`;
  `known: false, unliked: [item0]` → `{false, 2, []}`. The cold card (rows without `likeCount`/`likedByMe`) with
  `likesKnown: false` and thread `{loaded, liked true, likeCount 3, replies 1}` → `{liked true, likedUris [lead], likes 3, replies 1}`;
  the same with `liked false` → `{false, [], 3, 1}`; with `likesKnown: true` and `liked true` → `{true, [lead], 3, 1}`;
  `known: false` (any thread) → `{false, [], nil, nil}`.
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
  your own card (actor PREVIEW_DID) with `nobody` → allowed; a lead with a space URI → not allowed, reason
  `Likes and replies aren’t available in a private space yet.`
- Gate before the store has read your follows (same row, viewer PREVIEW_DID): `followers`, `own .failed` →
  `{false, "Likes and replies wait for who you follow, which couldn’t be loaded.", false}`; `own .offline` →
  `{false, "Likes and replies wait for who you follow, which loads when you’re back online.", false}`; `own .wait` →
  `{false, "", false}`; `own .failed` with `follows → true` → allowed; `own .known` → `Only followers can respond here.`;
  `mutuals`, `own .failed`, `edge false` → `{false, "Only mutuals can respond here.", true}`; `edge nil` or `edge true` →
  the `failed` sentence, `needsEdge true`; `following`, `own .failed`, `edge false` →
  `{false, "Only people the owner follows can respond here.", true}`; `nobody`, `own .failed` → `Responses are turned off here.`
- Gate signed out (`viewerDid: nil`): for engagement `nil`, `everyone`, `followers`, `following`, `mutuals`, `nobody`,
  with no options and with `follows → true, edge true` → every time `{false, "", false}`; a lead with a space URI → `{false, "", false}`;
  `cardGate(card)` with no options at all → the same.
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

- Since `ddecb23` (check-friends "units", "workouts", "routes"; NOW_FRIENDS):
  - `amountText(84, 1, km)` → `8.4 km` and `itemReading` of free-text km and kg items read the same in both systems
    (`8.4 km`, `71.4 kg`); `rowWords(LIFT-free, Bench 5 5 525)` → `Bench · 5 × 5 · 52.5 kg` in both.
  - `itemReading(miraRunItem)` imperial → `3.25 mi`, metric → `5.23 km`; its card's chips `["Run 3.25 mi"]` (imperial);
    `entryNames` → `[{short Run, long "Run 3.25 mi"}]`; a counter carrying the same keys (6 laps) → `6 laps`.
  - Pins (`unitOverride mi` on miraRunItem): as Mira, metric → `3.25 mi`; ME metric → `5.23 km`; ME imperial → `3.25 mi`;
    `unitOverride yd, value 1500000`: as Mira metric → `1,640 yd`, ME metric → `1,500 m`; `trackerUri nil`, as Mira → `3.25 mi`
    (the holder falls back to the entry's uri, the same owner).
  - `itemNote` of the lift card: metric → `Squat · 5 × 5 · 80.0 kg`, imperial → `Squat · 5 × 5 · 176.4 lb`; weight pinned lb:
    as Mira → `… 176.4 lb`, ME → `… 80.0 kg`.
  - Workouts: `itemNote` → `10.2 km · 52:10 · 5:07 /km`; with note Canal loop → `… · Canal loop`; moving unlisted → `10.2 km`;
    distance private → `52:10`; both → `Average heart rate 148 bpm`; hr private too → `""`. A swim (1500000, 1680): metric
    `1,500 m · 28:00 · 1:52 /100 m`, imperial `1,640 yd · 28:00 · 1:42 /100 yd` (also for an AppView row carrying
    `entryMode`/`sport`); a ride (24300000, 3600) → `24.3 km · 1:00:00 · 24.3 km/h`. The card's chips stay `["Running"]`, its
    notes `["10.2 km · 52:10 · 5:07 /km"]`. Your own joined row with distance private → `52:10`. `decorateOwnItem` of a bare
    swim row → `[workout, swim]`; a carried sport stays; any other form → neither key.
  - `cardWords(card).route` of your own public routed run on 10-18 → `{polyline: <stored>, color: brick, label: "Route of the run
    today, 10.2 km"}`; 10-17 → `… yesterday, 10.2 km`; 10-15 → `… on Thursday, 10.2 km`; 10-02 → `… on 2 Oct, 10.2 km`. Two
    routed items: the lead's (`brick`); a lead with no route: the newest routed (`plum`). Mira's AppView row with a public
    distance → `{…, color: slate, label: "Route of the run today, 10.2 km"}`; distance unlisted or private → label
    `Route of the run today`; an item in a space → no `route` key. Every card with no routed item has exactly the keys
    `[meta, chips, notes, shown]`. `routeDayWords("", NOW)` → `""`.
  - Computed (scratch, NOW_FRIENDS): `routeDayWords` of `2026-10-18` `today`, `10-17` `yesterday`, `10-15` `Thursday`,
    `10-12` `Monday`, `10-11` `11 Oct`, `10-02` `2 Oct`, `2025-12-30` `30 Dec 2025`, `2026-10-19` `19 Oct`, `"x"` → `""`;
    `cardRoute(nil)` and a card with no routed item → nil.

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
- `levelChip(xp: 9000)` matches `^Level \d+ · \w+` (`Level 17 · Relentless`; web D-46); `6399`, `6400` → `Level 13`, `Level 14 · Dedicated`; `xp 50` → `Level 1 · Sprout`; `100` → `Level 2 · Sprout`;
  `0`, nil, `"x"` → `""`. Mira's AppView XP reads `Level 14 · Dedicated` (check-preview-social).
- `streakWords({23, day})` → `23-day streak`; `{6, week}` → `6-week streak`; `{1, day}` → `1-day streak`; (`{2, month}` → `2-day streak` in the JS: a schedule has no month, so no Swift form); nil → `""`.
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
- `discoverTile(row).note`: Run → `An amount`; Water → `A count`; Meditate → `Yes or no`; Mood → `A rating`;
  Reading → `Time spent`; Garden log → `Notes`; Kitchen reno → `A project`; Strength → `A form`. For every fixture tracker
  its `note` is `kindWords(row)`, its `value` nil, its `unit` `""`, its `quote` nil, and its `uri`, `color`, `emoji` and
  `title` are `trackerTile(row, [])`'s. Run with a description `Easy miles, most days` (on the row and in the record):
  `trackerTile(row, []).note` → `Easy miles, most days`, `discoverTile(row).note` → `An amount`
  (check-friends "Discover: what kind of tracker it is").
- `discoverDetails(row).rows` as `[key, label, value, wide]`, each row `{ uri at://did:plc:mira/app.ethogram.<kind>/3k,
  did, handle mira.test, kind, name, record }` (check-friends "Discover: a tile’s sheet"; Node 22):
  - number `{Run, description "  Easy miles, most days ", value, km, scale 1, goal reach 200 sum weekly}` →
    `[[kind, Kind, An amount, false], [goal, Goal, 20 km a week, false]]`, `description` `Easy miles, most days`; its
    `title`, `emoji` and `color` are `discoverTile(row)`'s.
  - number `{Meditate, toggle, goal streak daily}` → row 1 `[goal, Goal, Every day, false]`; `{Mood, rating}` →
    `[[kind, Kind, A rating, false], [goal, Goal, No goal, false]]`.
  - dataset `{Climbing, fields [{route, Route}, {grade, " Grade "}, {attempts}, {sent, label ""}, {label "", key ""}, "x",
    {weight, Weight, visibility private}]}` → `[[kind, Kind, A form, false], [goal, Goal, No goal, false],
    [columns, Columns, "Route, Grade, attempts, sent, Weight", true]]`.
  - dataset `{Running, entryMode workout, sport run, fields [{distance, Distance}, {moving, Moving time}]}` →
    `[…A workout…, …No goal…, [columns, Columns, "Distance, Moving time", true]]`.
  - time `{Reading, clock, categories [Fiction, " ", Non-fiction], goal reach 1800 sum daily}` →
    `[[kind, Kind, Time spent, false], [goal, Goal, 30m a day, false], [categories, Categories, "Fiction, Non-fiction", true]]`.
  - list `{Weather, choice, vocabulary [Sun, Rain]}` → row 2 `[choices, Choices, "Sun, Rain", true]`; list
    `{Garden log, note}` with the row's `description` `Two beds and a lot of hope.` → `[[kind, Kind, Notes, false],
    [goal, Goal, No goal, false]]` and that `description`.
  - project `{Kitchen reno, milestones ×3}` → `[[kind, Kind, A project, false], [steps, Steps, 3, false]]`; `{Shed}` →
    `[[kind, Kind, A project, false]]`; game `{Darts, roundFields [Points]}` → `[[kind, Kind, A game, false],
    [goal, Goal, No goal, false]]`.
  - For every fixture tracker `rows[0]` is `[kind, …, discoverTile(row).note]`, and `value`, `unit` and `quote` are
    nil, `""` and nil.
- `kindWords` for `[{}, toggle, counter, rating, timer, kind time, kind game, record.substrate list, {categories: []}]` →
  `[An amount, Yes or no, A count, A rating, An amount, Time spent, A game, Notes, An amount]`.
- `matchesKind(Water, counter)` true, `(Water, value)` false, `(Run, value)` true, `(Reading, time)` true, `(Reading, all)` true,
  `({inputMethod timer}, value)` true, `({}, value)` true, `({kind time}, counter)` false, `({}, nope)` true.
  No `DISCOVER_KINDS` label matches `/number|dataset|substrate|toggle|counter/i`.
  Since `ddecb23`: `DISCOVER_KINDS` has 11 entries, labels 7 and 8 (0-based) `[A form, A workout]`;
  `kindWords({kind dataset, record {fields []}})` and `({record {entryMode generic}})` → `A form`; a workout → `A workout`, and
  `discoverTile` of it says `A workout`. `matchesKind(workout, dataset)` false, `(workout, workout)` true,
  `({dataset, fields []}, workout)` false, `({entryMode generic}, dataset)` true (check-friends "workouts").
- `tileNames([Run @jonas, Run @ana, Reading @sam, Run @jonas], ownerOf: "@handle")` →
  `["Run by @jonas.bsky.social", "Run by @ana.bsky.social", "Reading by @sam.bsky.social", "Run by @jonas.bsky.social (2)"]`;
  `[Run, Run, {name Sleep}]` → `["Run", "Run (2)", "Sleep"]`; `[{name "  "}, A, A, A]` → `["A tracker", "A", "A (2)", "A (3)"]`.
- Every `PROFILE_TABS` value and `PEOPLE_TABS` entry is in `Permalinks.profileTabs`, and
  `parseRecordRoute("/profile/<mira>/<tab>")` → `.profile(actor: mira, tab: tab)`; `activity`, `people`, `checkins` parse as profile
  routes and `profileTab` maps each.

- Since `ddecb23` (check-friends "units: a measured public tile", "workouts: a profile tile"; NOW_FRIENDS). Mira's
  measured Run row (`unit m, scale 3, dimension distance`, goal reach sum week 20000000; entries 10-13 5230000 and 10-16
  8870000):
  - metric: `trackerTile` → `[14.10, km, this week]`; `tileLabel` → `Run, 14.10 km this week`.
  - imperial: `[8.76, mi, this week]`; no goal → `[5.51, mi, last logged]`; mean (target
    7000000) → `[4.38, mi, average this week]`.
  - Pinned mi: as Mira metric → unit `mi`; ME metric → `km`. The fixture's free-text Run, imperial → `[14.1, km]`.
  - A workout (`workoutOf(mira, 'run', 'Running')`; rows 10-13 `RUN_FIELDS`, 10-15 7100000/2220, a third): metric
    `[27.5, km, this week]`, `Running, 27.5 km this week`; `partial` → note `lately`; distance unlisted or private →
    `[3, runs, this week]`; one ride with distance off → unit `ride`; no row with a distance → unit `runs`; imperial → unit `mi`.

### 5.11 Friends groups (`FriendsGroupsTests`; check-friends, check-preview-social, computed)

- `ordinal` of `[1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101]` → `[1st, 2nd, 3rd, 4th, 11th, 12th, 13th, 21st, 22nd, 23rd, 101st]`;
  `0` → `""`; `111` → `111th`; `2.4` → `2nd`; `2.5` → `3rd`; `-1` → `""`; `"x"` → `""`.
- `challengeEntries(fixture.challenges, fixture.participations, NOW_FRIENDS)`: names `{Autumn kilometres, Read every day}`, all joined
  and active, `list[0].when == "13 days left"`, `kind "Challenge"`.
- `mk(name, start, end)` with `uri at://x/app.ethogram.challenge/<name>`, public: `[Old 08-01…08-31, Just ended 10-01…10-15,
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

- Since `ddecb23` (check-friends "units: a measured challenge", check-groups "stopped"): template `BASE_KM`, goal reach sum
  100000000, status `{reach, current 14100, target 100000, unit m}`: metric `challengeFigure` → `{big 14.10, small "of 100 km"}`;
  no target → `{14.10, km}`; the template pinned mi → still `{14.10, "of 100 km"}` (a template has no owner); imperial →
  `{8.76, "of 62.14 mi"}`, `figureText` → `8.76 of 62.14 mi`; a streak → `{2, "days in a row", compact "in a row"}`; free-text km
  (47.6 of 100) → `{47.6, "of 100 km"}`. The stopped `ride` status → `challengeFigure` nil, `figureText` `""`.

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
- `Challenge.progress({start dayIso(10-01), end dayIso(10-31), goal reach sum}, {uri at://x/app.ethogram.number/t, value {value, scale 0}, number},
  [{09-30, 5}, {10-01, 1}, {10-31, 2}])` → `current 3`.
- `wholeMonth(autumn)`, `(november)` true; `({start dayIso(10-03), end dayIso(10-31)})` false.
- Rules: `ruleLine(autumn)` → `Most km in October`; `rowLine(autumn)` →
  `{rule "Most km in October", when "13 days left", words "Most km in October · 13 days left"}`;
  computed `rowLine(nil)` and `rowLine({})` → `{"Track together", "", "Track together"}`;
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
- A window inside one month (Node, each in a process started in its locale; `reach` is `{number, template {km, 3},
  goal {reach sum 100000}}`):
  - en-GB: `dayRange(11-01, 11-30)` → `[1, 30 November]`; `(11-01, 11-20)` → `[1, 20 November]`; `(10-28, 11-20)` →
    `[28 October, 20 November]`; `(2026-11-01, 2027-11-20)` → `[1 November, 20 November]`; `(11-01, '')` →
    `[1 November, '']`; `('', 11-30)` → `['', 30 November]`; `('', '')` → `['', '']`; `ruleLine(reach 11-01 … 11-20)` →
    `Reach 100 km between 1 and 20 November`; `{streak, 10-03 … 10-17}` → `Every day between 3 and 17 October`.
  - en-US: `dayRange` → `[November 1, 30]`, `[November 1, 20]`, `[October 28, November 20]`, `[November 1, November 20]`;
    `ruleLine(reach 11-01 … 11-30)` → `Reach 100 km between November 1 and 30`; `… 11-20` →
    `Reach 100 km between November 1 and 20`; `10-28 … 11-20` → `Reach 100 km between October 28 and November 20`;
    `{streak, 10-03 … 10-17}` → `Every day between October 3 and 17`; `{streak, 10-03 … 11-17}` →
    `Every day between October 3 and November 17`; `reach` with only end 11-30 → `Reach 100 km until November 30`.
  - ja-JP: `dayRange(11-01, 11-20)` → `[11月1日, 20日]`; `(10-28, 11-20)` → `[10月28日, 11月20日]`; `ruleLine` →
    `Reach 100 km between 11月1日 and 20日`. es-ES: `[1, 20 de noviembre]`, `[28 de octubre, 20 de noviembre]`.
  - fa-IR (the Persian calendar; asserted by shape, not by its letters): `dayRange(11-01, 11-20)` → `to` is
    `dayMonth(11-20)`, and `from` is neither `1` nor `dayMonth(11-01)` but what `dayMonth(11-01)` begins with, before
    its first space; `monthOf(11-01) !== monthOf(11-30)`, so `dayRange(11-01, 11-30)` → `[dayMonth(11-01), dayMonth(11-30)]`.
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
  `at://a/b/c` → moss; `at://did:plc:mira/app.ethogram.challenge/c1` → moss; `x` → brick; no uri with name `Named` → kraft;
  `Autumn kilometres` (as a name) → moss; `🏃` → brick. `challengeEmoji(autumn, "🏃")` → 🏆; `(reading, "📚")` → 📚;
  `({streak}, nil)` → 🏆 (Node 2026-12-28; `challengeGlyph` answered `trophy`, `book`, `trophy` before D-37).
- D13 board `[jb 58.3, mo 52.0, you 47.6 (you), ar 31.0, sl 22.4, tk 9.8]` shuffled `[sl, you, jb, tk, mo, ar]` →
  `rankRows` ids `[jb, mo, you, ar, sl, tk]`, ranks `1…6`; `gapWords` → `4.4 km to 2nd`; `standingFor(board)` → `{3rd, of 6, rank}`.
- Ties `[a 10, b 8, c 8 (you), d nil]` → ranks `[1, 2, 2, 4]`, `d` last; gap → `2.0 km to 1st`. `[y 12 (you), z 5.7]` →
  `6.3 km ahead of 2nd`; `[y 5 (you), z 5]` → ranks `[1, 1]`, `Level with 1st` (a 1st everyone shares names 1st);
  `[x 5, y 5 (you), z 5]` → ranks `[1, 1, 1]`, `Level with 1st`; `[x 5, y 5 (you), z 2]` → `3.0 km ahead of 3rd`;
  a lone `[y 5 you rank 1]` → `""`. Computed: `[a 3 you, b 3, c 1]` →
  `2.0 km ahead of 3rd`; time `[a 3600 you, b 7200]` → `1h to 1st`; range `[a progress 0.5, b 0.9 (current 1), c current 5]` →
  ranks `[(b, 1), (a, 2), (c, 3)]`; range `{number, template {kg, 1}}` `[a current 3 progress 0.9 (you), b current 5 progress 0.9]` →
  ranks `[1, 1]`, `Level with 1st` (a different `current` on a shared rank 1 shows no gap).
- Days boards (computed, `reading` = the time streak challenge): `rankRows([a 9, y 6 (you)])` with
  `fmt = daysFmt` (`k = jsRound(n)`, `"\(k) day"` / `"\(k) days"`) and `unit ""` → `3 days to 1st`; `[a 7, y 6 (you)]` →
  `1 day to 1st`; the default `fmt` on that board → `3s to 1st` (why a days board passes its own). 05's `rankLine` of
  the first → `3 days to 1st.`; of `[y 5 (you), z 5]` on autumn with `fmtFor(autumn)` and `km` → `Level with 1st.`
- Limit `{coffees, limit 2 daily}`: `rankRows([a 3, b 1])` → `[b, a]`.
- Standing: `standingFor(autumn, status of the bound Run)` → `{47.6, km, total}`; `daysLogged(Reading entries, reading)` → `of 18`,
  `1 ≤ done ≤ 18`; `standingFor(reading, status, entries)` → `{"<done>", "of 18 days", days}`; november `{reach 47.6 of 100}` →
  `{47.6, of 100 km, target}`; `{37.9 of 400}` → rest `of 400 km`; `{2 of 12.5}` → rest `of 12.5 km`; `standingFor(autumn, nil)` → nil.
- `daysLogged([{10-12, 0}, {10-13, 1}, {10-13, 1}, {10-14 no value}, {10-11, 1}], {start dayIso(10-12), end dayIso(10-31), streak})` →
  `{done 2, of 7}`.
- `boardValue(autumn, {reach 52})` → `52.0`; time `{reach 3960}` → `1h 06m`; `(reading, {streak 4})` → `4`; `(autumn, nil)` → `""`.
- `eyebrowFor(public, 6)` → `Public challenge · 6 people`; `(public)` → `Public challenge`; `(space, 3)` → `Private group · 3 people`;
  computed `(unlisted, 1)` → `Challenge by link · 1 person`; `()` → `Public challenge`; on iOS `(space, atGroup, 3)` → `Group · 3 people`.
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
- In a group space (`at:space/did:plc:preview7harness7fixturez/app.ethogram.group/3grp/<did>/app.ethogram.challenge/3c`):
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
  `Resting pulse is in a private space, so a new one set up the same way counts for you.`; no tracker → label only;
  `setupLeaves(personal, public)` true; `(inGroup, other group)` true; `(inGroup, own group)` false; `(public Run)` false.
- `groupChoices` (TIDs from `tid(ms) = ((ms * 1000) << 10 | 7)` in the sortable base32 alphabet, 13 chars;
  `t = Date.UTC(2026, 9, 3, 9, 30)`): `tidTime(tid(t))` → t; `"self"`, `""` → nil; one `Morning run crew` → that label;
  unnamed → `A private group`; two unnamed 9 days apart → `A private group, made 3 October`, `… made 12 October`;
  `[Crew t, Crew t + 1 min, Crew 'notatid']` → `["Crew, made 3 October (1)", "Crew, made 3 October (2)", "Crew"]`.
  Computed `tidTime("3l3qo2vutsw2b")` → 1725911162251; uppercase → nil.
- Notes (`me = did:plc:me`): read `[mira 'Out in the rain' 10-17, me 'Week one done' 10-12, jonas '   ' 10-18]`, kept
  `[me 'Week one done' (same uri), me 'Just now' 10-18 20:20]` → texts `["Week one done", "Out in the rain", "Just now"]`, mine
  `[true, false, true]`; a space note read and kept with the same URI → 1. `noteAuthor(mine)` → `You`; `(displayName Mira Okafor)` →
  `Mira Okafor`; `(handle mira.bsky.social)` → `@mira.bsky.social`; nil → `Someone`; space → `A member`. `notesPrivacy(public)` →
  `Notes are public, like the challenge.`; `(unlisted)` → `Notes show to anyone who opens the challenge.`; space → `""`.

- Since `ddecb23`, measured (check-groups "measured", fixtures of 5.0, en-GB):
  - metric: `metricOf(tracker mRun)` → `{number, value, m, 3, nil, dimension distance}` (the base, never the pin); scratch amount
    km 1 dimension distance → the same; scratch count with a dimension → `{counter, glasses, 0, nil}` (no dimension); dimension nil
    → `{value, km, 1, nil}` (no key). `winOptions` → `[Most km, Reach a target, Every day]`; `metricTarget` → `{km, 0.1, 2}`;
    free text km 1 → `{km, 0.1, nil}`; `goalForWin(reach, scratch, 100)` → `{reach, value, sum, increase, targetValue 100000000}`;
    `scratchTemplate` → `BASE_KM`; a measured scratch draft (reach 100, 11-01…11-30) → template `BASE_KM`, target 100000000,
    `ruleLine` → `Reach 100 km between 1 and 30 November`; `emptyDraft(now).dimension` → nil.
  - imperial: `winOptions[0]` → `Most mi`; `metricTarget` → `{mi, 0.1, 2}`; `goalForWin(reach, 100)` → 160934400;
    `whatWords(measuredNov)` → `Reach 62.14 mi`; `ruleLine(measuredAutumn)` → `Most mi in October`; decrease → `Least mi`;
    `boardNote` → `Totals in mi, from each person’s tracker for this challenge.`; `challengeUnit(measuredAutumn)` → `mi`,
    `(autumn)` → `km`; `fmtFor(measuredAutumn, reach)(14100)` → `8.76`, `(streak)(5)` → `5`; `joinSentence(measuredNov)` →
    `Joining is public: your name and November mi show on the board. Leave any time; what you log stays yours.`
  - Standing (status `{reach, 14100, target 100000, m}`): metric `standingFor(measuredNov)` → `{14.10, of 100 km, target}`;
    measuredAutumn, target nil → `{14.10, km, total}`; `boardValue` → `14.10`; `togetherWords([14100, 200000])` →
    `214 km together`; gap 18500 vs you 14100 → `4.40 km to 1st`; level → `Level with 1st`. Imperial: `{8.76, of 62.14 mi, target}`,
    `133 mi together`, `2.73 mi to 1st`; `temp` 20 vs you 18 → `3.6 °F to 1st`; days clean (limit 0; status `{limit, 12, 0, days}`)
    → `{12, days, total}`, `boardValue` → `12`.
  - Joining: `qualifyWords({november uri, measuredNov}, mRun)` → `What you log in Run from 1 November counts, so you log once.
    It’s public and measures distance, so it qualifies.`; `joinModel(measuredNov, [mRun, Run])` options → `[mRun]`;
    `joinModel(november, [mRun, Run])` → `[Run]`.
- Since `ddecb23`, computed (scratch Node over `groups.js`, en-US): `challengeUnit` of time → `""`, of a free `"  pages "` →
  `pages`; `challengeMeasured`: time false, measured reach true, streak true, limit 0 false, no goal true, counter false;
  `metricTarget` free kg scale 3 → `{kg, 0.01, nil}`, scale 0 → `{"", 1, nil}`, mass → `{kg, 0.1, 1}`, temperature →
  `{°C, 0.1, 1}`; `qualifyWords` of a mass challenge from 1 November with Lift → `What you log in Lift from November 1 counts, so
  you log once. It’s public and measures weight, so it qualifies.` (en-GB `from 1 November`); `scratchTemplate` of a measured
  metric → `{value, m, 3, distance}`; `emptyDraft` keys `[source, trackerUri, kind, unit, scale, dimension, win, target, name,
  start, end, where, group, groupName, invitees, takePart]`. Imperial: `fmtFor(measuredAutumn, reach)("x")` → `""`, `(0)` →
  `0.00`; limit 5000000 weekly → `Under 3.11 mi a week`; range → `Stay in range`; `goalForWin(reach, mass metric, 10)` → 45359.
- Since `ddecb23`, a bound column and workouts (check-groups, en-GB):
  - A form bound to `hr` (bpm), decrease mean 140 → `Get down to 140 bpm`, `ruleLine` `Get down to 140 bpm between 1 and 31
    October`, `challengeUnit` `bpm`; no target → `Lowest average`; kcal (scale 1) sum 50005 → `Reach 5,000.5 kcal`; a rollup
    at scale 0 (900) → `Reach 900`; basis count 12 → `Reach 12 rows`; a column that is gone → `Most in total`.
  - `challengeFields` from `mineRunning`, win most: substrate dataset, template keys `[inputMethod, entryMode, sport, fields]`,
    `[workout, run]`, fields `workoutColumns('run')` (no pin, no private column), no `metrics`, icon `🏃`; a plain form's template
    keys `[inputMethod, fields]`. For most, reach 12 and daily the keys are `[name, substrate, startDate, endDate, goal, template,
    icon, allowlist]` and the goals `{reach, count}`, `{reach, count, 12}`, `{streak, daily}`, the same as without `entryMode`.
  - A swim's distance (goal reach field distance sum 5000000): metric `Reach 5,000 m`, `ruleLine` `Reach 5,000 m between 1 and 31
    October`; a run `Reach 5 km`; imperial swim `Reach 5,468 yd`, `challengeUnit` `yd`, run `Reach 3.11 mi`.
  - Counts: `Most runs`, `Reach 12 runs`, a swim `Reach 12 swims`; `standingFor` (3 of 12) → `{3, of 12 runs, target}`;
    `togetherWords([3, 4])` → `7 runs together`; `winOptions({dataset, form, workout, ride})[0]` → `Most rides`; no sport →
    `Most workouts`; a plain form → `Most rows`, `Reach 12 rows`, `7 entries together`. `metricOf(mineRunning)` →
    `{dataset, form, "", 0, nil, entryMode workout, sport run}`, `winOptions` → `[Most runs, Reach a target, Every day]`; a swim →
    `Most swims`; no sport → `entryMode` only; a plain or generic form → keys `[substrate, inputMethod, unit, scale, rating]`.
    `draftRule(mineRunning, most, 11-01…11-30)` → `Most runs in November`.
  - Moving time (goal field `moving`): reach 18000 → `Reach 5h`, `ruleLine` `Reach 5h between 1 and 31 October`; limit 3600 daily →
    `Under 1h a day`; no target → `Most time`; `challengeUnit` `""`; `fmtFor(reach)(3130)` → `52m`; `standingFor` (14355 of 18000)
    → `{3h 59m, of 5h, target}`; `togetherWords([3600, 5400])` → `2h 30m together`; `boardNote` → `Totals in hours and minutes,
    from each person’s tracker for this challenge.`; a distance goal 100000000 metric → `Reach 100 km`; a plain form's `moving`
    duration column (unit s) → `Reach 18,000 s`, `challengeUnit` `s`.
  - Joining Mira's run challenge (bound to distance) with `[mineRunning, a ride, a form with a free-text distance]` → options
    `[wrun]`, title `Your Running tracker`, default `mineRunning.uri`, copy title `A new tracker for this`.
  - Stopped (`ride`, 5.0): `Challenge.progress` → stopped `hr`, indeterminate, current nil; `boardSelfValue` nil (and for autumn,
    and for a streak); `standingFor` nil (and for a streak); `Challenge.stoppedWords(stopped, "Ride")` → `Heart rate is private
    now, so Ride doesn’t count here.`; the same tracker with hr unlisted → not stopped, current 290, `standingFor.strong` `290`;
    a tracker in a group's space with hr private → scored as before.
- `challengeFigure` (P9.2, D-30; check-social-models "challenge · its figures as the pace says them", en-US): a count of 20
  runs (a workout template, sport run) → `[12, 1, 0, 2.6, -2]` → `[12 runs, 1 run, 0 runs, 3 runs, 2 runs]`, `amount(3)` and
  `amount(-3)` 3; `(15/14, places 1)` → `1.1 runs`, `(1.04, places 1)` → `1 run`; a plain form's count → `3 rows`, `1 row`; a
  journal's → `1 entry`, `3 entries`; a game's → `1 match`, `3 matches`; a time challenge → `(12000)` `3h 20m`, `(3600)` `1h`,
  `amount(7200)` 2; a workout's moving time → `(12000)` `3h 20m`, `amount(5400)` 1.5; a measured distance (`{value, m, 3,
  distance}`) metric → `(42500)` `42.5 km`, `(150000)` `150 km`, `(1234.5, places 2)` `1.23 km`, `amount(42500)` 42.5; imperial →
  `(42500)` `26.4 mi`, `(160934.4)` `100 mi`, `amount(42500)` ≈ 26.408; free text `{unit pages, scale 0}` → `(12.34)` `12.3
  pages`, `(250)` `250 pages`; a form bound to a `reps` column (unit reps) → `(150)` `150 reps` (the column's unit, not a
  count of rows). `dayOf("2026-10-31T12:00:00.000Z")`, `dayOf("2026-10-31")` and `dayOf(dayIso("2026-10-31"))` → `2026-10-31`.
- `challengeFigure` as a `GoalFigureFormatter` (computed, scratch Node 22, NOW_SOCIAL, en-US; template `{unit km, scale 1}`,
  free text): `fig(150)`, `fig(150, places: 1)`, `fig(150, bare: true)` and `fig(150, trim: true)` → `150 km`; `amount(150)` 150.

### 5.14 Challenge edit (`ChallengeEditTests`; check-groups)

- `othersJoined(6, true)` → 5; `(1, true)` → 0; `(0, false)` → 0; `(nil, true)` → nil.
- `editModel(november, now, others 0)` → start/end/target editable, `start.min "2026-10-18"`, target
  `{amount, 100, km, 0.1, editable, ""}`.
- `others 213` → start `(false, joined)`, target `(false, joined)`, end `(true, laterOnly, min "2026-11-30")`; `others nil` →
  start and target reason `unknown`, end `(true, laterUnknown, min "2026-11-30")` (`It can only move later until who has joined can be read.`).
- `editModel(autumn, others 0)` → start `(false, started)`, end `(true, min "2026-10-18")`, target nil; at `2026-11-03 10:00` → both not editable.
  Computed: `editModel(autumn, others nil)` → end `(true, laterUnknown, min "2026-10-31")`.
- `editFields(november, {name '  120 km in November ', about 'Canal loop counts.', start 11-01, end 11-30, target '120'}, model0)` →
  no problem, name `120 km in November`, description `.set("Canal loop counts.")`, startDate nil, goal.targetValue 1200, goal.type
  unchanged; moving to `11-02`…`12-02` → `startDate dayIso(11-02)`, `endDate dayIso(12-02)`.
- Problems: blank name → name; end 10-30 → end; start 10-01 → start; target `"0"` → target; with `others 3` end 11-20 → message
  `LOCK.laterOnly`; with `others nil`, draft `{name x, about "", start 11-01, end 11-20, target ""}` → `{end, LOCK.laterUnknown}`
  (the same words as the lock); with `others 0` that draft → no problem, `fields {name x, endDate dayIso(11-20)}`;
  locked target 500 and start 11-05 → no problem, no goal, no startDate.
- `targetField(time 36000).value` → 10; `targetToStored(time, 12.5)` → 45000; list count 30 → `(count, entries)`;
  `targetToStored(list, 31.7)` → 31.
- `leaveModel(november, clone participation, copy tracker {uri at://me/app.ethogram.number/c, source.uri november.uri}, 12 entries)` →
  `{true, 12, Also delete my copy (12 entries), also 0, note ""}`; 1 → `(1 entry)`; 0 → `(nothing logged yet)`; autumn with `bind` and Run → copy false;
  a copy of something else → copy false. Computed: 1500 entries → `Also delete my copy (1,500 entries)`.
- The copy counting elsewhere (D-3): participations `[{challenge november, tracker copy.uri, clone}, {challenge at://ana/app.ethogram.challenge/dec, tracker copy.uri},
  {challenge at://x/c/y, tracker at://me/app.ethogram.number/else}]`, `nameOf` naming `dec` `December climb` →
  `{also 1, note "It also counts for December climb."}`, label `Also delete my copy (nothing logged yet)`; no `nameOf` →
  `It also counts for another challenge.`; `nameOf` returning `"   "` → the same; one more `{challenge at://b/c/z, tracker copy.uri}` →
  `{also 2, note "It also counts for 2 other challenges."}`; the `dec` participation listed twice → `also 1`; only this challenge's own
  participation → `{also 0, note ""}`; not a copy (autumn, `bind`) with those participations → `{copy false, also 0, note ""}`.

- Since `ddecb23` (check-groups, en-GB): `measuredNov` imperial → `editModel.target` `{amount, 62.14, mi, 0.1}`; the
  target typed back as `"62.14"` → `fields.goal` absent (it would store 100004 m); `"50"` → targetValue 80467200;
  `targetToStored(measuredNov, 50)` → 80467200; metric → `target.value` 100, kind `amount`. Workouts: a count of runs (12) →
  `targetField` `{count, …, runs}`, a plain form's → unit `rows`; moving time reach 18000 → `{hours, 5, hours, 0.5}`,
  `targetToStored(…, 2.5)` → 9000; a distance goal metric → unit `km`.
- Computed (scratch Node, en-US): a free km reach 1000 at scale 1 → `{amount, 100, km, 0.1}`; a form bound to a mass column
  (goal 1000000 at scale 1) metric → `{amount, 100, kg, 0.1}`, 50 → 500000; imperial → `{amount, 220.5, lb, 0.1}`, 50 lb → 226796.
  A form bound to a free-text kcal column (`number`, unit `kcal`, scale 1; goal reach field kcal sum 50005) → `targetField`
  `{count, 50005, rows, 1}`, `targetToStored(…, 12.5)` → 12, while `Groups.whatWords` reads `Reach 5,000.5 kcal` (2.24).

### 5.15 Challenge readings and model (`ChallengeReadingsTests`, `ChallengeTests`; check-social-models, NOW_SOCIAL)

- `clamp01(1.4)` 1, `(-2)` 0, `(.nan)` 0, `(0.25)` 0.25.
- Status vectors: `S1 = {reach increase 268/400 km}`, `S2 = {reach decrease 80/75 kg}`, `S3 = {reach 420/400 met}`, `S5 = {streak 6}`, `S6 = {limit 3600/7200 unit ""}`,
  `S7 = {reach 42750/0 ml}`. `readingText(S1)` → `268 of 400 km`; `(S7)` → `42,750 ml`; `heroReading(nil).big` nil, `readingText(nil)` `""`.
- `paceLine` (P9.2; `scripts/check-social-models.mjs` holds the vectors):
  the 400 km challenge (`{10-01, 10-31}`, number, reach sum 400, template
  `{unit km, scale 1}`) with S1 active → `On pace, 462 km at this rate.`;
  a slower S1 (current 150) → `Behind the pace, 17.9 km a day gets you
  there.`, and with `withTarget` `… reaches 400 km.`; S3 (met), ended,
  upcoming, S5 (a streak), S2 (coming down) and an average (reach mean 7)
  → `''`; started the day before (`startDate 10-17`, too soon for a
  projection) → `''`; a stopped status → `''`.
- `paceLine` in its own words (check-social-models "challenge · the pace in
  its own words", the October window, day 18 of 31; `st(c, t) = {reach
  increase c/t, met c >= t}`; W = `withTarget`): a count of 20 runs (a
  workout template, sport run) at 6 → `Behind the pace, 1 run a day gets
  you there.`, W `… 1 run a day reaches 20 runs.`; at 5, W → `Behind the
  pace, 1.1 runs a day reaches 20 runs.` (15 in 14 days, never a whole 1
  that falls short); at 14, W → `On pace, 24 runs at this rate.` (floored
  to whole runs); the same with its dates stored as noon (`dayIso`) reads
  the same; on its last day (Oct 31, 12:00) at 18 → W `Behind the pace, 2
  runs today reaches 20 runs.`, without `… 2 runs today gets you
  there.`; a journal's count of 20 at 6, W → `Behind the pace, 1 entry a
  day reaches 20 entries.`; a time challenge of 36000 s at 10800, W →
  `Behind the pace, 3h 30m a week reaches 10h.`, at 30000 → `On pace, 14h
  21m at this rate.`; a workout's moving time of 18000 at 3600, W →
  `Behind the pace, 2h a week reaches 5h.`; a measured distance (`{value,
  m, 3, distance}`, reach sum 100000000) at 20000 of 100000, W → metric
  `Behind the pace, 5.7 km a day reaches 100 km.`, imperial `Behind the
  pace, 3.6 mi a day reaches 62.1 mi.`; 20 runs of 20, or ended → `''`.
- `paceLine` computed (Node 22, NOW_SOCIAL, en-US; the October window,
  number, template `{unit km, scale 1}`, a status's target as given): a
  project status (2/5), an indeterminate one, a limit, a `latest` reach,
  a 0 target, an inverted window, or a September window still called
  `active` → `''`; a list challenge whose goal says `aggregation:
  'latest'` still counts, 6 of 20 → `Behind the pace, 1 entry a day gets
  you there.`; 31 at 16.98 (the line at 17, 0.02 behind, which prints
  "0.0 km") → `On pace.`, at 16.9 → `Behind the pace, 1 km a day gets
  you there.`; 0.5 of 2 → `Behind the pace, 1.5 km in 14 days gets you
  there.` (the lot: 0.75 km a week reads under 1); on its last day
  (Oct 31, 12:00) at 399 of 400 → `On pace, 1 km today gets you there.`,
  with `withTarget` `… 1 km today reaches 400 km.`
- `paceLine`, Swift's arguments (computed, scratch Node 22, NOW_SOCIAL,
  en-US; the 400 km challenge, the October window, `{reach increase
  c/400}`): current null → `Behind the pace, 28.6 km a day gets you
  there.` (Swift passes `s.current ?? 0`); target null → `''`; at 150
  with a window day the regex passes but no calendar holds (`endDate
  '2026-13-45'`, or `startDate '2026-00-01'`) → Swift `''` (C-237),
  where the JS says `Behind the pace, 250 km in NaN months gets you
  there.`, with `withTarget` `… reaches 400 km.`; the same at `{10-01,
  10-31}` → `Behind the pace, 17.9 km a day gets you there.`.
- `Challenge.progress` of a tracker whose own goal counts from its start
  (P9.3; check-social-models "challenge · a tracker’s own goal counts
  over the challenge’s days, never from its start (challengeProgressFor)",
  line 839; Books `{value, books, 0}`, its goal `{reach sum increase 100,
  countFrom start, startDate dayIso(2026-10-15)}`, rows 10-05 3, 10-20 2
  and 09-20 7, the window `{2026-10-01, 2026-10-31}`): its own status →
  current 2; with no challenge goal → current 5, target 100 (`5 / 100
  books`); the same goal without `countFrom` and `startDate` → 5; the
  challenge's goal `{reach sum 4}` → current 5, target 4, met true; the
  tracker's goal still has `countFrom start` and its `startDate`.
  Computed (scratch Node 22, the bench's fixture): a challenge `goal: {}`
  (no type) → 5; the tracker's `startDate` alone → its own 12, the
  challenge 5; `countFrom 'all'` with a `startDate` → 12 and 5;
  `countFrom start` with no `startDate` and `createdAt 2026-10-10` → 2
  and 5; `startDate 2026-09-01` → 12 and 5; no window (`{}`) → 12, every
  row.
- `valueFormatter(time, S6)` is the duration formatter, `(time, S5)` formatNum; `readingText(S6, duration)` → `1h of 2h`;
  `formatDurationPadded(3960)` → `1h 06m`.
- `challengeCount(1, 0, 0)` → `1 challenge`; `(3, 2, 1)` → `3 challenges · 2 running · 1 joined`.
- A phase passed as a lifecycle (3.7; computed, scratch Node 22, NOW_SOCIAL, en-US, `reconcile/r06/phase.mjs`):
  `ChallengeLifecycle(phase)` gives each of the three cases its own. On a window's last day, `{10-01, 10-18}`,
  `phaseOf` is active and `paceLine(…, withTarget: true)` at `{reach increase 390/400}` (the
  400 km template) is `On pace, 10 km today reaches 400 km.`.
- `phaseOf` (NOW_SOCIAL): `{start 10-19}` upcoming; `{end 10-18}` active, its last day; `{end 10-17}` ended;
  `{start 10-18}` active; `{}` active. New York: `{end 10-18}` at Oct 18 10:00 → active, at Oct 19 00:00 → ended.
- `Challenge.templateKeys` equals the 10 keys `[inputMethod, unit, scale, dimension, rating, vocabulary, categories, fields,
  rollups, milestones]` (since `ddecb23`, `dimension` added; never `entryMode` or `sport`); `substrates` → `[number, time, list,
  dataset, project]`.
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

- Since `ddecb23`, measured (check-social-models "challenge · units"; `T` with `value, distance, m, 3`):
  `templateFromTracker(mrun)` and of a tracker pinned yd → `{value, distance, m, 3}`; connected → `{value, m, 3}`; dimension
  `furlongs` → `{value, m, 3}`; a form column pinned lb → the column without `unitOverride`, rollups the same array;
  `templateFromDraft` of `measureFields(distance, yd, metric)` → the base. `metric(tracker kms)` (`unit km, scale 1`, distance)
  → `{dimension distance, m, 3}`; a free Run → no `dimension`; a stored measured template → `distance`; a value draft
  `{mass, kg, 1}` → `{mass, g, 1}`; a counter draft with a dimension → none. `compatibleTrackers(km, [mrun, yards, miles, kms,
  lift, run])` → `[mrun, yards, miles, kms]`; a free km challenge with `[mrun, kms, run]` → `[run]`; a measured challenge with
  `[run]` → `[]`; a measured mass column → `[kg, lbpin]` of `[kg, lbpin, free, dist]`. `readingFormat(km, {14100 of 100000 m})`
  → `readingText` `14.10 of 100 km`, `heroReading` `{big "14.10 of 100", unit km, paired true}`; `valueFormatter(number, st,
  template)(14100)` → `14.10`; free km → `unit` nil, `target` = `fmt`, the same text as before; a streak and days clean → `unit`
  nil. `rankDescriptor(km)` → `Most km` (and free km `Most km`); imperial → `Most mi` (free km stays `Most km`),
  `8.76 of 62.14 mi`; `challengeInvitePayload` of "100 mile November", imperial → message `I started a challenge on Ethogram:
  “100 mile November”. Come compete for the most mi.`
- Since `ddecb23`, private columns (check-social-models "challenge · private columns"; columns distance km 1, hr, cal; rollups
  effort `hr * 2`, burn `cal + distance`): a template carries no `visibility`; a plain form's `fields` is the same array;
  `buildTemplate({challenge})` of an older template with a private column → the columns without it (the record untouched).
  `compatibleTrackers` bound to hr over `[pub, hrPriv, hrOff, calPriv]` → `[pub, hrOff, calPriv]`; rollup effort → the same;
  burn → `[pub, hrPriv, hrOff]`; distance and a count → all four; a group challenge with a group-space ride (hr private) → it.
  `Challenge.progress` of hrPriv → `stopped {private, hr, Heart rate}`, `indeterminate true`, current/progress/met/target nil,
  label `""`, no `150` or `290` in its JSON; `readingText` `""`, `heroReading.big` nil, `paceLine(…, active)` `""` (P9.2); effort →
  `stopped {private, effort, Effort}`; hrOff → not stopped, current 290; pub → 150; `stoppedWords(stopped, "")` → `Heart rate is
  private now, so your tracker doesn’t count here.`; not stopped or nil → `""`.
- Since `ddecb23`, workouts (check-social-models "challenge · workouts"): `templateFromTracker(running)` keys `[inputMethod,
  entryMode, sport, fields]`, `{form, workout, run}`, fields `workoutColumns('run')` without `visibility` or `unitOverride`, no
  metrics or icon; `buildTemplate({tracker})` keys `[icon, inputMethod, entryMode, sport, fields]`; sport `kayak` rides as it is;
  no sport → the mode alone; `buildTemplate({challenge})` of a stored workout template → the same object; `templateFromDraft` of a
  swim → `[inputMethod, entryMode, sport, fields]`; a plain form → `{form, fields}`; a generic form with a stray sport → no mode;
  cricket darts → `{scorecard}`. `metric(tracker swim)` keys `[substrate, inputMethod, entryMode, sport, scale, unit, rating,
  fields, rollups]`; from a stored template and from a draft → `[workout, swim]`; `Figures.figureUnit(metric, field distance)`:
  metric swim `m`, ride `km`; imperial swim `yd`, ride `mi`; a plain form or a game → neither key. `compatibleTrackers` of a run
  challenge (distance) over `[mine run, ride, swim, freeKm, pinned run]` → `[mine, pinned]`; a count of runs → `[mine, pinned]`;
  a workout template with no sport → `[mine, ride, swim, pinned]`; a plain form's count → all five; a cadence goal from a ride
  template → `[ride]`. Scoring `mine` (10-05 10200000 and 5000000, 09-30 8000000) → current 15200, target 100000, not stopped.
- Computed (scratch Node, NOW_SOCIAL, en-US): `stoppedWords` of `{key hr, label ""}` with `"  "` → `hr is private now, so your
  tracker doesn’t count here.`; `{key "", label ""}` with Ride → `What it counts is private now, so Ride doesn’t count here.`;
  `" Heart rate "` with `" Ride "` → `Heart rate is private now, so Ride doesn’t count here.`. The stopped status JSON (hrPriv,
  the challenge's goal `goal('field', 'hr')` with `direction: 'increase'`) is exactly
  `{"type":"reach","met":null,"progress":null,"current":null,"target":null,"min":null,"max":null,"unit":"","direction":"increase",
  "label":"","indeterminate":true,"stopped":{"code":"private","key":"hr","label":"Heart rate"}}`; with no goal type it is the same
  with `"type":"none"`; with no `direction` (the bench's own `hrCh`, check-social-models lines 647 and 663) it is the same
  with `"direction":null` (Swift nil). `rankDescriptor`: imperial decrease mass → `Lowest lb`; limit volume → `Least fl oz`.
  `buildTemplate` with an unchanged stored template → the same object. `metric` of a value draft `{distance, mi, 2}` →
  `{m, 3, distance}`; a dataset challenge whose template names a dimension → no `dimension` key. `readingFormat` (km
  template) → unit `km`, `fmt(14100)` `14.10`, `target(100000)` `100`; `heroReading(stopped)` → `{nil, "", false}`;
  `heroReading(…, unit: "")` keeps `""`; `valueFormatter` with a template and no goal → `14.10`; `readingFormat` with no goal
  and type none → `[14.10, km]`; no template → `unit` nil.
- Computed (Node 22, `TZ=Europe/London`; the session's `k3fold/f06/stopped.mjs`: a Ride form with `hr` private, a challenge goal
  bound to `hr`, no entries): the stopped status's `type` and `direction` read the goal's raw values (2.23). Type `'sideways'` →
  `"sideways"`; `''`, `null` or no type → `"none"`; `5` → the JS `5`, Swift `"5"`. Direction `'sideways'` (a limit) →
  `"sideways"`; `''` → `""`; `null` or none → `null` (Swift nil). Every other key is as in the JSON above.

### 5.16 Spaces (`SpacesViewTests`, `SpacesCreateTests`; check-spaces **en-GB**)

- `spaceGate({idle})`, `({checking})` → checking; `({ready, supported})`, `({checking, supported})` → ready; backend → off, reason backend,
  line matches `this app’s server` (case-insensitive), `after` matches `sign out and back in`; pds → reason pds, line contains
  `server that hosts your account`, no `after`; no reason online → line `The check didn’t get an answer. Check again in a moment.`,
  no `after`; offline → line contains `offline`; errorStatus 401, 403, or error `InsufficientScope: missing space scope` → `after`
  contains `sign out and back in`; 503 → no `after`. `spaceGate({})` → off, `Couldn’t check just now`.
- `recheckWords(offPds, {pds}, answered)` → `{Checked. Nothing has changed., false}` (never the title); ready → ready: same words;
  pds → ready → `{Checked. Private spaces work here now., true}`; ready → pds → `{Checked. Your account’s server doesn’t offer them yet., true}`;
  not answered with supported kept → `{Couldn’t check just now. Try again in a moment., false}`; unknown → unknown not answered →
  `Still no answer. Try again in a moment.`; checking → `""`.
- `spacesRowValue`: checking `""`; pds/backend `Not available`; no reason `""`; ready no groups `Just you`; 1 group `1 group`;
  3 → `3 groups`; `{}` → `""`; `{supported}` → `Just you`.
- `trackersInSpace([a sp, b nil, c sp archived, d other], sp)` → `[a, c]`; nil space → `[]`. `personalWords` → `Not made yet`,
  `Nothing in it yet`, `1 tracker`, `4 trackers`. `groupRowWords(mine, 3)` → `Yours · 3 members`; `(not mine, 1)` →
  `You’re a member · 1 member`; `(mine, nil)` → `Yours`.
- `groupDraftHasContent`: `{}` false; name `"  "` false; name Crew, description x, a member → true.
- `newGroupProblem({name ""})` → `{name, Give the group a name.}`; offline → field nil, message contains offline; unsupported →
  message contains `private spaces`; ok → nil.
- `cleanGroupDraft({name: "  " + 150 × "x" + "  ", description "  ", members [{did:a}, did:b, {did:a}, {did:me}, {did 'nope'}, nil]}, myDid: did:me)` →
  name 100 chars, no description key, members `[did:a, did:b]`; description `" For runs "` → `For runs`. Computed: 60 × `👨‍👩‍👧`
  (18 bytes each) → 11 of them (198 bytes ≤ 200); 150 × `é` → 100.
- `newGroupWhy`: name `""` tried → `""`; untried → `""`; offline → `You’re offline. Making a group needs a connection.` (with or
  without a name, tried or not); outcome none → `Nothing was made. Try again.`; Crew tried → `""`; unsupported → contains `private spaces`.
- `afterFailedCreate([g1], [g1 mine, g2 mine])` → made g2; `[g1 mine]` → none; not listed → unsure; `[g1 mine, g3 not mine]` → none;
  `([], [a mine, b mine])` → unsure; `halfMadeGroup` → g2 / nil.
- `halfMadeWords`: name failed, picked 2 → `Everyone you picked is in it, but its name didn’t save, so it shows as “A private group” for now.`;
  picked 0 → no `not everyone`; members `[b]` picked 2 → `Adding people stopped part way, so 1 of the 2 people you picked isn’t in it yet, and it has no name yet.`;
  `[a]` picked 1 → `… so the person you picked isn’t in it yet, …`; `[a, b, c]` picked 3 → `… so the 3 people you picked aren’t in it yet, …`;
  `[me]` owner me picked 0 → `Setting it up stopped part way, so it has no name yet.`; computed `[me, a]` picked 3 →
  `… so 1 of the 3 people you picked isn’t in it yet, …`; `[a, b]` picked 2 → `… so the 2 people you picked aren’t …`.
- `runGroupSteps` (plan `{owner me, members [a, b, me, a], name Crew}`; fakes that log and fail on cue):
  `groupMembersToAdd(me, [a, b, me, a, nil])` → `[me, a, b]`; success → `(nil, at:space/me/g/1, named, [])`; fail space →
  `(space, nil, [me, a, b])`; fail b → `(members, uri, [b], not named)`; fail name → `(name, [], not named)`; resuming the members
  failure logs `[b, name]` and ends `(nil, named)`; resuming the name failure logs `[name]`; failing b again from the members
  result → `(members, same uri, [b])`.
- Board (space fixture Crew 400 km, `hrefFor = /profile/<did>`): rows `[(1, Rowan, 48.6), (2, You, 37.9), (3, Imani, 16.3)]`;
  yours has no href; Rowan's → `/profile/did:plc:preview7member7rowan`; with `trackerUri` hrefs a member row starts `/space/` and ends
  `/did:plc:preview7member7rowan/app.ethogram.number/t1`; fractions: leader 1, Imani in (0.3, 0.35); `groupPlace` → `{2nd, of 3}`;
  alone → nil; `boardLine` → `103 km together. Totals in km, from each person’s tracker for this challenge.`; a streak goal → no `together`.
  Computed asc (`{number s1, limit 5}`, `[a 1, b 4 you, c nil did:c, d 0 Dee]`) → values `[1.0, 4.0, "", 0.0]`, fractions `[0, 0, 0, 1]`,
  names `[A member, You, A member, Dee]`, hrefs `[nil, nil, /p/did:c, /p/did:d]`; streak `[3, 1]` → values `[3, 1]`, fractions `[1, 0.333…]`.
- `remoteSpaceWhy` for the nine reasons (`unsupported`, `personal`, `offline`, `refused`, `signin`, `signedOut`, `missing`,
  `partial`, `error`) → nine different lines; `signedOut` → `It’s kept in a private space, which only its members can open once signed in.`;
  `error`, an unknown reason and nil → the default line `It’s kept in a private space, and it couldn’t be read just now. Try again later.`
  `spaceReadReason(401, FRONTEND_SESSION_INVALID)`, `(401, OAUTH_SESSION_MISSING)`, `(message Not authenticated)` → signin, and
  `remoteSpaceWhy(signin)` contains `Sign in again`; `(403, Forbidden)` → refused; `(401, InvalidToken)` → refused;
  `(500, "Could not access the member’s host")` → error; `(502)` → error; nil → error.
- `deleteGroupWords([])` → button `Delete`, description contains `Everyone loses access`; `[{Crew km, 12}]` → first sentence
  `Your tracker in it, Crew km, goes too, with its 12 entries`, button `Delete it and 1 tracker`; `[A 1, B 0, C 2, D 0]` → starts
  `Your 4 trackers in it (A, B, C and 1 more) go too, with their 3 entries.`, button `Delete it and 4 trackers`; `[A 0]` → no `with its`;
  every description contains `can’t be recalled`. Computed `[A 1, "" 0]` → `Your 2 trackers in it (A and Untitled) go too, with their 1 entry. …`;
  `[A]` → `Your tracker in it, A, goes too. …`.
- Copy rules over every string returned: no U+2014, no `PDS`, no `encrypt`; `private` only inside `private space(s)` or `private group(s)`.

- Since `ddecb23` (check-spaces, en-GB): `personalWords` `{exists, 0, forms 1}` → `Private columns of 1 form`; forms 3 →
  `Private columns of 3 forms`; `{2, forms 1}` → `2 trackers and private columns of 1 form`; `{1, forms 0}` → `1 tracker`;
  `{exists false, forms 2}` → `Not made yet`; columns 1 → `1 column`; `{2, columns 3}` → `2 trackers and 3 columns`;
  `{1, columns 0}` → `1 tracker`; `{0, columns 0, forms 2}` → `Nothing in it yet` (columns wins); routes 1 → `Routes of 1 workout`;
  `{1, columns 0, routes 1}` → `1 tracker and routes of 1 workout`; `{0, 2, routes 1}` → `2 columns and routes of 1 workout`;
  `{1, 2, routes 3}` → `1 tracker, 2 columns and routes of 3 workouts`; all 0 → `Nothing in it yet`; not made → `Not made yet`.
  Computed: forms 2 and routes 2 → `Private columns of 2 forms and routes of 2 workouts`; count `"2"` (JS string, JS-only: the
  Swift signature takes `Int`) → `2 trackers`.
- `namesWords` (04's vectors) through `SpacesView`: `[A]`, `[A, B]`, `[A, B, C]`, five → `A, B, C and 2 more`, `[]` → `""`;
  computed `[" A ", "", nil, "B"]` → `A and B`.
- `formsWithPrivateColumns(ts, spaceOf: t.space)` over `[Zen (calm private), Space form (in the personal space), Plain, Unlisted
  (kcal unlisted), Arm (Weight private, an unlabelled pw private)]` → `[[a, Arm, [Weight, pw], "Weight and pw"], [z, Zen, [Calm],
  Calm]]`, each row carrying its tracker, `routes` false; the private-fields fixture → `[{Ride, [Heart rate], Heart rate}]`.
  Workouts (`sport ride`): `[Cycling routes private, Both (hr private) routes private, Public routes, Routes off, In a space, a
  plain form with routes private]` → `[[b, [Heart rate], true, "Heart rate and routes"], [c, [], true, "Routes"]]`; every column
  private → a subtitle with `more` ending `routes`.

### 5.17 Sharing (`ShareTextTests`, `ShareComposeTests`, `ShareBoardTests`, `ShareLogTests`, `ShareTriggersTests`; check-sharing **en-GB** with NOW_FRIENDS, check-social-models)

Session `{did PREVIEW_DID, handle alexrivera.bsky.social}`; `pulse = {uri <SPACE>/<did>/app.ethogram.number/p1, space SPACE, value {name 'Resting pulse', visibility public}}`
with `SPACE = at:space/<PREVIEW_DID>/app.ethogram.personal/self`. `<TAGLINE>` below is `AppInfo.tagline`,
`Track anything in your life, alone or with friends.`; `Ethogram` is `AppInfo.name` (every vector that names the app was
recomputed with the placeholder).

- `shareableTracker(Run)` true; `(Mood)` false; `(pulse)` false; `({uri pulse.uri, public})` false; nil and `{value {}}` false.
- Summary with answers `[Water '8 of 8', Stretch 'Done', Mood 'Good', Run '5.9 km', pulse '52 bpm']`, name `Evening check-in`:
  message `"Evening check-in done.\nWater: 8 of 8\nStretch: Done\nRun: 5.9 km"`; nothing of Mood or pulse in the message or card;
  `omitted ["Mood", "Resting pulse"]`; kind log; `embed.uri == link`; card title `Evening check-in · Ethogram`; description starts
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
  link equals `shareURL([kind referral, title Join @alexrivera.bsky.social on Ethogram, subtitle <TAGLINE>, handle], ref)`
  (`/s?kind=referral&title=Join+%40alexrivera.bsky.social+on+Ethogram&subtitle=Track+anything+in+your+life%2C+alone+or+with+friends.&handle=alexrivera.bsky.social&to=%2F&ref=alexrivera.bsky.social`);
  message `I’m tracking my habits and goals on Ethogram, an open app in the Atmosphere where your data stays yours.`;
  embed `inviteCardEmbed(link, handle)`, title `Join @alexrivera.bsky.social on Ethogram`, description
  `<TAGLINE> Your records stay in your own account.`; no handle → `Join on Ethogram` and ref the DID;
  handle `@alex.test` → ref `alex.test`; no session → nil.
- Challenge invite (social fixture, `CH`, value `{Autumn kilometres, 'Most km in October.', number, {reach}, template {km}}`,
  mentions `[{mira, mira.test, avatar}, {did:plc:nohandle, ""}, nil]`, session `{did:plc:alex, alex.test}`):
  message `I started a challenge on Ethogram: “Autumn kilometres”. Come compete for the most km.`; mentions `[{mira, mira.test}]`;
  card title `Autumn kilometres · Ethogram`, description `Most km in October.`, `uri == link`; link ==
  `shareURL([kind challenge, title Autumn kilometres, subtitle Most km in October., handle alex.test, to /profile/did:plc:mira/app.ethogram.challenge/c1], ref alex.test)`;
  `challengeSharePath(CH)` → `/profile/did:plc:mira/app.ethogram.challenge/c1`; no uri → `/friends/groups`; a space URI →
  `/friends/groups`; a legacy `to: "/challenges"` lands in the link as `to=%2Fchallenges`; no `to=%2Fchallenges|%2Finsights` otherwise;
  OG image `ogImageURL([kind challenge, title, subtitle, handle alex.test])`. A bare value `{number, streak}` with no session →
  message contains `“a challenge”` and `the longest streak`, card `Challenge · Ethogram` / `Join this challenge and track together in the Atmosphere.`;
  nothing contains `league`. The legacy `challengeInviteText` equals the new message with `a league` for `a challenge`; the legacy card
  equals the new one when there is a description; `challengeInviteText({})` → `I started a league on Ethogram: “a league”. Come compete for the top spot.`;
  the legacy bare card → `{League · Ethogram, Join this league and track together in the Atmosphere.}`.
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
  `widgetCardEmbed(L)` → `{My progress · Ethogram, <TAGLINE>}`; `widgetCardEmbed(L, Run, 5 km)` → `{Run · Ethogram, 5 km · <TAGLINE>}`;
  `reportSharePayload(B, 1)` card → `{B · Ethogram, 1 chart · <TAGLINE>}`.
- Paths: `recordSharePath(at://did:plc:a/app.ethogram.number/r)` → `/profile/did:plc:a/app.ethogram.number/r`; a space URI → nil;
  `profileSharePath({handle @a.b})` → `/profile/a.b`; `({did did:x})` → `/profile/did:x`; nil → `/`.
- Boards (dashboards fixture, board `Weekly review`): the Run chart's message starts `<heading>: <value>`, its link `to` is
  Run's `/profile/<did>/<nsid>/<rkey>`; Run's chart shareable; Mood's chart nil and not shareable; a chart with no tracker → nil;
  the board's first line `Weekly review:`, contains Run's `chartLine`, nothing of Mood, `omitted [Mood]`, composer privacy
  `Bluesky posts are public, so Mood is left out.`, `subject` the board, `to /profile/alexrivera.bsky.social`, ≤ 300 scalars;
  no board → nil; only Mood's chart → nil; a board in a space → nil. Computed with the tiles' `now` = `NOW_FRIENDS`:
  Run's `chartLine` → `Run: 163.4 km (total, the last 90 days)`; the board's message →
  `"Weekly review:\nRun: 163.4 km (total, the last 90 days)\nWater: 393 glasses (total, the last 90 days)\nReading time: 28h 28m (total, all time)\nStrength volume: 47,287.5 kg (total, the last 90 days)"`;
  the board's card → `{Weekly review · Ethogram, Run, Water, Reading time, Strength volume. <TAGLINE>}`; Run's chart card → `{Run · Ethogram, 163.4 km · <TAGLINE>}`.
- Accountability: `logShareFigure(Run, entries, now)` → `{14.1 of 20 km, this week, false, 0}`; `accountabilityPost(Run, number, f, handle, ref)` →
  message `Run this week: 14.1 of 20 km` (no `163`), card title `Run · Ethogram`, description `14.1 of 20 km this week · Track anything in your life, alone or with friends.`,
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
- `logCardEmbed` computed: `{Run, 5 km}` → `{Run · Ethogram, 5 km · <TAGLINE>}`; goal no name `5 km this week` →
  `{Goal reached: My tracker, 5 km this week · <TAGLINE>}`; record Run → `{Personal record: Run, <TAGLINE> Your records stay in your own account.}`;
  streak 7 → `7-day streak: Run`; streak 7 name only → `Streak: Run`.
- `accountabilityPost(Run, number, streak event, streak 7, handle alex.test, ref @alex.test)` → message `7-day streak on Run.`, link
  `/s?kind=streak&title=Run&handle=alex.test&subtitle=Public+accountability+on+the+AT+Protocol&value=7&unit=days&to=%2F&ref=alex.test`,
  OG `/api/og?kind=streak&title=Run&handle=alex.test&subtitle=Public+accountability+on+the+AT+Protocol&value=7&unit=days`.
  Name `"  "`, time, `1h 30m`, streak 3 → message `1h 30m of    today · 3-day streak`, card title `   · Ethogram`, card description
  `1h 30m · <TAGLINE>`, OG title `My tracker`. The streak post's card → `{7-day streak: Run, <TAGLINE> Your records stay in your own account.}`.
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

- Since `ddecb23` (check-sharing, en-GB, NOW_FRIENDS):
  - `logShareFigure` of a measured Run (the fixture's Run with `m, 3, distance` and every value and the target ×100000): metric
    `{14.10 of 20 km, this week, false, 0}`; a record `valueScaled 10200000` → `10.20 km`; the post `Run this week: 14.10 of 20 km`
    and its link's `value` `14.10 of 20 km this week`; imperial → `8.76 of 12.43 mi`, `6.34 mi`, a mean `<n> mi avg`, no goal
    `<n> mi`, a limit of 0 `<n> days`; pinned mi as the owner on metric → `8.76 of 12.43 mi`; the free-text Run in both systems →
    `14.1 of 20 km`, `10.2 km`, Weight `71.4 kg`.
  - `datasetShareLine(strength, lastDay)` → the names as before; columns off your profile beside a public naming column → the
    same; no naming column → `Row 1, Row 2`; `[]` → `""`; the naming column unlisted or private → `<n> rows` (and the summary's
    message `Strength: <n> rows`, no exercise name in the post, link or OG image); one row private → `1 row`; a naming column made
    public after its rows were written (the names in the parts) → `Row 1, Row 2, …`.
  - Workouts (metric): one run `TEN` → `Ran 10.2 km in 52:10`; `TEN, FIVE` → `Ran 15.2 km across 2 runs`; FIVE without distance →
    `Ran 10.2 km across 2 runs`; no distance → `1 run`; no moving time → `Ran 10.2 km`; a swim (1500000, 1680) → `Swam 1,500 m in
    28:00`; a ride (24300000, 3600) → `Rode 24.3 km in 1:00:00`; sport `kayak` → `10.2 km · 52:10 · 5:07 /km` and
    `15.2 km across 2 workouts`; imperial run → `Ran 6.34 mi in 52:10`. Moving unlisted, or private in the part → `Ran 10.2 km`;
    distance unlisted or private → `2 runs` / `1 run`; in a space → `2 runs`; distance made public after (in the parts) → `2 runs`;
    the summary with moving private → `Evening check-in done.\nRunning: Ran 15.2 km across 2 runs`, no `52:10`, `148` or `bpm`
    anywhere.
  - `chartHeldBack`: every fixture chart → false; a Strength chart of a column `unlisted` or `private` → true (and
    `chartSharePayload` nil), a total over it → true, a public column or a row count → false; a rate or a goal line whose goal reads
    such a column → true, the same line without `showGoal` → false; a goal over a public column → false; a column a part holds →
    true, a total reading it → true, a column no part holds → false. `boardSharePayload` with Strength held → `omitted [Mood,
    Strength]`.
  - Routes: one public routed answer (with Water) → `route=` on both `ogImageUrl` and `link` equal to `ogRouteParam(stored)`
    (at most 600 characters), `color=brick`, message `Evening check-in done.\nWater: 8 of 8\nRunning: Ran 10.2 km in 52:10`
    (no polyline in the words or the embed); private routes, in a space, off your profile, or two routed answers → no `route=` or
    `color=` and no polyline anywhere; a summary with no route reads exactly as before.
  - `challengeInvitePayload` imperial (check-social-models) → `… Come compete for the most mi.`

- Since `7ad3c23`, a total counting from its start (P9.3; computed, scratch Node 22, TZ London, check-sharing's fixture at
  NOW_FRIENDS, the group "shareLog: a weekly summed goal posts its week, never the all-time total", line 291; Run with its
  goal's `scope` and `period` removed, reach sum 200 at scale 1, `createdAt 2026-07-20T08:00:00.000Z`; a `startDate` is
  `dates.dayStamp(day)`, noon UTC). en-GB, then en-US:
  - No `countFrom`, or `countFrom 'all'` → `{163.4 of 20 km, "", true, 0}`, post `Run so far: 163.4 of 20 km`.
  - `countFrom start`, `startDate` 2026-10-12 → `{14.1 of 20 km, since 12 Oct, false, 0}`; post
    `Run since 12 Oct: 14.1 of 20 km`; link `value` `14.1 of 20 km since 12 Oct`; card description
    `14.1 of 20 km since 12 Oct · Track anything in your life, alone or with friends.`. en-US `since Oct 12`, post
    `Run since Oct 12: 14.1 of 20 km`.
  - `startDate` 2026-01-01 → `163.4 of 20 km`, `since 1 Jan` (en-US `since Jan 1`); 2025-12-01 → `since 1 Dec 2025`
    (`since Dec 1, 2025`); no `startDate` → the `createdAt` day, `since 20 Jul` (`since Jul 20`); a `startDate` written at
    local midnight (`new Date(2026, 9, 12).toISOString()`) → `since 12 Oct`; today → `0 of 20 km`, `since 18 Oct`;
    tomorrow → `0 of 20 km`, `since 19 Oct`; a target of 0 → `14.1 km`, `since 12 Oct`.
  - A window wins (`countFrom start` kept): `scope current`, `period week` → `14.1 of 20 km`, `this week`; `period month`
    → `47.6 of 20 km`, `this month`; `period 'year'`, not one of the lexicon's four → `163.4 of 20 km` (every entry), period
    `""`, total true, post `Run so far: 163.4 of 20 km`.
  - A mean (`countFrom start`, `startDate` 2026-10-12, no scope) → `7.104 km avg` (every entry: a mean counts from no
    start), period `""`, total false, post `Logged Run: 7.104 km avg`; with `scope current`, `period week` →
    `7.05 km avg`, `this week`, post `Run this week: 7.05 km avg`.
  - Measured (`m, 3, distance`, every value and the target ×100000) → metric `14.10 of 20 km`, imperial `8.76 of 12.43 mi`,
    both `since 12 Oct`.
  - Books (`{number, value, books, 0}`, `createdAt 2025-06-01T09:00:00.000Z`, goal `{reach sum 24, countFrom start,
    startDate 2026-01-01, deadline 2026-12-31}`, rows 2025-12-20 3, 2026-02-10 2, 2026-06-01 4, 2026-10-17 1)
    → `{7 of 24 books, since 1 Jan}`, post `Books since 1 Jan: 7 of 24 books` (en-US `since Jan 1`); without its `startDate`
    → `10 of 24 books`, `since 1 Jun 2025` (en-US `since Jun 1, 2025`).
  - A `startDate` no valid write makes (2.19): a noon stamp on `2026-13-45` → `0 of 20 km` (every row's date sorts before
    it), period `since ` with no day, post `Run since : 0 of 20 km`, the port the same; a noon stamp on `2026-02-30` →
    `163.4 of 20 km`, `since 2 Mar` (en-US `since Mar 2`) in both; the instant `2026-02-30T00:00:00.000Z` → the JS
    `since 2 Mar`, Swift's `stampDay` `''` and so the `createdAt` day, `since 20 Jul` (`since Jul 20`), the figure
    `163.4 of 20 km` either way (Run's first row is 23 Aug).
  - A `startDate` that is a number or a form 01's `JSDate` refuses (2.19; computed, Node 22, the session's
    `k3fold/f06/share5.mjs` over the same fixture): `5` or `'5'` → the JS `163.4 of 20 km`, `since 1 May 2001` (en-US
    `since May 1, 2001`); `'2026-10'` → `47.6 of 20 km`, `since 1 Oct` (`since Oct 1`); `'2026/10/18'` → `0 of 20 km`,
    `since 18 Oct` (`since Oct 18`). Swift's `stampDay` gives `''` for each, so each reads the `createdAt` day:
    `163.4 of 20 km`, `since 20 Jul`, post `Run since 20 Jul: 163.4 of 20 km` (en-US `since Jul 20`,
    `Run since Jul 20: 163.4 of 20 km`).
  - The goal's post (`accountabilityPost` with `event: 'goal'` over the same figure; computed, scratch Node 22,
    `reconcile/r06/goalpost.mjs`): `startDate` 2026-10-12 → post `Hit my goal on Run since 12 Oct: 14.1 of 20 km.`
    (en-US `Hit my goal on Run since Oct 12: 14.1 of 20 km.`), link `value` `14.1 of 20 km since 12 Oct`, card title
    `Goal reached: Run`, description `14.1 of 20 km since 12 Oct · Track anything in your life, alone or with friends.`;
    2025-12-01 → `Hit my goal on Run since 1 Dec 2025: 163.4 of 20 km.` (`since Dec 1, 2025`); no `countFrom` →
    `Hit my goal on Run: 163.4 of 20 km.` (`total` true, and a goal's post never says "so far"); the window wins →
    `Hit my goal on Run this week: 14.1 of 20 km.`; a target of 0 → `Hit my goal on Run since 12 Oct: 14.1 km.`; a
    record (`valueScaled` 102, `event: 'record'`) → `New best on Run: 10.2 km.`, card `Personal record: Run`,
    `10.2 km · Track anything in your life, alone or with friends.` (no period).
  - 02 §5.15's goal trigger, the same words (computed, the same script; the clock `2026-12-17T12:00:00Z`; each
    tracker `number`, `value`, scale 0, no unit, reach sum 3): Pages (`countFrom start`, `startDate
    2026-12-01T12:00:00.000Z`; rows 20 Nov 5, 2 Dec 1, 3 Dec 2) → `{3 of 3, since 1 Dec, false, 0}`, post `Hit my goal
    on Pages since 1 Dec: 3 of 3.` (en-US `Hit my goal on Pages since Dec 1: 3 of 3.`), description `3 of 3 since
    1 Dec · Track anything in your life, alone or with friends.`; its `startDate` moved to `2026-12-05T12:00:00.000Z`, with
    4 Dec 1, 6 Dec 1 and 7 Dec 2 → `Hit my goal on Pages since 5 Dec: 3 of 3.` (`since Dec 5`); Steps (no
    `countFrom`, `startDate 2026-12-01T12:00:00.000Z`, `deadline 2026-12-31T12:00:00.000Z`; 20 Nov 5) → `{5 of 3,
    "", true, 0}`, `Hit my goal on Steps: 5 of 3.`; Laps (`countFrom start`, no `startDate`, `createdAt
    2026-12-17T09:00:00.000Z`; 16 Dec 5, 17 Dec 3) → `Hit my goal on Laps since 17 Dec: 3 of 3.` (`since Dec 17`).

### 5.18 Permalinks (`PermalinksTests`; check-tracker-models, check-shell, check-friends, computed)

`run.uri = at://did:plc:test/app.ethogram.number/run`; `uris[2] = at:space/did:plc:auth/app.ethogram.space.group/3kx/did:plc:me/app.ethogram.time/3ky`.

- `recordPath(forUri: run.uri)` → `/profile/did:plc:test/app.ethogram.number/run`; `(uris[2])` →
  `/space/did:plc:auth/app.ethogram.space.group/3kx/did:plc:me/app.ethogram.time/3ky`;
  `recordUri(did:plc:me, time NSID, 3ky, {did:plc:auth, app.ethogram.space.group, 3kx})` → `uris[2]`. Computed: with suffix
  `edit/goal` → `…/run/edit/goal`; empty suffix → no trailing part; a bare space URI → nil; `recordUri(did:a, n, r)` → `at://did:a/n/r`;
  with space `{did:b, t, k}` → `at:space/did:b/t/k/did:a/n/r`.
- `parseRecordRoute`:

| Path | Result |
|---|---|
| `/profile/did:plc:me` | `.profile(did:plc:me, nil)` |
| `/profile/alice.bsky.social/activity` | `.profile(alice.bsky.social, "activity")` |
| `/profile/did:plc:me/nsid` | `.profile(did:plc:me, nil)` |
| `/profile/did:plc:me/app.ethogram.number/run` | `.record(did:plc:me, number NSID, run, nil, nil)` |
| `…/run/history` | `.record(…, suffix "history")` |
| `/profile/did:plc:me/app.ethogram.list/x/log` | `.record(…, list NSID, x, nil, "log")` |
| `…/number/run/edit/goal` | `.recordEdit(did:plc:me, number NSID, run, nil, "goal")` |
| `/space/did:plc:auth/t/3kx/did:plc:me/app.ethogram.time/3ky/edit/categories` | `.recordEdit(did:plc:me, time NSID, 3ky, {did:plc:auth, t, 3kx}, "categories")` |
| `/space/a%3Ab/t/k/d/n/r/log` | `.record(d, n, r, {a:b, t, k}, "log")` |
| `/space/did:plc:auth/t/3kx/did:plc:me/app.ethogram.time` | nil |
| `/profile/edit`, `/trackers`, `""`, nil | nil |
| `/profile/a%40b/trackers` | `.profile(a@b, "trackers")` |
| `/profile/did:plc:me/followers/` | `.profile(did:plc:me, "followers")` |
| `//profile//did:plc:me//` | `.profile(did:plc:me, nil)` |
| `/profile/did:plc:me/app.ethogram.number/run/weird` | `.record(…, suffix "weird")` |
| `/profile/did:plc:me/app.ethogram.number/run/edit` | `.recordEdit(…, section nil)` |
| `/space/a/t/k/d/n/r/history` | `.record(d, n, r, {a, t, k}, "history")` |
| `/space/a/t/k/d/n/r/edit` | `.recordEdit(d, n, r, {a, t, k}, nil)` |
| `/profile` | nil |
| `/profile/did:x/Trackers` | `.profile(did:x, nil)` (tabs are case-sensitive) |
| `/profile/Edit`, `/profile/EDIT/`, `/profile/%45dit`, `/profile/%65dit` | nil (your profile's editor in any case) |
| `/profile/edit/followers` | nil (the actor test comes first) |
| `/profile/%E0%A4%A`, `/profile/%E0%A4%A/app.ethogram.number/r1`, `…/r1/edit` | nil (malformed escape, no throw) |
| `/space/%E0%A4%A/app.ethogram.personal/self/did:plc:me/app.ethogram.number/r2` | nil |
| `/space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/r2/%E0%A4%A` | nil (a malformed suffix too) |
| `/profile/did:plc:me/app.ethogram.number/r%E0%A4%A` | `.record(did:plc:me, number NSID, "r%E0%A4%A", nil, nil)` (the rkey is not decoded) |

- `splitAtUri(run.uri)` → `{did:plc:test, number NSID, run, nil}`; `(uris[2])` → `{did:plc:me, time NSID, 3ky, {did:plc:auth, app.ethogram.space.group, 3kx}}`;
  `not-a-uri`, `""`, nil, `at://did:plc:x/only-two` → nil.
- `composer(forCollection:)` for `[dataset, time, game, list, number, project, "x"]` → `[formComposer, timeEntry, scorecard, logComposer, nil, nil, nil]`.
- `isFlowPath` true: `/check-in/evening`, `/check-in/evening/`, `/check-in/evening/done`, `/check-ins/morning`, `/check-ins/new`,
  `/trackers/new`, `/trackers/new/`, `/trackers/new/goal`, `/trackers/new/2`, `/profile/edit`, `/friends/groups/new`,
  `/friends/groups/new-group`, `/profile/<did>/app.ethogram.number/run/edit`, `…/edit/goal`,
  `/space/did:plc:auth/t/3kx/did:plc:me/app.ethogram.time/3ky/edit`. False: `/check-in/evening/other`, `/check-in`, `/check-ins`,
  `/trackers`, `/trackers/board`, `/`, `/friends`, `/profile`, `/profile/<did>/app.ethogram.number/run`,
  `/profile/<did>/app.ethogram.list/x/log`, `/quick-log`, `/compose`, `/settings`, nil. `firstRun: true` on `/` and `/friends` → true;
  `busy: true` on `/friends/groups` → true; `/friends/groups` alone → false.
  Also true: `/profile/edit/`, `//profile/edit`, `/profile/Edit`, `/profile/EDIT/`, `/profile/%45dit`, `/profile/%65DIT`.
  Also false: `/profile/edit/followers` (a profile tab, not the editor), `/profile/did:plc:me/edit`, `/profile/%E0%A4%A`,
  `/profile/%E0%A4%A/app.ethogram.number/r1/edit` (a malformed actor parses as no record, so not its settings either).

### 5.19 Referrals and profile (`ReferralsTests`, `EffectiveProfileTests`; check-referrals)

- `referralSteps()` → `[(1, recruiter, Friend), (3, evangelist, Advocate), (10, ambassador, Ambassador), (25, nil, Champion)]`;
  `stepWords` → `["Recruiter badge · Friend rank", "Evangelist badge · Advocate rank", "Ambassador badge and rank", "Champion rank"]`.
- `badgeThreshold` for each referral badge: `> 0`, the test passes at it and fails one below; never → nil; a throwing test → nil; nil → nil.
- The steps' tiers equal `REFERRAL_TIERS`; for `n` in `[0, 1, 2, 3, 9, 10, 24, 25, 99]` the last reached tier equals `referralTier(n)`.
- `nextStep(0)` → `One person for the Recruiter badge`; `(1)` → `2 more for the Evangelist badge`; `(2)` → `1 more for the Evangelist badge`;
  `(3)` → `7 more for the Ambassador badge`; `(10)` → `15 more for the Champion rank`; `(25)` → nil; `(-4).at` → 1; `(2.7).left` → 1.
- `countWords({4, dark})` → not known, no figure, line contains `comes online soon`; `{live, loading}` → `{false, "", "", ""}`;
  `{0, unknown, offline}` → line contains `offline`; `{0, unknown}` → `may still be coming online`; `{0, live}` → known, `Nobody yet.`;
  `{3, unknown}` → `{true, 3, people, ""}`; `{1, live}` noun `person`; `{1200, live}` figure `1,200` (en-US and en-GB;
  computed: `de_DE` → `1.200`, `{1234567, live}` en-US → `1,234,567`); no reading repeats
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
   **Settled by 00** (§3.16, §5): 03's struct is `EngagementCounts`; 03's
   and 04's placeholders and 13's namespace are 06's `FeedItem`;
   `ChallengeReadings` and `EffectiveProfile.resolve` as here. 00 §5 also
   renamed three of this file's types for the app's views (C-25):
   `FeedCardModel`, `TileQuoteModel`, `ChallengeNoteInput`.
2. **`shareBoard.js` is listed twice** (12-screens `Boards/ShareBoard.swift`,
   this spec `Util/Social/Share/ShareBoard.swift`). Keep one file; this spec
   proposes the Share folder because it depends on `ShareText` and `RichText`,
   and it takes 12's `Dashboard` helper as a parameter. **Settled by 00 §4:**
   one file, `Util/Social/Share/ShareBoard.swift` (06), with 12's listed as
   superseded; `Dashboard` is 05's namespace, so `ShareBoard` is static
   functions taking `board:`, `widgets:`, `now:`, `cal:` and `locale:` (00
   §5), plus `viewer:` (3.10).
3. **Lone surrogates.** `utf16Prefix` drops a high surrogate a JS cut would keep
   (`words`, `snippet`, `externalEmbed`, `logPostText`'s 140-unit note,
   `whoOf`'s 18-unit DID). The JS output would carry an unpaired surrogate into
   the UI or a record; Swift cannot. Confirm the drop (vs. keeping the whole
   pair, which would exceed the JS length by one unit). **Settled by C-60:**
   drop it. K1.1 built it so (`JSText.utf16Prefix`, 5.1's `a😀b` row).
4. **`parseRecordRoute` on malformed escapes: closed.** The web now returns
   null too (it no longer throws `URIError` before the app has drawn), so the
   Swift nil is exact, and the router's "not found" is the web's (2.22).
5. **Universal Links.** Share links point at the web origin (`/s?…&to=…&ref=…`).
   For an iOS user who has the app, `apple-app-site-association` on the web
   host must claim `/s`, `/profile/*` and `/space/*`, and the app must read
   `ref` before routing. That is a deploy step on the web host (Vercel),
   outside TrackerKit; flagged for the app spec (23). A `/s` link is routed
   where `/s` itself would send it (`AppLinks.shareDestination`, 2.21: same
   origin only, the OAuth callback params dropped), which 11 §1.3's handler
   must call before `RouteParser`.
6. **`AppConfig.webAppURL` (once `webAppOrigin`) is required for sharing.** With no origin the JS
   produces relative links (useless outside the web app). The iOS app must
   ship a configured origin; when it is empty, `ShareCompose.composeBlocker`
   should arguably refuse with a new kind. The JS has no such case; this spec
   does not add one. Owner decision. **Settled by C-35:** an empty origin is
   a configuration error: a DEBUG assertion, the Release "Check web origin"
   build step on `TRACKER_WEB_APP_URL`, and the share and invite actions
   hidden if it is still empty at runtime. No new blocker kind and no new
   copy. The origin is `AppConfig.webAppURL` (fact 17).
7. **`buildFeed` iteration order**: it walks `Object.entries(entriesByTracker)`;
   Swift dictionaries are unordered, so the port walks `trackers` order. This
   only changes order among items with identical `createdAt` strings. Accept.
   **Settled by C-19:** the `trackers` walk, and `jsLocaleCompare` (not `<`)
   for its `createdAt` and `date` sorts (2.0.4).
8. **Locale.** The JS formats most dates and numbers in the device locale
   (`undefined`), but some words are English-only (2.0.3).
   `referrals.countWords` was pinned to en-GB and now follows the device
   locale too. The port keeps exactly this mix; any localization of the
   English-only tables is a product decision, not a port task.
9. **`dayAfter('2026-13-01')` rolls to `2027-01-02`**, `trackerTile` writes "of 1 steps",
   `boardRows` gives every non-zero row a 0 bar on an `asc` board led by a
   0 that was read. All are JS behaviours the port reproduces;
   listed so nobody "fixes" one without the web.
10. **Foundation Models and App Intents** (22, 21) that compose or speak social
    text must call these functions (`ShareText` payload builders,
    `ShareCompose.composeBlocker`, `Engagement.canEngage`, `FeedItem.mine`'s
    privacy filter) instead of formatting their own; a generated post about a
    tracker in a space or off the profile must be refused by the same gates.
    **Settled by C-61**, which adds 02's `LeakRule` and 25's
    `HealthGate.mayLeaveDevice` to the list.
11. **Two taglines in the share cards.** Settled 2026-12-26: `shareBoard.js`
    reads `APP_TAGLINE` as every card does, and `ShareBoard.tagline` is gone.
12. **A form bound to a column no longer counts rows** (since `ddecb23`,
    2.8 `countsEntries`): a dataset challenge whose goal names a `field` or
    `rollup` reads that column ("Reach 5,000.5 kcal", "Get down to 140
    bpm"), never "Reach 12 rows". A challenge made before the change reads
    differently on both platforms at once; nothing stored changes. Listed so
    the Swift port does not keep the old row count as a compatibility path.
    The one place the web still counts rows for such a goal is the owner's
    edit (2.24 `targetField`, `targetToStored`): a free-text column or total
    edits as `{ count, …, rows }` and a typed figure is truncated, while
    every reading above shows the column's figure. Port that as the JS does;
    I-64 asks the owner whether the web should change it.
13. **The workout paths take 09's names.** 09 specifies
    `route.js` as `WorkoutRoute` (`Util/Workouts/WorkoutRoute.swift`:
    `coarseRoute(_:maxPoints:precision:maxChars:)`, `decodePolyline`,
    `storedRoute`, `projectRoute`), so `coarseRoute` in 2.21 is
    `WorkoutRoute.coarseRoute`. `workout.js` is now 09's `Workout`
    (`Util/Workouts/Workout.swift`, 09 §3.6): `isWorkout`, `sportOf`,
    `storedSportOf`, `countWords(_:_:)`, `rowFigure`, `rowReading`,
    `routeLabel(_:day:distance:)`, `isMovingField`, `Sport`'s `noun`,
    `plural` and `past`, and `Workout.fallback`. Under C-183 each takes
    a `WorkoutSubject` or a `TrackerRef?`, and every words function takes a
    `Sport` resolved once (`sportEntry(of:)`). The call sites in 2.2, 2.3,
    2.5, 2.8, 2.16 and 2.23 take those names with no change of behaviour.
    Which holder each call passes is in 3.4 (a feed item's
    `holderRecord`), 3.5 (a profile row's record), 3.6 (a tracker, or
    `WorkoutSubject(jsObject:)` on a bare template), 3.7 (the template) and
    2.16 (the tracker). 09 §3.6 first wrote a feed item's subject
    `WorkoutSubject(holder: value)`. That drops the holder's `uri`, which
    07 reads to know the owner, so the owner's pin would be lost on their
    own AppView items. Both files now use `WorkoutSubject(item.holderRecord)`
    (the JS `itemTracker(item)` keeps `uri: trackerUri || uri`; settled by
    the fold).
14. **The OG card's route is drawn only by the web.** `api/og.js` decodes
    `route` and draws it (2.21); the iOS app only sends the parameter. A
    native share sheet that wanted its own card image would need that
    drawing ported, which is not planned (I-63).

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

## Update log (2026-11-22: web 80b1978 → 71efad6)

Every module in this file's scope, and every `Util/` file 00 §4.1 gives 06,
was diffed against `80b1978` (`git diff 80b1978 HEAD -- src/utils api
src/constants`, then each file read at HEAD). Ten modules changed in ways the
port must follow; the rest are listed at the end. The vectors below were
recomputed by importing the modules at HEAD under Node 22.23.5 with
`TZ=Europe/London`, once in the default `en-US` locale and once with
`LC_ALL=en_GB.UTF-8` (identical results), `referrals.js` bundled with esbuild
as `check-referrals` does, and `api/share.js`'s handler called with `Request`
objects. Scratch harness only; nothing in the repo but this file was edited.

### Sections changed

- **Header, "This spec builds on".** Reads `constants/app.js`,
  `utils/ownRecords.js`, `utils/homeModel.js#daysFmt`, `api/og.js` and
  `api/share.js`; depends on 01's `AppInfo` and 05's `OwnRecordsState`.
- **Section 0.** Fact 7: a signed-out viewer passes nothing, and an unknown
  follow list says why it waits (`engagement.js#canEngage`,
  `friendsFeed.js#cardGate`). Fact 8: the `known` / `unliked` rule
  (`likeCountWithLocal`). Fact 13: the app name is `AppInfo.name`, the
  tagline `AppInfo.tagline`, with `shareBoard.js`'s literal as the exception
  (`constants/app.js`, `shareText.js`, `shareBoard.js`).
- **Section 1.** New signatures for `cardLikes`, `cardFigures`, `cardGate`,
  `likeCountWithLocal`, `leaveModel` and the four `shareBoard.js` functions;
  `rowSubtitle` → `rowLine`; `needsViewerEdge`, `FOLLOWS_UNKNOWN`,
  `FOLLOW_WAITS` added; `LOCK` has six strings; `APP_NAME` is a re-export;
  `api/share.js`'s landing rule named.
- **2.0.2.** `referrals.countWords` is no longer pinned to en-GB
  (`c.toLocaleString()`).
- **2.3 `friendsFeed.js`.** `cardLikes` and `cardFigures` take the store's
  word on your likes (`known` / `likesKnown`, `unliked`); a loaded thread's
  `liked` presses the lead; `cardGate` refuses with no sentence when signed
  out (before the space test) and, while `own` is not `known`, says
  `FOLLOWS_UNKNOWN[own]` for a `followers` / `mutuals` gate that would refuse
  for want of your follow.
- **2.8 `groups.js`.** `rowSubtitle(v, now)` → `rowLine(v, now)` →
  `{ rule, when, words }`. `gapWords`' rank-1 fallback is
  `Level with ${ordinal(next.rank)}` (was the literal `Level with 2nd`), so a
  1st everyone shares reads `Level with 1st`. Added: who passes `fmt` and
  `unit` on a days board (`homeModel.js#daysFmt` through 05's `rankLine`,
  `screens/home/HomeChallenge.jsx`; `screens/challenge/Challenge.jsx`).
- **2.10 `engagement.js`.** `canEngage` with no viewer is `false` for every
  mode (was `mode === 'everyone'`); `needsViewerEdge`, `FOLLOWS_UNKNOWN`,
  `FOLLOW_WAITS` (verbatim); `likeCountWithLocal`'s `{ known, unliked }`.
- **2.14 `referrals.js`.** `countWords`' figure in the device locale.
- **2.16 `shareText.js`.** `APP_NAME` and `TAGLINE` from `constants/app.js`;
  every string that said `tracker` as the app's name now reads
  `${APP_NAME}` (`Ethogram`), and the tagline is `APP_TAGLINE`.
- **2.18 `shareBoard.js`.** `now` threaded to every `widgetTile` call; its
  own `TAGLINE` literal kept as the web has it (section 6 item 11).
- **2.21 `og.js`, `api/og.js`, `api/share.js`.** `hue` dropped; what the card
  (P7.2's look: labels per kind, clamps, the handle rule, the plain app card)
  and the `/s` page (title, `og:*`, `Continue to Ethogram`) do with the
  parameters, as reference; the `/s` landing rule (same origin only, leading
  slashes collapsed, `session`, `did`, `signin`, `error` dropped, `ref` set)
  as `AppLinks.shareDestination(query:)`, with the iOS universal-link order
  (03 sign-in, 11 §1.3 routing, D-22 public pages).
- **2.22 `permalinks.js`.** `decodeSeg`: a malformed escape now returns nil in
  the JS too (the old "only deviation" is gone); the editor test is
  case-insensitive on the decoded actor in both `parseRecordRoute` and
  `isFlowPath`; `isFlowPath`'s only web caller is the update gate (not
  ported); 11's `publicPageOf` builds on this parse (cross-reference, not
  specified here).
- **2.24 `challengeEdit.js`.** `LOCK.laterUnknown` (the end's lock and its
  error while who joined is unknown); `leaveModel`'s `participations`,
  `nameOf`, `also`, `note` (D-3).
- **2.27 `spacesView.js`.** `remoteSpaceWhy('signedout')` and who names it;
  the not-encrypted sentence is `SpaceCopy.notEncrypted` with D-8's words,
  never worded here.
- **3.1, 3.2.** `JSLocaleNumber.enGB` removed (no caller); `RowLine`,
  `shareDestination` listed.
- **3.4, 3.6 to 3.10.** `ThreadReading.liked`; the new `cardLikes`,
  `cardFigures`, `cardGate` parameters; `EditLock.laterUnknown`;
  `LeaveModel.also` / `note` and `leaveModel(participations:nameOf:locale:)`;
  `Groups.RowLine` / `rowLine`; `RemoteSpaceReason.signedOut = "signedout"`;
  `Engagement.needsViewerEdge`, `followsUnknown`, `followWaits` and
  `likeCountWithLocal(…known:unliked:)`; `Referrals.countWords` /
  `invitesModel` take `locale`; `ShareText.appName` / `tagline` read
  `AppInfo`; `ShareBoard.tagline`; `AppLinks.shareDestination(query:)`.
- **Section 4.** 05 `OwnRecordsState` and 01 `AppInfo` as dependencies;
  `rowLine(…).words` for the App Intents; 11 calls `shareDestination`.
- **Section 5.** Recomputed: 5.1 (`enGB` row removed), 5.3 (17
  `shareDestination` rows and the `/s` meta, from `api/share.js`), 5.4 (the
  signed-out list is now all false; `needsViewerEdge`, the two tables, six
  `known: false` like counts), 5.8 (`cardLikes` / `cardFigures` with the
  store not yet read, the thread's `liked`, ten `own` gate rows, the
  signed-out gate for six modes), 5.13 (`rowLine`, `Level with 1st` for two
  and three at 1st, the shared 1st ahead of 3rd, a progress board, days
  boards), 5.14 (`laterUnknown` on November and Autumn, the earlier end's
  message, `leaveModel`'s `also` / `note` in seven cases, 1,500 entries),
  5.16 (nine reasons, the `signedout` line), 5.17 (every string with the app
  name or the tagline, the board's and chart's cards at `NOW_FRIENDS`), 5.18
  (eleven new `parseRecordRoute` rows, ten new `isFlowPath` rows; every
  existing row re-run and unchanged), 5.19 (`countWords` in de-DE).
- **Section 6.** Item 4 closed (the web returns null too); item 5 points at
  `shareDestination`; item 8 drops the en-GB pin; item 11 added (the two
  taglines).

### Checked and unchanged

- No diff since `80b1978`: `feed.js`, `feedItem.js`, `friendsBluesky.js`,
  `friendsGroups.js`, `friendsOccurrences.js`, `friendsProfile.js`,
  `groupsNotes.js`, `spacesCreate.js`, `challenge.js`, `challengeView.js`,
  `moderation.js`, `notifications.js`, `profile.js`, `richtext.js`,
  `shareCompose.js`, `shareLog.js`, `shareTriggers.js`, `appLink.js`, and the
  read-for-semantics modules `format.js`, `scale.js`, `labels.js`,
  `spaceUri.js`, `dates.js`, `dataset.js`, `services/postService.js`.
- Comments only: `og.js` (`ogImageUrl` and `shareUrl` unchanged; 5.3's three
  link rows re-run), `duration.js`, `trackerDraft.js`,
  `services/referralService.js` (`REFERRAL_TIERS` and `referralPerks` as
  before; D-23 already matched 2.14).
- Changed outside this scope, nothing leaking in: `dashboard.js` (a heatmap
  tile's alt words; `widgetTile` already took `now`), `leveling.js` (`now`
  for streak reads), `youSettings.js` (`engagementAppliedWords`, 05's;
  `badgeLook` unchanged).
- Export lists diffed for the ten changed modules: the only added or removed
  names are `needsViewerEdge`, `FOLLOWS_UNKNOWN`, `FOLLOW_WAITS`, `rowLine`
  (for `rowSubtitle`) and `APP_NAME` (now a re-export).
- Benches at HEAD, all passing: `check-social-models` 355,
  `check-groups` 39, `check-friends` 55, `check-sharing` 26,
  `check-referrals` 21, `check-moderation` 29, `check-spaces` 58.
- The engagement truth table of 2.10 (viewer signed in) re-run: all 49
  cells as before.

### Not verified

- The Swift sketches were not compiled: there is no Swift toolchain in this
  container. The additions are plain (a defaulted stored property, an enum
  case with a raw value, static computed properties, new defaulted
  parameters).
- `api/og.js` was read, not run (it renders through `@vercel/og`); 2.21's
  card rules are quoted from its source.
- `shareDestination`'s Swift recipe (backslash replacement,
  `URL(string:relativeTo:)` with `standardized`) is reasoned from the WHATWG
  and RFC 3986 rules, not run; the 5.3 rows are the JS answers it must give.

## Update log (2026-12-16: web 71efad6 → ddecb23)

Every module in this file's scope was diffed against `71efad6`
(`git diff 71efad6 ddecb23 -- src/utils api docs/OG.md
src/services/feedService.js src/constants`), then each changed file was read
at `ddecb23` with `git show`. Fourteen modules changed (`challenge.js`,
`challengeEdit.js`, `challengeView.js`, `feed.js`, `feedItem.js`,
`friendsFeed.js`, `friendsGroups.js`, `friendsProfile.js`, `groups.js`,
`og.js`, `shareBoard.js`, `shareLog.js`, `shareText.js`, `spacesView.js`),
plus `api/og.js`, `api/share.js`, `docs/OG.md` and `feedService.js`'s
`enrichEntries`. Phase 8 reaches this file four ways: measured figures (07),
private columns and routes (08), workouts and routes (`workout.js`,
`route.js`; their spec, 09, was not written when this update was made, so
they were cited by JS name; 09 has since specified `route.js`, see the
verification paragraph below)
and a challenge that stops counting. The files in scope are identical at
`ddecb23` and at the working tree's HEAD. Vectors are either asserted by the
check scripts at HEAD (named with each row) or computed by importing the
modules under Node 22.23.5 with `TZ=Europe/London`, en-US unless a row says
en-GB (scratch harness only, outside the repo). Nothing in the repo but this
file was edited.

| Section | Change | Web source at HEAD |
|---|---|---|
| Header | "Read since `ddecb23`" list; builds on 07 (`Units`, `UnitsViewer`, `FigureHolder`, `FigureOpts`, `FieldRef`, `Figures`, `FigureHelpers`), 08 (`FieldPrivacy`, `ColumnRef`, `RollupRef`, `Reading`, `ChallengeCountProblem`, `RouteValue`, `RouteVisibility`), 09 by JS name, and the new 04, 05 and 03 names | `utils/units.js`, `figures.js`, `figureHelpers.js`, `fieldPrivacy.js`, `workout.js`, `route.js`, `dates.js#routeDayWords`, `format.js#namesWords`, `dataset.js#namingField`, `trackerGlyph.js#colorIdOf`, `docs/OG.md` |
| 0 | Fact 16 notes C-31's override for the viewer; new facts 18 (a broadcast surface prints only what is public), 19 (measured figures read through the template, `viewer:` with no default), 20 (a stopped challenge has no figure), 21 (a workout reads in its sport's words) | as below |
| 1 | Inventories of the fourteen modules: new exports `broadcastItemFields`, `routeDayWords` (re-export), `cardRoute`, `challengeMeasured`, `challengeUnit` (was the private `unitOf`), `metricTarget`, `challengeStoppedWords`, `readingFormat`, `formsWithPrivateColumns`, `namesWords` (re-export), `datasetShareLine`, `chartHeldBack`, `ogRouteParam`; new parameters on `heroReading`, `readingText`, `valueFormatter`, `personalWords`, `rowWords`; `TEMPLATE_KEYS` 10, `DISCOVER_KINDS` 11 | each module |
| 2.0.2 | Locale figures at or past 1e21 expand in full (`toLocaleString`, never `toFixed`'s `1e+21`) | `groups.js#fmtFor`, `figures.js` through `toLocaleString` |
| 2.1 | `buildFeed` items carry `dimension` and `unitOverride` from a measured, unconnected tracker | `feed.js` |
| 2.2 | `broadcastItemFields`, `shownFields`, `workoutItemFigure`; workout and measured rows of `feedEntryText` and `feedDetailText`; `measureKeys`, `routeKey`; `feedItemFromRecords` and `myFeedItems` keys | `feedItem.js`; `services/feedService.js#enrichEntries` |
| 2.3 | `itemReading` measured; `itemNote` workout and its holder; `rowWords` holder and `fieldOnBroadcast`; `cardRoute` and `CardWords.route`; `decorateOwnItem` fills `dimension`, `unitOverride`, `entryMode`, `sport` | `friendsFeed.js` |
| 2.5 | `weekTile` workout (`workoutTile`) and measured; `kindWords` `A workout`; `goalPhrase` measured; `DISCOVER_KINDS` 11 with `mode`; `matchesKind` by mode | `friendsProfile.js` |
| 2.6 | `challengeFigure` measured; a stopped status → null | `friendsGroups.js` |
| 2.8 | New block "What a challenge measures" (`measure`, `daysClean`, `challengeMeasured`, `boundColumn`, `countsEntries` changed, `movingGoal`, `workoutSport`, `challengeUnit`); `fmtFor`, `targetWords`, `whatWords`, `gapWords` (a measured gap subtracts what each figure reads, so a 2 °C gap is 3.6 °F), `standingFor` steps 0, 5 and 6, `boardSelfValue`, `boardValue`, `boardNote`, `togetherWords`, `qualifyWords`, `boardScope`, `metricOf`, `winOptions`, `metricTarget`, `goalForWin`, `scratchTemplate`, `emptyDraft` | `groups.js` |
| 2.16 | `challengeInvitePayload`'s unit is `figureUnit(template)`; `datasetShareLine` and `workoutShareLine`; `summaryRoute` on the summary's OG | `shareText.js` |
| 2.18 | `chartHeldBack`; `chartShareable` and the board's `omitted` read it; the headings read `broadcastRows` | `shareBoard.js` |
| 2.19 | A measured tracker's figure in the composer's units | `shareLog.js` |
| 2.21 | `ogRouteParam`; `api/og.js`'s route contract (`ROUTE_MAX` 1200, the character set, precision 4, the 360 box, the stroke, the ring and the dot, the seven label colours); `/s` forwards eight keys | `og.js`, `api/og.js`, `api/share.js`, `docs/OG.md` "The route" |
| 2.23 | `rankDescriptor` through `figureUnit`; the stopped status and `challengeStoppedWords`; `TEMPLATE_KEYS` gains `dimension`; `pickTemplate`'s four steps; `buildTemplate` returns a clean stored template as it is; `metricFor` (measured, workout keys, `serializeRollups`' third argument); `compatibleTrackers` (dimension, workout sport, `challengeCountProblem`) | `challenge.js` |
| 2.24 | `measuredOpts`, `movingTarget`; `targetField`, `targetToStored` and `editFields`' `untouched` | `challengeEdit.js` |
| 2.25 | `heroReading` and `readingText` take `{ target, unit }`; a stopped status reads nothing; `AMOUNT_GOALS`, `readingOpts`, `valueFormatter(…, template, goal)`, `readingFormat` | `challengeView.js` |
| 2.27 | `personalWords` (forms, columns, routes), `namesWords`, `columnsAndRoutes`, `formsWithPrivateColumns`; the group board's note on `viewer:` and why its rows never stop | `spacesView.js`; `hooks/useGroups.js#useGroupBoard` read for the row shape |
| 3.1 | The new types live in existing files (`CardRoute`, `ReadingFormat`, `MetricTarget`, `PrivateFormRow`, `AppLinks.ogRouteParam`); the conventions paragraph names C-31's override and the new dependencies | none |
| 3.2 | `JSLocaleNumber.fixed` at or past 1e21 | none |
| 3.3 | `FeedItem` gains `dimension`, `unitOverride`, `entryMode`, `sport`, `route`, computed `figureFields` and `holderRecord`; `broadcastItemFields`; `FeedWords` take `viewer:`; `fromRecords` gains `trackerURI:trackerSpace:` | `feedItem.js` |
| 3.4 | `CardRoute`, `CardWords.route`; `viewer:` on `itemReading`, `itemNote`, `rowWords(holder:)`, `entryNames`, `cardWords`; `routeDayWords` forwards to 04's `Dates`; `cardRoute` | `friendsFeed.js` |
| 3.5 | `DiscoverKind.mode`, 11 kinds; `viewer:` on `trackerTile`, `goalPhrase`, `discoverLine`, `challengeFigure`; the holders | `friendsProfile.js`, `friendsGroups.js` |
| 3.6 | `ChallengeMetric` gains `entryMode`, `sport`, `dimension`; `rankDescriptor(viewer:)`; `progress` stops; `stoppedWords`; `serializeRollups` takes the fields; `ChallengeEdit` takes `viewer:`; `ReadingFormat`, `heroReading`/`readingText` `target:` and `unit:`, `valueFormatter(template:goal:viewer:)`, `readingFormat` | `challenge.js`, `challengeEdit.js`, `challengeView.js` |
| 3.7 | `challengeMeasured`, `challengeUnit(viewer:)`, `MetricTarget`, `metricTarget`; `viewer:` on seventeen functions (listed in the paragraph after the code); `DraftMetric` gains `dimension`, `entryMode`, `sport`; `ChallengeDraft.dimension`; which functions take no viewer and why | `groups.js` |
| 3.8 | `personalWords(exists:count:forms:columns:routes:)`, `PrivateFormRow`, `formsWithPrivateColumns`, `namesWords` (forwards to 04's `JSFormat.namesWords`); `groupBoardRows` and `boardLine` take `viewer:` | `spacesView.js` |
| 3.10 | `SummaryAnswer.route`; `challengeInvitePayload(viewer:)`; `datasetShareLine`; the summary's route on its OG; `chartHeldBack`; `logShareFigure(viewer:)`; `AppLinks.ogRouteParam`; a note that only the web draws the card | `shareText.js`, `shareBoard.js`, `shareLog.js`, `og.js` |
| 4 | Steps 5 to 11 name what they need from 07, 08, `workout.js` and `route.js`; the workout and route branches fail their cases until 09 is ported, never stubbed | none |
| 5.0 | The viewer convention and the measured, workout and stopped fixtures | the check scripts named |
| 5.1, 5.3, 5.7, 5.8, 5.10, 5.11, 5.13 to 5.17 | Vectors added for every new export and changed path (see "Vectors" below); 5.15's `templateKeys` row now has 10 keys | check-groups, check-friends, check-sharing, check-social-models, check-spaces; scratch Node |
| 6 | Items 12 (a bound form no longer counts rows), 13 (the workout and route names wait on 09), 14 (only the web draws the OG route) | none |

**Vectors.** Asserted by the benches at HEAD (all passing, counts as run
for this update): `check-groups` 52, `check-friends` 77, `check-sharing` 39
(including the `api/og.js` render in Node and the `/s` forward),
`check-social-models` 434, `check-spaces` 357. `check-sharing`,
`check-social-models` and `check-spaces` need the frontend's packages, which
this checkout lacks, so they ran with those packages installed into the
scratch directory and resolved through a loader hook; nothing was installed
in the repo. Computed (scratch Node, the modules at HEAD imported directly):
`challengeStoppedWords`' edge cases and the stopped status's JSON;
`templateFromTracker`, `metricFor` and `rankDescriptor` on measured,
counter, workout, mass and volume inputs; `groups.js`' `challengeUnit`,
`challengeMeasured`, `metricTarget`, `qualifyWords` (mass, en-US and
en-GB), `scratchTemplate`, `emptyDraft`'s keys and the imperial rows of
5.13; `challengeEdit.js` for free km and a mass column; `challengeView.js`'s
`readingFormat`, `heroReading` and `valueFormatter` edges; `routeDayWords`
over nine days; `broadcastItemFields` with a non-array, the all-private swim
and the `kayak` workout; `cardRoute(nil)`; `personalWords` with forms and
routes, a string count; `namesWords` with blanks; `ogRouteParam` on
nothing, a short line, a straight 3 km line, an L-shape and check-sharing's
loop (the 174-character coarse line); `JSLocaleNumber` at 1e21 and 1.5e21.

**Checked and unchanged.** No diff since `71efad6`:
`friendsOccurrences.js`, `friendsBluesky.js`, `groupsNotes.js`,
`spacesCreate.js`, `engagement.js`, `moderation.js`, `notifications.js`,
`profile.js`, `referrals.js`, `richtext.js`, `shareCompose.js`,
`shareTriggers.js`, `permalinks.js`, `appLink.js` and `constants/app.js`;
their sections (2.4, 2.7, 2.9 to 2.15, 2.17, 2.20, 2.22, 2.26) and vectors
(5.2, 5.4 to 5.6, 5.9, 5.12, 5.18, 5.19) stand. The engagement gate, the
moderation words, the referral ladder and the share-composer blockers are
untouched by Phase 8.

**Not verified.**

- No Swift was compiled (there is no Swift toolchain in this container): the
  section 3 additions are new stored properties with defaults, new
  parameters, two small structs and static functions.
- No screen was shot; nothing here is drawn.
- `ogRouteParam`'s Swift form cannot run until 09's `WorkoutRoute.coarseRoute`
  is ported; its 5.3 rows are the JS answers it must give.
- `holderRecord` (3.4) builds a `RepoRecord` with `collection: ""` for an
  item whose tracker record is absent; 08 reads such a holder by its fields,
  which is what the JS does with `{ uri, value }`, but no Swift test has
  exercised that path yet.

**Verification (adversarial), 2026-12-16.** About 150 claims of this
update were checked against the JS at `ddecb23` (the scoped files are
unchanged at HEAD): 104 recomputed by importing the modules under Node
22.23.5 with `TZ=Europe/London`, en-US (`ogRouteParam` on every 5.3 input
and the loop's 174-character line, `routeDayWords` over the nine days,
`personalWords`, `namesWords`, the stopped status, `readingFormat`,
`heroReading`, `valueFormatter`, `rankDescriptor`, the invite message,
`metricTarget`, `challengeMeasured`, `challengeUnit`, `qualifyWords`,
`goalForWin`, `fmtFor`, `whatWords`, `targetField`, `targetToStored`,
`feedEntryText` and `feedDetailText` on the private swim and the kayak,
`broadcastItemFields`, `JSLocaleNumber` at 1e21); 17 quoted strings matched
in check-sharing and check-friends; the rest read line by line (the
feed, friends, groups, challenge, share, spaces and OG paths, `api/og.js`'
route constants and colours, `/s`'s eight keys) and against the Swift names
04, 05, 07, 08 and 09 give at HEAD. The benches pass at `ddecb23`:
check-groups 52, check-friends 77, check-sharing 39, check-social-models
434, check-spaces 357, and check-preview-social 94 with its one known gap
(its README's "Known gaps"). Corrections made here:

- 1.14 and the log's row 1 listed `AMOUNT_GOALS` as an export; it is
  private to `challengeView.js` (2.25 already said so).
- 2.23 `rankDescriptor` and 2.16 `challengeInvitePayload` said a free-text
  unit is trimmed; it is used as stored (`Most  km`, `the most  km .`),
  only the whole phrase is trimmed, as before `ddecb23`.
- 2.8 `standingFor` listed the stopped test after steps 1 and 2; the JS
  tests it first, and the list now reads in that order.
- 2.24 did not say that a form bound to a free-text column still edits as
  a row count (`{ count, 50005, rows, 1 }`, 12.5 stored as 12) while
  `whatWords` reads `Reach 5,000.5 kcal`; added there, to 5.14 and to
  section 6 item 12, and asked as I-64.
- 2.24 `editFields`: `undefined` is NaN, not 0, in `Number(draft.target)`
  (the outcome is unchanged).
- 2.27 gave `personalWords` Swift parameters (`Double?`, `JSONValue?`) that
  contradicted 3.8's `Int`s; it now follows 3.8, and 5.16's string count is
  marked JS-only.
- 2.21 named the Swift function `OG.ogRouteParam`; it is
  `AppLinks.ogRouteParam` (3.1, 3.10).
- 3.10 wrote `TrackerLabels.colorIdOf(tracker).rawValue`; 04's
  `colorIdOf` returns a `String`, so there is no `rawValue` (2.16 now names
  it too).
- 09 has since specified `route.js` as `WorkoutRoute`: the header, 2.21,
  3.1, 3.10, section 4, 5.3, section 6 item 13, the build plan's row 11 and
  the build plan below now name `WorkoutRoute.coarseRoute` and say only
  `workout.js` waits for 09's second pass.
- 2.8 `fmtFor` gained a note: `fmt(null)` reads `0.00` and
  `fmt(undefined)` `''` in JS; callers pass numbers, so Swift's nil is
  `undefined`.

Still unverified: no Swift was compiled or run; no screen was shot; the
`holderRecord` path above; `workout.js`' Swift names (09's second pass) and
every call site that will take them; the 5.3 straight and L-shape inputs are
taken as given polylines (their stated construction was not rebuilt exactly,
the outputs are nil either way); 12's own `Boards/Dashboard.swift` row,
which overlaps 05's `Util/Boards/Dashboard.swift` (row 11 of the build plan
still says 12 `Dashboard`, as before this update).

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

`git diff ddecb23 2ac5180` touches two sources in scope, `shareText.js` and
`shareBoard.js`, and only their words ("in the Atmosphere"); #173 carried
them into 2.16, 2.18, 3.10, 5.17 and section 6 item 11, and they match the
benches (`check-social-models.mjs` changed one assertion to the same words;
`check-shell.mjs` and `check-preview-social.mjs` changed only outside the
groups this file reads). P9.1 adds no function here: what it asks of this
file is fact 22. The benches pass at
`2ac5180` (Node 22, `TZ=Europe/London`, `en_GB`): check-sharing 39,
check-social-models 434, check-friends 77, check-groups 52, check-spaces
357, check-moderation 29, check-referrals 21, check-preview-social 94 with
its one known gap. The rest is the build (K1.1's `JSText`,
`JSLocaleNumber`, `FormURLEncoding`; K1.4's `TrackerLabel`) and the other
specs' rulings. The entries above are left as written; where they disagree
with this table (the 2026-12-16 note that `colorIdOf` has no `rawValue`,
and its Coordination paragraph), this table and C-23 win.

| Section | Change | Rests on |
|---|---|---|
| Header | a "Read since web `2ac5180`" bullet; the 01, 04, 05 and 09 bullets name the Swift as built or renamed (`TrackerVisibility`, `jsString`, `TrackerLabels.labelOf`/`colorIdOf` over `TrackerLabel`, `DatasetSchema.rollupAsts`, `Rollup.vars`, `Drafts.buildFields(_:now:system:)`, `JSText.clampText`, 09's `Workout`) | `git diff ddecb23 2ac5180`; 00 §5; C-23, C-25; C-183; K1.1, K1.4 |
| 0, facts 2 and 16 | cross-references fixed: the call sites are in 2.0.1 and the English tables in 2.0.3 (they said 2.0.2 and 2.0.4) | read |
| 0, fact 17 | the origin is `AppConfig.webAppURL` (`URL?`), its absolute string without trailing slashes; empty is a configuration error | 00 §5; C-35 |
| 0, fact 22 (new) | the account is an argument, never state: every input that names an account is the active one's (`tokens.activeDid()`); a switch is an in-process store swap; nothing computed for one account is kept, posted or shown under the next; a `/s` link's `ref` is the handle (else the DID) of the account that built it | P9.1, D-29; 03 §2.2a; C-197; 12 §1.6; 13 §1.3 |
| 2.0.1 | the built names: `JSText.trim`/`trimEnd`, `JSText.clampText` (moved from 05), `JSText.utf8Count` takes a `String` (`RichText.utf8Len(nil)` is 0 through `?? ""`), `utf8Equal`, `jsString` | K1.1 `JSText.swift`; 00 §5; r-tk-verify §4 |
| 2.0.4 | every `localeCompare` is `jsLocaleCompare`, `buildFeed`'s too, with the two Node 22 orders that differ from `<` | C-19; Node 22 |
| 2.0.5 | `og.js`'s and `appLink.js`'s `qs` is `queryDroppingEmpty`; `query(items:)` keeps `key=` and is 03's and `shareDestination`'s; `decodeForm` is the WHATWG parser, which Node's `new URLSearchParams(string)` is not where a name or value mixes a raw non-ASCII character with escapes `decodeURIComponent` refuses | K1.1 `FormURLEncoding.swift` and its tests; r-tk-verify §4; Node 22 |
| 2.1 | the gotcha names `jsLocaleCompare` | C-19 |
| 2.16 | `workoutShareLine` in Swift (09's `Workout` through its `TrackerRef?` overloads, the sport resolved once); `summaryRoute`'s colour is `colorIdOf(tracker).rawValue` | C-183; C-23 |
| 2.18 | the Swift note: every `ShareBoard` function that draws a tile takes that `now`, with `cal`, `locale` and `viewer` (it said a `Dashboard` instance was built with it) | 00 §5; 3.10 |
| 2.21 | the origin as fact 17; C-96's order (the sentence that had `ref` captured after the destination now leaves the order to it); the query read from `percentEncodedQuery` with `decodeForm` (the first pair wins) and `dest`'s query written back with `query(items:)` (`/x?a=&b` → `/x?a=&b=`) | C-35, C-96; `api/share.js`; Node 22 |
| 3.1 | tests under `Tests/TrackerKitTests/`, each in its source's folder; the table's renames (`FeedCardModel`, `TileQuoteModel`, `ChallengeNoteInput`, `ProfileTab: Codable`), the K1.1 rows as built, `AppViewState` in its own file; the conventions add fact 22 | 00 §4, §4.6, §5; C-70; K1.1 |
| 3.2 | rewritten to the built API (`JSText`, `JSLocaleNumber.fixed` alone, `FormURLEncoding.encode`, `query(items:)`, `queryDroppingEmpty`, `decodeForm`, `URIComponent`) | K1.1 sources; 00 §3.10 |
| 3.4 | `FeedCardModel` (`clusterItems` and `cardWords`, renamed, lose their `cal` and `locale` defaults); the workout calls take `item.holderRecord`, whose `uri` tells 07 the owner (their pin) | 00 §5; C-31; C-151; C-183; `units.js` (owner by `didOfUri`) |
| 3.5 | `ProfileTab: Codable`; `TileQuoteModel`; the tile's sport is `Workout.sportEntry(of:)` on the record | 00 §5; C-183 |
| 3.6 | `templateFromDraft` and `buildTemplate` take `buildFields: (TrackerDraft) -> JSONObject` (05's `Drafts.buildFields(_:now:system:)`); `compatibleTrackers` reads 09's `isWorkout` and `storedSportOf` | 00 §5; 05; C-183 |
| 3.7 | `hashLabel -> TrackerLabel`; `Mention` is `Hashable`; `measure(v)` is 07's `FigureHelpers.goalFigureOpts` on the template's holder, else `FigureOpts()` (the JS's `{}`, not `[:]`); `movingGoal` and `workoutSport` read 09 on `WorkoutSubject(jsObject: template)`; `goalForWin` compares JSON by meaning; `ChallengeNoteInput` | C-23, C-33, C-69; 00 §5; 07; r-spec07-verify; C-183 |
| 3.8 | `SpaceGateInput` gets a memberwise init; the store side is 02's `SpaceStore.gateInput`, which 02 now declares (the fold) | 00 §5; 02 §3.8 |
| 3.9 | `PersonRef` gains `did` and `avatar`; `AppViewState` gains `offline`, in its own file, and `Referrals.countWords` reads it as live | C-70; 00 §4, §5; `referrals.js` |
| 3.10 | `colorIdOf(…).rawValue`; `AppLinks.origin` from `webAppURL`; `ShareBoard` as static functions taking `board: DashboardRef`, and all but `chartHeldBack` `now`, `cal`, `locale` and `viewer`, over 05's `Dashboard` namespace | C-23, C-35; 00 §5 |
| 4 | row 1 built; rows 5 to 11 name 09's `Workout`, 05's `Drafts.buildFields` and `Dashboard`, `JSText.clampText`; the wait names 09's R1, R2, W1 and W2; the link handler follows C-96; the model's gates follow C-61 | K1.1; 00 §5; 09 §4; C-61, C-96 |
| 5.0 | London is pinned in Swift, not by `check-friends` (under Pacific/Chatham it fails one case); the platform data on Linux (U+202F, en-GB's comma and "Sept", no lakh, de-CH's U+2019, `fixed`'s NaN) | the runs above; 00 §6.4 pitfall 12; r-tk-verify §4 |
| 5.1 | `JSText.utf8Count` takes a `String`; `JSFormat.formatNum` for the old `plain` rows; `queryDroppingEmpty` for the old `query` row; two `decodeForm` rows | K1.1 tests; r-tk-verify §4; Node 22 |
| 5.2 | `RichText.utf8Len` rows, `nil` → 0 | 2.0.1 |
| 6 | items 1, 2, 3, 6, 7 and 10 say what settled them; item 13 rewritten to 09's names (`countWords(_:_:)`, `routeLabel(_:day:distance:)`), with the feed item's holder | 00 §3.16, §4, §5; C-19, C-35, C-60, C-61; C-183 |
| Header, 0 (fact 20), 1.8, 1.14, 2.8, 2.25, 3.6, 3.7, 4, 5.13, 5.15 | Merge (2026-12-17): P9.2 and P9.3 (D-30) carried in from #177 (web `9c1794f`, merged at `42a9fe7`): `challengeView.js#paceLine(v, status, lifecycle, now, { withTarget })` over `goalPace.js#challengePaceWords` (04, not yet ported) replaces `paceLine(status, lifecycle, win, fmt)`, and the private `round2` is gone; `groups.js#challengeFigure(v)` (new export, the pace's figure) in 1.8, 2.8 and 3.7; the Swift `paceLine` in this file's conventions (`cal`, `locale`, `viewer`, no defaults); 4's row 7 waits on 04's `goalPace.js` port; fact 20 names `friendsGroups.js#challengeFigure` and the stopped pace's `''`; the header says what was read; 5.13 and 5.15 gain the bench's `challengeFigure` and `paceLine` vectors, `S2`, and the stopped status's `''`. Not carried yet: `challenge.js#challengeProgressFor` dropping a tracker's own `countFrom` and `startDate` (2.23) and `shareLog.js#logShareFigure`'s "since 1 Jan" (2.19); both carried by the Update (2026-12-17: web 7ad3c23) below. | `git diff 2ac5180 9c1794f -- src/utils/challengeView.js src/utils/groups.js docs/ios/port/06-utils-social.md`; check-social-models 470 on the merged tree |
| Header, 2.25, 5.15 | Merge check (2026-12-17): `goalPace.js` is named in 04 1.7 and not specified yet (it said "ported by 04" and "not yet ported"); 2.25 notes that the doc comment over `paceLine` says "On pace." before a tenth of the days while the code and the bench say `''`, and gives `rateWords`' lot spans exactly (days under 21, weeks under 61, else months over 30.44 days; a period longer than the days left skipped); 5.15 gains 13 computed `paceLine` vectors (the guards, a list read as a count, a gap that prints as "0.0 km", the lot, the last day). | `challengeView.js`, `goalPace.js` on main; `merge177/verify-0506/probe06.mjs`, `probe06b.mjs`, `vec515.mjs` (Node 22, London and Los Angeles) |

Checked: the full TrackerKit suite passes (`swift test`, 251 tests in 29
suites), the K1.1 suites 5.1 quotes among them (`JSTextTests`,
`JSLocaleNumberTests`, `FormURLEncodingTests`, `JSFormatTests`,
`LabelsTests`, `JSCoercionTests`). No Swift for this file's own modules
exists yet, so 3.3 to 3.10 are still unbuilt and untested. The eight
benches give the same counts on the tree at `2ac5180` itself and on this
branch, whose S0.7 work changes `check-referrals.mjs` and
`check-preview-social.mjs` only in their supporter groups.

### For 00 and the README

**New files (00 §4):** none. Every new type sits in a file 06 already owns:
`CardRoute` in `Util/Social/Feed/FriendsFeed.swift`, `ReadingFormat` in
`Util/Social/Challenges/ChallengeReadings.swift`, `MetricTarget` in
`Util/Social/Groups/GroupsDraft.swift`, `PrivateFormRow` in
`Util/Social/Spaces/SpacesView.swift`, `AppLinks.ogRouteParam` in
`Util/Social/Share/OG.swift`.

**Renames (00 §5):** the JS private `groups.js#unitOf` became the export
`challengeUnit` (Swift `Groups.challengeUnit(_:viewer:)`); nothing that 06
had named in Swift is renamed. `FriendsFeed.routeDayWords` and
`SpacesView.namesWords` are forwarding re-exports of 04's
`Dates.routeDayWords` and `JSFormat.namesWords`, as the JS re-exports them.

**Proposed rulings:**

- **C-150 The viewer threads through the social utils.** Every 06
  function whose JS reads the units registry (directly or through
  `figures.js`) takes `viewer: UnitsViewer` with no default (C-156):
  the lists in 3.3 to 3.10. Functions that read only what a record measures
  (`challengeMeasured`, `qualifyWords`, `metricOf`, `boardSelfValue`,
  `draftProblem`, `compatibleTrackers`) take none. Screens and intents pass
  `store.unitsViewer`; a post, invite or OG card is composed once in the
  composer's viewer.
- **C-151 `FeedItem` adopts C-160 and adds `holderRecord`.** The
  four fields and `route` are stored; `figureFields` feeds 07's
  `FigureHelpers.itemTracker`, and `holderRecord: TrackerRef` feeds 08's
  `FieldPrivacy` (item.tracker, else a `RepoRecord` of the tracker's uri with
  the item's figure fields as its value). This settles 07's `FigureHolder`
  against 08's `TrackerRef` for feed items without either spec importing 06.
- **C-152 One `JSLocaleNumber.fixed`, expanding at or past 1e21.** The
  same implementation C-159 asks for; 06 owns it (3.2), 07 calls it.
- **C-153 04's `GoalStatus` gains `stopped: ChallengeCountProblem?`.**
  Default nil; set only by `Challenge.progress` when 08's
  `challengeCountProblem` answers. Every reader of a challenge status tests
  it before reading a figure (3.6). Owner of the type: 04; of
  `ChallengeCountProblem`: 08.
- **C-154 01's `ChallengeTemplate.templateKeys` lists `dimension`.**
  Ten keys, `dimension` after `scale`, never `entryMode` or `sport` (they ride
  only on a workout's template, added by `pickTemplate`'s `withWorkout`).
  01 owns the constant; 06 reads it. 01 already lists it at HEAD
  (`ChallengeTemplate.templateKeys`), so this only confirms it.

**Owner questions:**

- **I-63 Should the iOS app draw its own share card?** The web's
  `api/og.js` draws the summary's route on the OG card (2.21); the iOS app
  sends `route` and `color` in the URL and the web draws it. Options: (a)
  the web draws every card, the app only builds URLs (the web's behaviour,
  nothing to port); (b) the app renders a card image itself for the share
  sheet (porting 2.21's drawing to SwiftUI's `ImageRenderer`, a second
  implementation to keep in step). Default: (a).
- **I-64 Should editing a form challenge bound to a free-text column
  edit that column's figure?** Since `ddecb23` every reading of such a
  challenge shows the column (`Reach 5,000.5 kcal`), but the owner's edit
  (`challengeEdit.js#targetField`, `targetToStored`) still offers a whole
  count of rows (`50005 rows`) and truncates what is typed (2.24, section 6
  item 12). Options: (a) port as the web does; (b) the web gives such a
  column the amount branch at its scale (as a measured one has), and the
  port follows. Default: (a) until the web changes.

**Coordination (04 and 05):** `trackerGlyph.js#colorIdOf` has two Swift
forms: 04's `TrackerLabels.colorIdOf(_:) -> String` and 05's
`TrackerGlyph.colorId(of:) -> LabelID` ("04 LabelID incl. .grey", while 04's
`LabelID` has six cases and no `grey`). 06 calls 04's (a `String`, a label
id or `grey`); 00 should keep one.

**Build plan (README Phase 2):** K2.8 (Social, 06) gains the cases of 5.0's
new fixtures and the "Since `ddecb23`" rows of 5.1, 5.3, 5.7, 5.8, 5.10,
5.11 and 5.13 to 5.17, and now comes after K2.1a (07's units and figures),
08's field privacy item and 09's workouts and routes item. If K2.8 starts
before 09 lands, port the plain paths first and leave the workout and route
cases failing (4); `AppLinks.ogRouteParam` comes after 09's `WorkoutRoute`
item (`coarseRoute`), and the workout branches after 09's second pass
(`workout.js`).

**Added by the reconcile:**

- **New files (00 §4):** none. `Util/Social/AppViewState.swift` is
  already 00 §4's (C-70); 3.1 now lists it.
- **Renames (00 §5), now applied here:** every 06 row of 00 §5
  (`FeedCardModel`, `ChallengeNoteInput`, `TileQuoteModel`;
  `DatasetSchema.rollupAsts`, `Rollup.vars`, the instance `fieldDisplay`;
  `JSText.clampText`; `Drafts.buildFields`; `SpaceStore.gateInput` and
  `SpaceGateInput`'s memberwise init; `ShareBoard`'s static functions;
  `JSFormat.formatNum` for `JSLocaleNumber.plain`; `jsString` for
  `JSText.string`; `AppViewState.offline`; `PersonRef`'s `did` and
  `avatar`; `Groups.rowLine`; `Engagement.followsUnknown` and
  `followWaits`), with C-23's `TrackerLabel` (`hashLabel`,
  `colorIdOf(…).rawValue`), C-25's `TrackerVisibility` and `ProfileTab:
  Codable`. One row for 00 to correct: §5 writes `Drafts.buildFields(_:now:)
  -> JSONObject`, but 05 declares `buildFields(_:now:system:)`, and 3.6's
  closure passes `system: viewer.system`.
- **Pitfalls (00 §6.4):**
  - `FormURLEncoding.decodeForm` follows WHATWG, as `new URL(…).searchParams`
    does (what `api/share.js` reads). Node 22's `new URLSearchParams(string)`
    turns a raw non-ASCII character into U+FFFD when the same name or value
    holds a `%XX` escape and something `decodeURIComponent` refuses
    (`'%7eé%G1'` → `~�%G1`; WHATWG `~é%G1`), so a vector taken through the
    string constructor is not the spec's.
  - A query written back keeps `key=`: `query(items:)` (`URLSearchParams`'
    `toString`) for `/s`'s destination; `queryDroppingEmpty` only where the
    JS's own `qs` drops empties (`og.js`, `appLink.js`).
  - `check-friends` does not pin its zone (it builds
    `new Date('2026-10-18T20:20:00')` in the machine's): take its vectors
    under `TZ=Europe/London`, as the other benches pin themselves.
- **C-new and I-new:** none added (the next would be C-155 and
  I-65). Fact 22 follows 03 §2.2a and C-197 and binds no one
  further: 12 §1.6 and 13 §1.3 already rebuild their view models on an
  account change. C-150 to 06-5 and I-63 and 06-2 stand.
- **Conflicts for 00:**
  - 09 §3.6's porting note gives a feed item's holder as
    `WorkoutSubject(holder: value)`. 06 uses `WorkoutSubject(item.holderRecord)`
    (the `TrackerRef?` overloads), which keeps the `uri`: `units.js` finds
    the owner by `didOfUri(tracker.uri)` and `workout.js#holderOf` keeps
    `t.uri`, so without it the owner loses their pin on their own items
    (section 6 item 13). 09's line should name the record form (done by
    the fold: 09 §3.6 names `WorkoutSubject(item.holderRecord)`).
  - 13 still names `ChallengeView` and `Profile.effective` in its tables,
    which 00 §5 renames `ChallengeReadings` and `EffectiveProfile.resolve`
    (fixed by the fold; 13's app screen keeps `ChallengeView.swift`).
  - 02's `SpaceStore` (§3.8) declares no `gateInput`, though 00 §5's 06
    row says 02 adds it and 3.8 reads it; 13 passes the store itself
    (§16.2, `SpacesView.spaceGate(spaceStore, online:)`; §6.7's `spaces`),
    where `spaceGate` takes a `SpaceGateInput`. 02 should add
    `gateInput: SpaceGateInput` and 13 pass it (done by the fold: 02 §3.8
    declares it, 13 passes `spaceStore.gateInput`).
  - 12 §13 still lists `Boards/ShareBoard.swift` with `boardSharePayload`
    and `chartSharePayload`, which 00 §4 gives to 06's
    `Util/Social/Share/ShareBoard.swift` (section 6 item 2). Fixed by the
    fold: 12 §13 calls 06's file and ports no second one.
- **Settled:** the 2026-12-16 Coordination paragraph (two `colorIdOf`
  forms), by C-23: one `TrackerLabels.colorIdOf -> TrackerLabel` (K1.4).
  05's own `Drafts.clampText`: 05's reconcile now calls 06's built
  `JSText.clampText`, as 00 §5 asks.
- **Build plan (README):** K1.1 is built (`JSText`, `JSLocaleNumber`,
  `FormURLEncoding`, `URIComponent`) and covers 3.2 and 5.1; its box can be
  ticked. K2.8 should say it comes after the items 07, 08 and 09 propose:
  07's K2.1a (`Units`, `Figures`), 08's `FieldPrivacy` item, and 09's
  K2.1b (W1 and W2, `Workout`, for the workout branches; R1 and R2,
  `WorkoutRoute`, for `AppLinks.ogRouteParam`'s `coarseRoute`); and that
  `ShareBoard` takes 05's `Dashboard` (section 4's row 11, once 12's).
  K2.8's tests go under `Tests/TrackerKitTests/Util/`, in their sources'
  subfolders (00 §4.6).

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

#177's rest (P9.3, D-30) carried into this file at main `7ad3c23`: a
challenge counts over its own days whatever the tracker's goal counts
from, an auto-share's total counting from its start says "since 1 Jan",
and the challenge's pace is written against 04's `GoalPace` and
`GoalFigureFormatter`, now specified (04 §2.21, §3.12). #176 (Books and
films, the scroll edges) changes nothing in scope. Vectors: Node 22,
`TZ=Europe/London`, `now` pinned (NOW_SOCIAL 18 Oct 2026 20:12;
check-sharing's `ARTBOARD_NOW` 18 Oct 2026 20:20), en-US unless a row
says en-GB; scratch scripts in the session's `s09p10/0607w/`
(`sharelog.mjs` and `year.mjs` over check-sharing's own fixture, `progress.mjs` over
check-social-models' `T` and `E`, `pace.mjs`).

| Section | Change | Rests on |
|---|---|---|
| Header | Update (2026-12-17, web `7ad3c23`): the file follows `7ad3c23`; a "Read at web `7ad3c23`" bullet (`challengeProgressFor`, `logShareFigure`, with `goals.js#countFromDay` and `goalPace.js#dayText`; #176 changes no file in scope); the merge bullet points at 04 §2.21 and §3.12; the 04 bullet names `GoalEngine.countFromDay`, `GoalPace.dayText`, `GoalPace.challengePaceWords` and `GoalFigureFormatter` | `git diff 3ecea517 7ad3c23e`; 04 §2.6.5, §2.21, §3.12 |
| 1.8 | Update (2026-12-17, web `7ad3c23`): the Pace line names 04's `GoalFigureFormatter` | 04 §3.12 |
| 1.12 | Update (2026-12-17, web `7ad3c23`): `challengeProgressFor` reads the tracker's goal without `countFrom` and `startDate` | `challenge.js` |
| 1.24 | Update (2026-12-17, web `7ad3c23`): `logShareFigure`'s `period` for a total counting from its start | `shareLog.js` |
| 2.19 | Update (2026-12-17, web `7ad3c23`): the sum branch's `since` (`countFromDay(goal, 'sum', t)`, then `since ${dayText(since, now)}`); a window wins; a mean takes none; the year when it is not now's; the device locale | `shareLog.js`, `goals.js#countFromDay`, `goalPace.js#dayText` |
| 2.23 | Update (2026-12-17, web `7ad3c23`): the shim in full: a challenge goal replaces the goal; else a goal with `countFrom` or `startDate` loses both; the tracker is never changed | `challenge.js`; check-social-models line 839 |
| 2.25 | Update (2026-12-17, web `7ad3c23`): `challengePaceWords` is 04 §2.21.10, Swift `GoalPace.challengePaceWords`; `Number(null)` is 0; Swift's arguments (`s.current ?? 0`, `s.target ?? 0`, `Groups.dayOf`, the formatter, `cal`); a window day no calendar holds says `''` in Swift (C-237, owner 04); the old signature's note left out | `challengeView.js`, `goalPace.js`; 04 §2.21.1, §3.12 |
| 3.6 | Update (2026-12-17, web `7ad3c23`): `Challenge.progress`'s doc names the shim; `ChallengeReadings.paceLine`'s doc gives the call | 2.23, 2.25 |
| 3.7 | Update (2026-12-17, web `7ad3c23`): `Groups.challengeFigure(_:locale:viewer:) -> GoalFigureFormatter` replaces the placeholder | 04 §3.12; 2.8 |
| 3.10 | Update (2026-12-17, web `7ad3c23`): `ShareLog.logShareFigure`'s doc gives the period through `engine.countFromDay` and `GoalPace.dayText` | 2.19; 04 §2.6.5, §3.12 |
| 4 | Update (2026-12-17, web `7ad3c23`): row 7 names 04's `GoalPace` and `GoalFigureFormatter` (04 §4 row 8); row 11 adds `GoalEngine.countFromDay` and `GoalPace.dayText` (the same row) | 04 §4 row 8 |
| 5.13 | Update (2026-12-17, web `7ad3c23`): `challengeFigure` as a formatter, its options (1 row, computed) | `pace.mjs` |
| 5.15 | Update (2026-12-17, web `7ad3c23`): `paceLine`'s Swift arguments (a null current, a null target, a window day no calendar holds; 4 values, computed); `Challenge.progress` of a goal counting from its start (5 from check-social-models line 839, 6 computed) | `pace.mjs`, `progress.mjs`; check-social-models line 839 |
| 5.17 | Update (2026-12-17, web `7ad3c23`): `logShareFigure`'s `since` in en-GB and en-US (18 cases, computed over check-sharing's fixture, near its group at line 291) | `sharelog.mjs`, `year.mjs` |
| 1.14, 5.15 | Update (2026-12-17, web `7ad3c23`), checked again: `paceLine`'s line gives the one signature and points at 2.25; a stopped challenge's `paceLine` row says `""` without the old value | 2.25 |
| 2.19 | Update (2026-12-17, web `7ad3c23`), checked again: only a total with no window and no start is `total`; a `scope: 'current'` with a period outside the lexicon's four (`'year'`) windows nothing and is `total`, where it read as a fault; `stampDay` reads any other ISO as the reader's local day; a `startDate` no valid write makes (a noon stamp no calendar holds, one on a day V8 rolls, an instant V8 rolls) | `shareLog.js`, `goals.js#countFromDay`, `dates.js#stampDay`; 04 §2.12.1; `0607v/edge2.mjs` |
| 5.17 | Update (2026-12-17, web `7ad3c23`), checked again: the block moved out of the `ddecb23` list it had split (its later items had nested under it); `startDate` as `dates.dayStamp`; the mean on its own line (no scope `7.104 km avg`; `scope current`, `period week` `7.05 km avg`, `this week`, new); `period 'year'` named as no lexicon period; a `startDate` no valid write makes (3 cases, new) | `0607v/share.mjs`, `share3.mjs`, `share4.mjs` |
| 0 (fact 5), 2.25, 3.6, 3.7 | Update (2026-12-17, web `7ad3c23`), the reconcile: `ChallengeLifecycle.init(_ phase: Groups.Phase)`, a `public extension` in `Groups.swift`, case for case and never failing, for the phase Home's challenge card and the challenge page pass where `challengeView.js` names a lifecycle (`whenText`, `paceLine`); one initializer, not overloads of the two; fact 5, 2.25's `paceLine` and `whenText` and 3.6's doc comments say which reading each caller passes | `HomeChallenge.jsx` lines 90 and 153; `Challenge.jsx` lines 582 and 756; `friendsGroups.js` lines 58 and 71; 11 §3.8, 13 §7.4 |
| 5.15 | Update (2026-12-17, web `7ad3c23`), the reconcile: a phase passed as a lifecycle (1 row, computed: five windows; on the last day `whenText` and `paceLine` read the phase, not the lifecycle) | `reconcile/r06/phase.mjs` |
| 2.19, 5.17 | Update (2026-12-17, web `7ad3c23`), the reconcile: the goal's post for a total counting from its start, `Hit my goal on Pages since 1 Dec: 3 of 3.`, its card, and none for a goal counting every entry or a record (2.19); 2 rows (Run's 6 cases over check-sharing's fixture, 02 §5.15's four trackers; en-GB and en-US) | `reconcile/r06/goalpost.mjs`; 02 §5.15 |
| 2.25, 5.15, For 00 and the README | Update (2026-12-17, web `7ad3c23`), the reconcile: C-237 cited as 00 §7's ruling (owner 04) | 00 §7 C-237 |
| 4 | Update (2026-12-17, web `7ad3c23`), the reconcile: rows 7 and 11 name 04 §4's step 8 (its table's column), and row 7 says `ChallengeReadings.paceLine` and `Groups.challengeFigure` wait on it | 04 §4 |
| 2.23, 3.6 | Update (2026-12-18, K2.2 wave 3): the stopped status is 04's public memberwise `GoalStatus.init` (every field defaulted) with `stopped` set on the value, the field joining `GoalStatus` with K2.4a or K2.8 (C-153); its `type` and `direction` read the challenge goal's raw values as 04's engine echoes them (an unknown word kept, any other value its `String()`, no direction filled in), where the Swift line read them through a `.raw` the `GoalType` and `GoalDirection` lenses don't have; 3.6 says `GoalStatus` is built through that init, the rest of it is built (K2.2) and stays Hashable, and `engine` is the caller's `GoalEngine(cal:viewer:)` | `GoalEngine.swift` (`GoalStatus`, `text`, `Direction`), `Goal.swift`, `JSCoercion.swift` at `8075ecc8`; `challenge.js#stoppedStatus`; 04 §3.5; 08's `ChallengeCountProblem`; C-153 |
| 2.19, 5.17 | Update (2026-12-18, K2.2 wave 3): a `startDate` that is a number or a form 01's `JSDate` refuses (`5`, `'2026-10'`, `'2026/10/18'`) is `''` from Swift's `stampDay`, so Swift counts from and names the tracker's `createdAt` day where the JS reads the day V8 parses; 5.17 gains the row (4 inputs, en-GB and en-US, computed over check-sharing's fixture) | `Dates.swift#stampDay`, `DatesTests` line 445, `GoalEngineTests.countFromRawStarts` at `8075ecc8`; 04 §2.12.1; `k3fold/f06/share5.mjs` |
| 5.15 | Update (2026-12-18, K2.2 wave 3): the stopped status's JSON names its goal (`direction: 'increase'`), and the bench's own `hrCh` (no direction) gives `"direction":null`; a row of odd goals' `type` and `direction` (10 cases, computed: an unknown word, `''`, `null`, none, `5`) | `k3fold/f06/stopped.mjs`, `stopped2.mjs`; check-social-models lines 647 and 663 |
| 4 | Update (2026-12-18, K2.2 wave 3): rows 6, 7 and 11 say 04 §4's step 8 is built in K2.2, and row 7's `ChallengeReadings.paceLine` and `Groups.challengeFigure` read `GoalPace` and `GoalFigureFormatter` | 04 §4; `8075ecc8` |

Checked: the seven benches pass on main under London and en-GB:
check-social-models 470, check-sharing 39, check-friends 77,
check-groups 52, check-spaces 357, check-moderation 29, check-referrals
22. `git diff 3ecea517 7ad3c23e` over the 28 sources and those seven
benches is empty; #176's edits to `check-shell.mjs`, `check-glyphs.mjs`
and `check-preview-social.mjs` are outside the groups read here. Every
value in 5.13, 5.15 and 5.17 above was printed by the JS. No Swift was
compiled. A second pass recomputed every vector this update added (the
session's `s09p10/0607v/`: 5.17's 18 cases in en-GB and en-US with
their posts, link values and card descriptions, 5.15's 11 progress
values and the 6 pace lines, 5.13's formatter): 0 differed. It added 4
rows (the scoped mean and the three `startDate`s no valid write makes)
and corrected two readings (the mean's row sat under the window's, and
`period 'year'` read as a fault where it is no lexicon period).

The reconcile (2026-12-17) applied 06's packet: `Groups.challengeFigure`
returning 04's `GoalFigureFormatter` and `paceLine` calling
`GoalPace.challengePaceWords(current:target:startDay:endDay:now:fig:whole:reaches:cal:)`
were already in 3.6 and 3.7 as 04 §3.12 states them (checked, unchanged);
the phase's conversion, the goal's post and C-237's wording are the rows
above. Every new value was printed by the JS (Node 22,
`TZ=Europe/London`, en-GB and en-US, the session's
`s09p10/reconcile/r06/`): `goalpost.mjs` (12 cases a locale; 02 §5.15's
four posts match its table word for word in en-US), `phase.mjs` (5
windows), and `pace237.mjs`, which reprinted 2.25's and 5.15's C-237
lines unchanged.

The K2.2 wave 3 fold (2026-12-18) read this file against TrackerKit
`8075ecc8` (04's `GoalEngine`, `GoalPace`, `GoalText`, `GoalForm` and
`Pace`; 737 tests in 54 suites). The calls 06 makes match the build:
`GoalEngine.init(cal:viewer:)`, `deriveGoalStatus(_:entries:now:)`,
`countFromDay(_:agg:tracker:)` (06 passes `agg: "sum"`, so a goal's own
aggregation is never read there), `GoalPace.dayText(_:now:cal:locale:)`,
`GoalPace.challengePaceWords(current:target:startDay:endDay:now:fig:whole:reaches:cal:)`
and `GoalFigureFormatter` (`text`, `amount` defaulting to the figure
itself, called as `fig(x)`). 06 calls no `GoalPace.reachAggOf`:
`paceLine`'s and `logShareFigure`'s sum tests are their own and compare
a string, so a non-string aggregation is no sum in either runtime
(`['sum'] !== 'sum'`). Every new value above was printed by the JS (Node 22,
`TZ=Europe/London`, en-GB and en-US; the session's `k3fold/f06/`).

### For 00 and the README

- **New files and suites:** none. `Groups.challengeFigure` stays in
  `Util/Social/Groups/Groups.swift` and its tests in `GroupsTests`; the
  new 5.15 and 5.17 rows go in `ChallengeTests`,
  `ChallengeReadingsTests`, `ShareLogTests` and `ShareTextTests` (the
  goal's posts). `ChallengeLifecycle.init(_ phase: Groups.Phase)` is
  declared in `Groups.swift` (a `public extension`); its rows are 5.15's,
  in `ChallengeReadingsTests`.
- **Rulings:** none proposed. 2.25 and 5.15 cite C-237 (00 §7, owner
  04): a challenge window's day no calendar holds says `''`.
- **00 §3.16 and §5:** `GoalFigureFormatter` (04, `Util/Goals/GoalPace.swift`)
  is returned by `Groups.challengeFigure` and read by
  `ChallengeReadings.paceLine`; `ShareLog.logShareFigure` reads
  `GoalEngine.countFromDay` and `GoalPace.dayText`. A screen holding
  `Groups.phaseOf`'s phase passes `ChallengeLifecycle(phase)` to
  `ChallengeReadings.paceLine` and `whenText` (3.7; no
  `ChallengeLifecycle(rawValue:)!`).
- **Build plan:** K2.8 (06's modules) waits on 04's step 8 (`GoalEngine`
  with `countFromDay`, `GoalPace`, `GoalFigureFormatter`) for
  `ChallengeReadings.paceLine`, `Groups.challengeFigure` and
  `ShareLog.logShareFigure`. The README's S0.9 items for 06 (shareLog's
  `since`, `challengeProgressFor`'s shim, the pace's placeholders) are
  done.
- **K2.2 wave 3 (2026-12-18):** 04's step 8 is built (`8075ecc8`), so
  what K2.8 reads from it (`GoalEngine` with `countFromDay`, `GoalPace`,
  `GoalFigureFormatter`) is there; `GoalStatus.stopped` joins with K2.4a
  (08's `ChallengeCountProblem`) or K2.8 (`Challenge.progress`, C-153).
  No new files, suites, rulings or owner questions; the new 5.15 and
  5.17 rows go in `ChallengeTests` and `ShareLogTests`.

## Update log (2026-12-25: as built)

Built (README K2.8, K2.9). Corrected in place: §2.5's `goalPhrase`, §3.9's
tiers, §5.8, §5.10. The rest, where §3 and the files differ:

| Section | As built |
|---|---|
| §3.3 | `FeedItem.fromRecords` takes `trackerURI:` and `trackerSpace:` too: the route rule asks whether the tracker is in a space |
| §3.4, §3.5 | `FriendsFeed.itemTime`, `FriendsOccurrences.authorsToRead` and `FriendsProfile.latestEntry` take `cal:`; a workout's tile reads `TrackerMetrics.deriveMetric`, not the tracker page |
| §3.6, §3.7 | `Challenge.lifecycle` and `draftBlocker` take `cal:`; `gapWords` takes `locale:`; `buildTemplate` is generic over `TemplateDraft`; `TargetKind` is in `GroupsDraft.swift` |
| §3.10 | `datasetShareLine` takes no `locale`; `challengeCardEmbed` is built; `SharePayload` has `firstRun: Bool?` |
| §5.10 | the "count" rows' goal carries `basis: count`, not `aggregation: count`; "rolling" is `period: rolling` with `rollingWindowDays` |
| §5.16 | the workout's column reads "Average heart rate and routes" |
| §5.19 | a `Badge` is data, so "a test that throws gives nil" has no form |

## Update log (2026-12-26: the web's faults, mended in both)

`../web-faults.md` §2 has each. Corrected in place: §2.0.3 and §2.8 (a window's
day that names no date, 00 C-253), §2.5 (a card's time: a day's stamp is no
time), §2.8 (`gapWords` over the figures that were read, C-252; a target in
whole things, 04 §2.12.1 for how it is typed), §2.18 (one tagline), §2.24's edit of a
target, §2.27 and §3.7 (`Groups.boardRows`, one for every board, no bar without
a figure), §5.13, §6 items 9 and 11. The tables and log rows above that name
`groupBoardRows` or `ShareBoard.tagline` are the record of what was read then.
Not changed, and the same in both: `goalPhrase`'s and `trackerTile`'s words of
item 9. The second round: one lifecycle for a challenge, by the reader's days
(fact 5, §2.6, §3.6, §5.15; `Challenge.lifecycle` is gone),
figures typed as the viewer's locale writes them (04 §2.12.1), and
`clockOf` and `stampOf`, which nothing called, are gone (§2.2).

## Update log (2026-12-26: the web's last round)

`../web-faults.md` §2. Here: `fmtDate`, `windowText`, `whenText` and
`challengeWindow` are gone (§1.14, §2.25, §3.6, §5.15; the logs above still
name them), a figure is in the reader's signs and a post's in American English
(00 C-274: §2.8's `joinedCount`, §2.18 to §2.20, whose tiles are built with
`viewer.forOthers`, §5.17), and a handle of "unknown" from the index is none
(00 C-240), so a name falls to the profile's handle or the DID.

## Update log (2026-12-28: your Bluesky follows and blocks)

`27-bluesky-graph.md` §1 is the spec (00 C-284). Here: `BskyGraph` (new; the
web's `utils/bskyGraph.js`, its rules and its words) and
`ProfilePage.unblockedToast(_:onBluesky:)`. Suite: `BskyGraphTests`.

## Update log (2026-12-31: a Discover tile says only its kind)

The owner's word on Discover (web spec §10.46): a tile says what kind of
tracker it is, with no goal and no description. Corrected in place: §1.5's
list, §2.0's note on `undefined` and `null`, §2.5 (`discoverTile` in place of
`goalPhrase` and `discoverLine`), §3.5, §5.10's vectors and §6 item 9. Gone from
the web and from `FriendsProfile`: `goalPhrase`, `discoverLine`,
`discoverParts`, and the short figure only they printed (`fmtShort`, `short`),
with the note on I-28 it carried; `DiscoverPage.Words` is gone too, and
`DiscoverPage.byline(_:)` gives a tile's foot. The verification log, the change
tables and the log rows above that name them are the record of what was read
then. Owner question I-80 (a workout's count goal on Discover) has nothing left
to ask (00 §8). Suites: `FriendsProfileTests` (`aDiscoverTileSaysOnlyItsKind`
in place of `discoverLines`, `discoverPhrases`, `goalPhrases` and
`goalPhrasesInGerman`), `DiscoverPageTests` (`whoseATileIs`),
`SocialVectorsTests`.

Corrected when `main` was merged in the same day: the web's `goalPhrase` and
`fmtShort` are back, as `main` has them. Its link previews (D-44,
`pagePreview.js`), written that day, say a tracker's goal with them, and a
merge with no conflict had left that import with nothing to find.
`FriendsProfile` still has neither: this app draws no link preview.

## Update log (2026-12-31: a Discover tile's sheet)

The owner's word the same day (web spec §10.46): a press on a Discover tile
opens the rest of what it is in a sheet, to see before copying it. New on the
web and here: `friendsProfile.js#discoverDetails`, as
`FriendsProfile.discoverDetails(_:now:cal:locale:viewer:)` and
`DiscoverDetails` (§1.5, §2.5, §3.5, §5.10). Its goal is 04's `goalRowWords`,
so it takes the clock, the locale and the units viewer that the tile no longer
does. `DiscoverPage` has the tile's name as a button (`opens(_:)`: "Run by
@jonas.bsky.social. See what it tracks") and the sheet's two words of its own
(`about`, `whoseItIs`); the rest are `RemoteTrackerWords`' (Track this too,
Tracking it, what a copy takes) and `ProfilePage.tileAction`. 13 §2.10 has the
screen, 00 C-306 where it differs from the web's. Suites: `FriendsProfileTests`
(`aDiscoverTilesSheet`), `DiscoverPageTests` (`aTilesSheet`).

## Update log (2026-12-31: `feedDetailText` is gone)

`../web-faults.md` §2. `feedItem.js#feedDetailText` printed a form's number
column that has a `scale` and no `dimension` as the integer it is stored as:
`Bench · 5 · 5 · 550` for 55 kg. Nothing in either app called it, only the
checks, so it is gone, and `FeedWords.detailText` with it (§1.2, §2.2, §3.3,
§5.7; the logs above still name them). A row's words on a card are
`friendsFeed.js#rowWords`, which was right: `Bench · 5 × 5 · 55 kg` (§2.3,
§5.8). `FeedItemTests` lost `detailText` and the rows that asked it elsewhere.
Two of those now ask `entryText`, as check-friends asks `feedEntryText`: an
item with no schema is printed as it came (`Rough legs`), and a schema with no
visibility reads as before (`Squat`). No exporter reads `feedItem.js`;
`export-trackerkit-data.mjs` was run and wrote nothing. No new rulings or
owner questions.

## Update log (2026-12-31: a window inside one month)

A web fault, mended in both (`../web-faults.md` §2). `ruleLine` wrote a
window inside one month as a bare day number and the end's whole date, which
is right only where the day comes first: en-US read "between 1 and November
20". `groups.js#dayRange` (new) says the month once, on the side the
reader's locale writes it, and `ruleLine` reads it. Here: §1.8, §2.8
(`dayRange`, `ruleLine`), §3.7 (`Groups.dayRange`), §5.13's vectors; 04
§2.0.3 and §3.2 have `DateWords.parts`. en-GB's words are as they were, so
no fixture changed. Suites: `GroupsTests` (`oneMonthWindows…`),
`JSFormatTests` (`dateWordsInTheirParts`, `patternPieces`).
