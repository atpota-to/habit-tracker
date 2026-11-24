# ios/Tools

The generators for the iOS app (00 §1.1). Each reads the web app's own files
and writes files that are committed with it. Never edit an output by hand:
change the JS, run the tool, commit both. They run with Node 22 from the repo
root, and the port never changes `scripts/`.

## export-trackerkit-data.mjs

```sh
node ios/Tools/export-trackerkit-data.mjs            # write every output
node ios/Tools/export-trackerkit-data.mjs --check    # write nothing; exit 1 if one is missing, stale or stray
node ios/Tools/export-trackerkit-data.mjs --list     # every output, its zone and its module
node ios/Tools/export-trackerkit-data.mjs --only preview,models-fixture   # some outputs, by name or by module
```

It writes the JSON the Swift package reads, so none of it is typed by hand
(05 §4.2 step 0, 00 C-57):

| Writes | Reads |
|---|---|
| `ios/Packages/TrackerKit/Sources/TrackerKit/Resources/emojis.json` | `src/constants/emojis.js` |
| `ios/Packages/TrackerKit/Sources/TrackerKit/Resources/onboarding-presets.json` | `src/constants/onboardingPresets.js` |
| `ios/Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/*.json` | `scripts/preview/fixture.mjs`, `models-fixture.mjs` below, and the `src/` modules whose answers a test compares with. That folder's `README.md` lists each file. |
| `ios/Tracker/Resources/Preview/fixture-snapshot.json` | `scripts/preview/fixture.mjs` |

**Run it** before the package's first build (the manifest declares both
resource folders), and after changing anything under `lexicons/`,
`src/constants/`, `src/utils/` or `scripts/preview/`, the fixture at the top
of `scripts/check-tracker-models.mjs`, a primitive under `src/ui/` (its
maths or its words: `design-pure.mjs` below), a small store under
`src/state/` (`store-leaf.mjs` below), `src/state/outbox.js` or
`src/state/trackerStore.js` (`store-outbox.mjs` and `store-snapshot.mjs` below), or `src/ui/tokens.css` and
`scripts/design/check-tokens.mjs` (for those two, run `export-tokens.mjs`
below as well). `--check` says whether anything moved.
Commit what changes with the JS change that caused it.

A second run changes nothing. Each output is built in its own zone and locale
(a child process with `TZ` and `LC_ALL` set, as the check scripts pin
theirs), every moment is passed in, and keys keep the order the JS gave
them. The tool stops rather than write a value JSON would change (`NaN`,
`-0`, `undefined` in a list, a `Set`).

**To add a fixture**, add a call to the module for its area in
`trackerkit-data/`, or add a module there. The tool loads every module in
that folder, so two build items never edit the same file. The header of
`export-trackerkit-data.mjs` has the whole contract; in short:

```js
// ios/Tools/trackerkit-data/scale.mjs
export default function register({ fixture, load, LONDON }) {
  fixture('scale-to-stored', async () => {
    const { toStored } = await load('src/utils/scale.js')
    const inputs = [[14.1, 1], [0.005, 2], ['', 0]]
    return { cases: inputs.map((args) => ({ args, result: toStored(...args) })) }
  }, { zone: LONDON, depth: 2 })
}
```

That writes `Fixtures/scale-to-stored.json`: the inputs and what the JS made
of them, for a Swift test to assert against. Add a line for it to
`Fixtures/README.md`.

| Module | Outputs |
|---|---|
| `trackerkit-data/contrast.mjs` | `contrast-checks.json` (what the web's contrast check prints; `export-tokens.mjs` runs this exporter too) |
| `trackerkit-data/design-tokens.mjs` | `design-tokens.json` (what `export-tokens.mjs` resolved; that tool runs this exporter itself) |
| `trackerkit-data/labels.mjs` | `labels-of-hex.json` |
| `trackerkit-data/catalogues.mjs` | `emojis.json`, `onboarding-presets.json`, `preset-fields.json` |
| `trackerkit-data/preview.mjs` | `preview-*.json`, `fixture-snapshot.json` |
| `trackerkit-data/models.mjs` | `models-fixture.json` |
| `trackerkit-data/landing.mjs` | `landing-weeks-london.json` |
| `trackerkit-data/core.mjs` | `js-core-*.json`: what JavaScript itself answers for the helpers of `Util/Core` (numbers, `Number()` / `String()` / `!!` of a JSON value, strings, URLs, `localeCompare`, `format.js`, and dates in seven time zones) |
| `trackerkit-data/small.mjs` | `js-small-*.json`: what the web's `dates.js`, `duration.js`, `num.js`, `labels.js` (of a tracker record), `constants/schemes.js` and the zone-reading half of `format.js` answer, the dates in five time zones |
| `trackerkit-data/ids.mjs` | `js-ids-*.json`: what the web's `tid.js`, `scale.js`, `spaceUri.js` and `checkin.js` answer for SHA-256 and base32, the worked-out record keys, TIDs, scaled integers and space URIs |
| `trackerkit-data/json.mjs` | `js-json.json`: what `JSON.parse` and `JSON.stringify` answer for whole and broken JSON texts, for each way of writing a number, and at each indent |
| `trackerkit-data/registry.mjs` | `js-model-registry.json`: `trackerService.js`'s `NS`, `TRACKER_COLLECTIONS`, `TRACKER_SUBSTRATES` and `buildAtUri`, and the collection `folders.js` reads out of a public record URI |
| `trackerkit-data/enums.mjs` | `js-model-enums.json`: the lists the web has for the enums no lexicon declares (`GOAL_TYPES`, `REACH_AGG_FOR_INPUT`, the share triggers, `DESTINATION`, a chart's types and what it draws of a dataset) and the ones it keeps beside a lexicon's, `kinds.js#hasActiveGoal` of whole and broken goals, and `images.js#imageCid` of whole and broken blobs |
| `trackerkit-data/records.mjs` | `js-model-records.json`: a record with every declared key set for each of the 23 record lexicons, made from `lexicons/*.json` itself, with the keys the web writes beyond the lexicons (`quicklog.js`, `charts.js`, `challenge.js`, `shareTriggers.js`), and how the web reads a key that is missing or holds something else (`engagement.js`, `game.js`, `checkin.js`, `youSettings.js`, and three readings it has inline) |
| `trackerkit-data/design-pure.mjs` | `js-design-*.json`: what the web's own primitives answer for the design system's pure half (10 §13). `js-design-metrics.json`: the radius, space, size, layer and motion tokens of `src/ui/tokens.css`. `js-design-step.json`: the rounding, clamping, printing and reading of a typed figure in `Stepper.jsx`, `AmountInput.jsx` and `CountInput.jsx`, and `Math.max` and `Math.min` of the pairs a clamp can meet. `js-design-charts.json`: what `src/ui/charts/*.jsx` and `Progress.jsx` draw and say for plain numbers. `js-design-text.json`: the words the primitives compose (initials, the clock, counts, badges, names, ordinals, the ledger's hidden words), their default words, and `toLowerCase()` of the strings a Section's action is named through |
| `trackerkit-data/model.mjs` | `js-model-app.json`, `js-model-kinds.json`, `js-model-spaces.json`, `js-model-order.json`, `js-model-builders.json`: `constants/app.js`, `features.js`, `kinds.js` and `spaces.js` whole, with every predicate of `kinds.js` over substrates and whole trackers, `policyLabel` and `spaceAcceptsCollection`; and `services/trackerService.js`: its three orders over lists with ties, and the records its writers put (`createTracker`, `updateTracker`, `logNumber`, `appendEntry`, `stripLinkedDone`, `toggleMilestone`), with `projectPercent` |
| `trackerkit-data/links.mjs` | `js-richtext-posts.json`, `js-richtext-host.json`, `js-links-og.json`, `js-links-share.json`, `js-links-permalinks.json`: `richtext.js` whole, with the posts `services/postService.js#sendComposedPost` puts; `og.js` and `appLink.js`; where `api/share.js` sends a person who opens a `/s` link; and `permalinks.js` whole |
| `trackerkit-data/analytics.mjs` | `js-analytics-*.json`: what the web's `metrics.js` and `analytics.js` answer: every function of `metrics.js` over lists of `{ date, value }` and over tracker records, the chart series, bars and calendar of `analytics.js`, its readers of whole entries, the rollup parser and evaluator, the game helpers, and both modules over two whole accounts; the date-reading files in three time zones |
| `trackerkit-data/store-leaf.mjs` | `js-store-leaf-*.json`: what the web's small stores do, one step at a time (`state/toastStore.js`, `syncStore.js`, `celebrationStore.js`, `shareStore.js`, and what `spaceStore.js` paints from its cache and writes back), each store bundled as it is and run through sequences of calls with `setTimeout`, `Date.now` and localStorage stood in for |
| `trackerkit-data/store-outbox.mjs` | `js-store-outbox*.json`: what the web's outbox and its journal do, one step at a time: `state/outbox.js` as it is, over an IndexedDB of the exporter's (`getAll` in key order by UTF-16 code unit); the journal of `state/trackerStore.js`, its source from `let writeClock = 0` to the end of `localWritesFor` run as it is; and the store bundled with its private names exported, for `retryable` over statuses, codes and the online flag, the slice maps, the refusals' words and the constants |
| `trackerkit-data/store-snapshot.mjs` | `js-store-snapshot.json`: what the web's store paints from a cached snapshot and writes back: `state/trackerStore.js` bundled with `persist` and `known` exported, run offline over a localStorage of the exporter's, `initTrackers` over each cached text (awkward ones, drawn ones and the preview account's snapshots) and then `persist()` |
| `trackerkit-data/social-basics.mjs` | `js-social-basics-moderation.json`, `js-social-basics-notifications.json`, `js-social-basics-notifications-gb.json`, `js-social-basics-profile.json`: `moderation.js`, `notifications.js` and `profile.js` whole (the second notification file is `groupByDay` again, in `en_GB`) |
| `trackerkit-data/trackers-leaves.mjs` | `js-leaves-*.json`: what the web's `connection.js`, `trackers.js`, `folders.js`, `quicklog.js`, `guardrails.js`, `entryActions.js`, `youNotifications.js`, `firstRunProfile.js` (its pure half), `emojis.js` and `landingSample.js` answer: the leaves of 05 (05 §4.2 step 1). Connections and the landing's week in two time zones |
| `trackerkit-data/trackers-catalogues.mjs` | `js-catalogues-*.json`: what the web's `constants/onboardingPresets.js`, `presetShape.js`, `emojiSearch.js`, `trackerGlyph.js` and `firstRunIdeas.js` answer: the catalogues of 05 (05 §4.2 step 2), with the trackers of the preview fixtures by the glyph each wears |
| `trackerkit-data/goals.mjs` | `js-goals-*.json`: what the web's `goals.js`, `goalText.js`, `goalForm.js` and `pace.js` answer: `deriveGoalStatus` over a table of trackers and lists of entries (every goal type, aggregation, cadence and substrate, each read at a pinned moment) and `pace.js`, both in three time zones; the goal words in `en_US`, and those that word a date or group a number in `en_GB`; the goal form whole; and all four over two whole accounts |
| `trackerkit-data/checkin.mjs` | `js-checkin-*.json`: what the web's `checkin.js` and `checkinFlowMerge.js` answer: the model's helpers, the slots, states, catch-up, hero and start of drawn check-ins, devices, records and moments, the streak, the queue and the occurrence merge; the states and streaks again in America/Santiago, where midnight is skipped and repeated |
| `trackerkit-data/checkin-flow.mjs` | `js-checkin-flow-*.json`: what the web's `checkinFlow.js` answers (unit 2h2): a drawn pool of trackers and entries read as cards, quick picks, weeks, rows and answers; the words that need no tracker, the clocks and a workout's rows; and `resolveOccurrence`, `sequenceFor`, `summaryOccurrence`, `occurrenceEntries`, `claimedOn` and `answerReading` over the preview account's variants (read from `preview-*.json`), with check-ins of the kinds they lack added |
| `trackerkit-data/time-setup-reminders.mjs` | `js-time-*.json`, `js-checkin-setup*.json`, `js-reminders*.json`: what the web's `clock.js`, `timeTracking.js` and `timeEntry.js` answer (unit 2h, its first builder), and `checkinSetup.js`, `reminders.js` and `backend/lib/push-schedule.js` (its second): the setup's words, drafts, slot walks and tracker rows, the pause words in London and Santiago, the reminder schedule, fingerprint and row, the notification's words, and the backend's moments, instants and next moments in nine zones |
| `trackerkit-data/readers.mjs` | `js-readers-*.json`: what the web's `spec.js`, `oneTap.js`, `agentInstructions.js`, `connectionForm.js` and `charts.js` answer (the readers of 05 §4.2 step 3, unit 2i): spec text written from records and read back from texts drawn with every key, case and kind of whitespace, one-tap actions at pinned moments, and the agent document's lengths, SHA-256, lists and table rows; the connection form's every export over drawn collections, samples, connections, drafts and previews; and the chart models over drawn trackers, entries, widgets and moments |
| `trackerkit-data/readers-late.mjs` | `js-readers-late-*.json`: what the web's `trackerSettings.js`, `exportData.js` and `homeLetGo.js` answer (the readers of 05 that read a project or an occurrence, unit 2i2): a tracker's settings words, goal equality and goal periods over drawn trackers at pinned moments; one tracker's CSV, the downloads' file names and texts and the whole account's document, byte for byte; and the let-go occurrences and Later over drawn records and keys, with check-home's sidebar case |
| `trackerkit-data/boards.mjs` | `js-boards-*.json`: what the web's `boardGroups.js` and `dashboard.js` answer (the boards of 05 §4.2 step 5, unit 2k): the Trackers list's groups by check-in over drawn check-ins, occurrences, device settings, entries and moments, and by folder over drawn folders, with search, the count and the folder sheet; the Board Select, a board's charts, Arrange's moves, which trackers can be charted, the chart sheet's choices and drafts, how often a goal was met, the goal lines, the calendar's columns, and a chart as a tile over drawn widgets, trackers, entries and moments and the preview account's boards |
| `trackerkit-data/leveling-dataset.mjs` | `js-leveling-*.json`, `js-dataset-*.json`, `js-journal-*.json`: what the web's `leveling.js`, `levelText.js`, `dataset.js` and `journal.js` answer: the XP table, the level curve, the badges and `deriveLeveling` over drawn accounts and two whole ones; a dataset's schema as it is edited and stored, its rows as they are typed, printed and summed, and a week's volume in two time zones; a journal's order, days, names, photos and composer, the days in three time zones and two locales; the level words also in `de_DE`, and what a dataset prints in `en_GB` |
| `trackerkit-data/games.mjs` | `js-games-*.json`: what the web's `cricket.js`, `game.js`, `gameScorecard.js` and `constants/gamePresets.js` answer: Cricket matches played turn by turn through legal and illegal throws; game trackers of every format, entry mode, result mode and scoring rule with matches played round by round, the record and head to head; the round form typed in and read back; `restoreRoundOps`; the game templates and `toDraftRoundFields`; and what of it prints a number again in `de_DE` |
| `trackerkit-data/projects.mjs` | `js-projects-*.json`: what the web's `project.js`, `completions.js` and the two number voices of `readings.js` (`fmtReal`, `fmtShort`) answer: drawn projects' steps resolved against a pool of linked trackers (some left out, some not loaded), their order, progress, notes, warnings and span; raw step lists ordered; accounts whose entries change step by step, with each snapshot and the completions between; and the number voices in `en_US` and again in `de_DE` |
| `trackerkit-data/kept-page.mjs` | `js-kept-page-*.json`: what the web's `kept.js`, `ownRecords.js` and the head of `trackerPage.js` (its lines 1 to 289) answer: the visibility words, the Goal row with the period a figure counts over, the check-ins that ask for a tracker, a foreign copy, a list's words and the head's day words of drawn trackers; `missingState` and `ownRecordsState` of every store state and `remoteReadFailure` of errors of every kind; and the benchmark, the kept days, the week's words and the ledger of drawn accounts in London and America/Santiago and of single trackers |
| `trackerkit-data/project-steps.mjs` | `js-project-steps-*.json`: what the web's `projectSteps.js` answers: step titles held to the lexicon's limits and the goal label a linked step's line rewrites; drawn projects' steps, counts, finish-by words and pace against a pool of linked trackers (some left out, some not loaded) at several moments; the trackers a step may link to from a public project and from two spaces; and drawn sequences of draft edits |
| `trackerkit-data/feed-item.mjs` | `js-feed-item-*.json`: what the web's `feed.js` and `feedItem.js` answer: the day-grouped feed, your own items through the privacy gate with every option, and one entry's row, over check-social-models' account and drawn ones; the words of drawn rows in `en_US` and, for the figures, `de_DE`; someone's records read cold, items back into entries, discovery rows and the running clock |
| `trackerkit-data/shell.mjs` | `js-shell-paths.json`, `js-shell-transitions.json`, `js-shell-gate.json`, `js-shell-words.json`, `js-shell-auth.json`: `app/nav.js`'s pure half with the gate's and the boot screen's reading of an address and the redirects of `app/routes.jsx`; `pageTransition.js`; `gate.js`; `syncWords.js`, `overlays.js`, `keyboard.js` and `theme.js`; `screens/auth/authWords.js` and `config/pdsHosts.js` |
| `trackerkit-data/value-types.mjs` | `js-value-types.json`: `services/referralService.js`'s ladder (its constants, `REFERRAL_TIERS`, and `referralTier`, `nextReferralReward` and `referralPerks` of each count), an actor as `bskyService.js#searchActorsTypeahead` and `friendsService.js#loadBskyFollows` map one, a challenge row as `challengeService.js#loadOpenChallenges` lists it, the running clock as `state/trackerStore.js` leaves it in its snapshot after each way of making or changing one, and which of 44 keys a `Map` and `startsWith` call the same and a prefix |
| `trackerkit-data/callback.mjs` | `js-callback-query.json`: `oauth-client-backend.js#readCallbackQuery` over searches and whole addresses, with `CALLBACK_PARAMS` (the sign-in trip's parameters, 03 §5.16) |
| `trackerkit-data/bff.mjs` | `js-bff-client.json`: `oauth-client-backend.js#BackendOAuthClient` run step by step over a fake window, storage, navigator and fetch: each call's requests, answer, state, saved keys and reported statuses (03 §5.1, §5.2), and the login address as `signIn()` writes one |
| `trackerkit-data/identity.mjs` | `js-identity.json`: `utils/appViewService.js`, `plcDirectoryService.js` and `didResolver.js` over a fake localStorage and fetch: the hosts read and written, the addresses they build, `extractPdsEndpoint` of whole and broken DID documents, getProfiles' query, and each resolver call's requests, answer or error (with `trackerPage.js#remoteReadFailure` of it), the handle cache across calls (03 §5.1, §5.13) |
| `trackerkit-data/postgrest.mjs` | `js-postgrest.json`: the installed `@supabase/supabase-js` and `postgrest-js`, made as `services/supabase.js` makes the client and handed a fake fetch: the address and headers of every query `src/services/` makes and of drawn ones, and each read's requests, waits between retries and answer (03 §2.6, §5.4) |
| `trackerkit-data/services-repo.mjs` | `js-services-repo.json`: `services/trackerService.js` over an agent that answers from a script, with the clock pinned: each loader's calls and answer over odd pages, loadAllTrackers with failing substrates and onError, the six singletons over each kind of answer and failure, the writers' calls and answers, and runs of mutateProject and toggleMilestone started at once (03 §2.8.1, §5.5) |
| `trackerkit-data/services-post.mjs` | `js-services-post-connection.json`, `js-services-post.json`: `services/connectionService.js` and `services/postService.js` over an agent that answers from a script and a `fetch` that answers from the row, with the clock pinned: listForeignRecords over odd pages and its page cap, listRepoCollections, previewConnection's count and days, fetchSampleFields with its key order kept; and sendComposedPost and createBskyPost, each post's OG image fetch, upload and put (03 §2.8.3, §2.8.4, §5.7, §5.8) |

`core.mjs` reads `src/` less than the others do: most of its answers come from
the engine (`Math.round`, `toFixed`, `Date`, `localeCompare`,
`URLSearchParams`), so they move with the Node version, not with the app: the
committed files were written with Node 22.23.5 (ICU 78.3, CLDR 48, tz 2026e,
Unicode 17), and another Node may word a date, order a symbol or date an old
change of clocks differently. Its cases are a list of awkward inputs plus
draws from a seeded generator, never `Math.random` or the clock, so a second
run still changes nothing.

`small.mjs` only asks what the Swift port is meant to answer as the JS does.
Where the port is narrower on purpose (a day key is exactly `YYYY-MM-DD`, a
timestamp names a real calendar day, initials are taken by character), the
input is left out, and the exporter stops if one slips in: each list of text
that is no date is checked against V8 first. It exports its `builders`, each
taking a `scale`, so a larger comparison can be written to a folder outside
the repository and read from there (`Fixtures/README.md`).

`json.mjs` reads nothing of `src/`: every answer is the engine's own
`JSON.parse` or `JSON.stringify`. `registry.mjs` takes the one expression
`folders.js#collectionOf` reads a public URI with out of that file's text
(the function is private), and stops if it is no longer there or no longer
agrees with `isChallengeUri`.

`model.mjs` runs `trackerService.js`'s writers as they are: each is handed an
agent that keeps the record it is asked to put, with the clock pinned
(`atClock`), so a row is the record the web would have written. The module
keeps `stripLinkedDone` and its newest-first comparator to itself; the first
is reached through `mutateProject` and the second through the loaders, and
the exporter stops if two loaders sort differently. `toggleMilestone`'s
mapper is watched through the list it maps: the project's steps are handed
over in a list whose own `map` keeps what the mapper returned. It also stops when
`app.js`, `features.js`, `kinds.js` or `spaces.js` exports a name it does
not read, so a new constant or predicate cannot go unported unnoticed.

`links.mjs` runs `api/share.js` as it is: the handler is handed a `Request`
for `<origin>/s?<query>` and the address it sends a person to is read out of
the page's `location.replace(…)`. The exporter stops if that address is ever
not a path on the page's own site, or keeps one of a sign-in's parameters:
the rule 06 §2.21 ports is checked on the web's side too. `og.js` and
`appLink.js` read the page's origin, so each row is built with `window`
pinned to that origin and taken away again; the one line that strips
`VITE_APP_URL` is read out of `appLink.js`'s text, since `import.meta.env`
cannot be set from Node. `sendComposedPost` is given an agent that keeps the
record it is asked to put. `hostOf` is `new URL(x).host`, so its rows move
with the Node version (22.23.5, ada 2.9.2), not with the app. The module
also exports `build(name, { load, fail, times, seed })`, which no file is
written from: it gives the same rows with `times` as many draws, for a
comparison too large to commit (the header of `JSLinksFixture.swift` says
how the Swift suites read one).

`social-basics.mjs` stops when `moderation.js`, `notifications.js` or
`profile.js` exports a name it does not read, so a new function cannot go
unported unnoticed. It also stops on a timestamp that only V8's older parser
reads (a bare `0` or `2026` is a year to it), since `JSDate.parse` takes the
ISO forms alone. Where the JS cuts a snippet inside a surrogate pair, the row
holds the text without the lone half and says so (`lone`). A profile row
whose record holds a name, a bio, an avatar or a banner of the wrong kind
holds two answers: the JS's own (`js`), and its answer for the record as a
typed lens reads it (`r`), which is the one the Swift port gives. Like
`links.mjs` it exports `build(name, { load, fail, times, seed })` for a
comparison too large to commit (`JSSocialBasicsFixture.swift` says how the
suites read one); run the `-gb` file's build with `LC_ALL=en_GB.UTF-8`.

`trackers-leaves.mjs` stops when one of its ten modules exports a name it
does not read. It keeps out, and stops on, the inputs the port answers
differently on purpose: a timestamp only V8's older parser reads (the rows
that show the difference are marked `v8`), and a path that reads what a
value inherits or a character of a string (marked `beyond` in `paths`), since
`Connections.getByPath` reads keys, items and `length` alone. A day whose
derived figure no record can store is listed under `left`. `quicklog.js`
names a new folder with `generateRkey()`, which reads the clock: the rows
write those ids `new0`, `new1`, in the order they were made. Its last five
arrangements name URIs that differ only in how one character is spelled,
written with escapes so that nothing which normalizes the module's text can
turn one spelling into the other; a larger run draws from one such pair
too. `deleteEntry` is handed store calls, a toast and a confirm that record
what they were told, and each toast is then handed to
`state/toastStore.js#pushToast` itself, with `setTimeout` stood in for while
it runs, to read how long the web keeps it up; the module stops if
`deleteEntry` shows a toast that stays, which the port has no way to ask
for.
The landing's week is compared by a digest (SHA-256 of its JSON with every
object's keys sorted), so hundreds of moments cost a line each. It exports
`build(name, { load, fail, times, seed })` and `zoneOf(name)` for a
comparison too large to commit (`JSLeavesFixture.swift` says how the suites
read one); run each file's build with `TZ` set to its zone.

`trackers-catalogues.mjs` stops when one of its five modules exports a name
it does not read. `buildPresetFields` and `generateRkey` read the clock
themselves, so the module pins it (to 05's moment, 20:20 on 18 October 2026
in London, the one `preset-fields.json` is built at) while they run, and
leaves out the ids they make at random. It stops if `buildPresetFields`
throws on a drawn preset, since the port does not throw: a list key that is
no list, or a deadline that is no date, is kept out of the draws. A goal
target that is no number is NaN in the JS, which JSON cannot hold; the row
says `nanTarget` and leaves the key out. For the glyphs it gathers the
preview's trackers the way `scripts/check-glyphs.mjs` does (every variant of
the account, its space, the people around it) and stops if a check-in card's
kind changes a tracker's glyph, or if a name pattern has another flag than
`i`. The `patterns` rows are not `trackerGlyph.js`'s: they are small
patterns in the syntax its ten are written with, each run by the engine
against a list of texts, to hold the port's own matcher to V8. It exports
`build(name, { load, fail, times, seed })` for a comparison too large to
commit (`JSCataloguesFixture.swift` says how the suites read one).

`analytics.mjs` stops when `metrics.js` or `analytics.js` exports a name it
does not read. It only asks what the Swift port is meant to answer as the JS
does: a day key is `YYYY-MM-DD` or text V8 reads no date in, a list of
`{ date, value }` holds numbers, a timestamp is in a form `JSDate.parse`
reads. And it never asks what the JS does not answer: `habitStreak` and
`forgivingStreak` do not return for a target below 1, nor when their walk
reaches the day after one a zone skipped whole (Pacific/Apia, 31 December
2011), so a list with an entry on such a day is read by the week. Where the
JS reads the clock itself the clock is pinned (`atClock`). It exports its
`builders`, each taking a `scale`, for a comparison too large to commit
(`Fixtures/README.md`).

`goals.mjs` stops when `goals.js`, `goalForm.js`, `goalText.js` or `pace.js`
exports a name it does not read. Like `analytics.mjs` it only asks what the
Swift port is meant to answer as the JS does, and stops on an input that is
not one: a number entry that holds no number where the goal engine reads it
through `metrics.js`, a dataset goal's key that is not a string and still
matches a field, a word looked up in a table that names a member of
`Object.prototype` (a frequency of `constructor`), a deadline that is a date
to V8 in a form `JSDate.parse` does not read, a record the JS throws on.
A streak whose walk would reach the day after one a zone skipped is read by
the week, as in `analytics.mjs`. `trackerSettings.js#goalScaleOf` and the
unit of `goalMeasure` are read beside the goal words, since `GoalText` ports
them (04 §2.10.5). It exports its `builders`, each taking a `scale`, for a
comparison too large to commit (`Fixtures/README.md`); the en-GB words are
built with `LC_ALL=en_GB.UTF-8`.

`boards.mjs` stops when `boardGroups.js` or `dashboard.js` exports a name it
does not read, and on a case the JS throws on. It never reads the clock:
every moment is passed in, and `draftFields`, whose JS asks `hasGoalLine` at
`new Date()`, runs with the clock pinned. It draws no `health` link (the web
knows none, and the port reads one on purpose, 00 C-8) and no entry whose
`date` is not a day key. It exports `build(name, { load, fail, atClock,
times, seed })` for a comparison too large to commit
(`JSBoardsFixture.swift` says how the suites read one); run it with
`TZ=Europe/London`.

`checkin.mjs` stops when `checkin.js` or `checkinFlowMerge.js` exports a
name it does not read, and on a timestamp only V8's older parser reads
(`JSDate.parse` takes the ISO forms alone). It never reads the clock: every
moment is a day and a clock in the file's zone, drawn near the boundaries
the model has (a slot's time, the catch-up's noon, midnight, a started
occurrence's hour of grace). It checks in the JS what a slot holds
by construction (its check-in, kind and rkey) and leaves it out of the
rows, and writes a record a slot holds as its place in the list the case
was handed, since the JS hands back the very object. It keeps the two
spellings of é out of the keys of one entries table, since a Swift
dictionary takes them for one key. It exports
`build(name, { load, fail, times, seed })` and `zoneOf(name)` for a
comparison too large to commit (`JSCheckinFixture.swift` says how the suites
read one); run each file's build with `TZ` set to its zone.

`leveling-dataset.mjs` stops when `leveling.js`, `levelText.js`,
`dataset.js` or `journal.js` exports a name it does not read, when `XP` has
other keys than `XPWeights` holds, and when a badge's test reads more than
one stat or is not "at least a number": the Swift `Badge` is that stat and
that number, found here by asking the test. It only asks what the Swift
ports are meant to answer as the JS does, and stops on an input that is not
one: a field, a rollup or a cell whose `key` is not a string, or a field
keyed by a member of `Object.prototype`; a `date` that is not a string where
a day is read from it; a timestamp that is a date to V8 in a form
`JSDate.parse` does not read; a typed figure JSON cannot hold once stored; a
flag in a choice field; XP past 2^53; a record the JS throws on. An account's
state is cloned before it is handed over, so every record is an object of
its own, as in the store (the JS counts a `date` that is a list once for
each record that holds one). `deriveLeveling` is always given its `now`, so
nothing reads the clock. The two whole accounts are read as `goals.mjs`
reads them. It exports `names`, `zoneOf`, `localeOf` and `build(name, {
load, fail, times, seed })` for a comparison too large to commit
(`Fixtures/README.md`).

`games.mjs` stops when `cricket.js`, `game.js`, `gameScorecard.js` or
`constants/gamePresets.js` exports a name it does not read, or when
`readingOf` is no longer `matchReading`. Like the others it only asks what
the Swift ports are meant to answer as the JS does, and stops on an input
that is not one: a round column whose `key` is not a string, a cell keyed by
a list, a round's `index` that reads as NaN, `rounds`, `fields` or
`oppFields` that are no list, an entry's `opponent`, `date`, `createdAt` or
`startedAt` that is not a string, a result that names a member of
`Object.prototype`, two rounds `restoreRoundOps` compares whose cells differ
only in the order of their keys, a stored figure JSON cannot hold, a text cut
inside a surrogate pair, an editor row whose words are not strings, a
`rating` object holding another key, a scale with a fraction where
`detailOf` prints its step. The game templates' factories and
`toDraftRoundFields` mint row ids with `tid.js#generateRkey`, which runs with
the clock pinned; each id made is written as `#` and its place in the order
made, so a second run writes the same bytes. `scoreScale` is written as
`clampScale` reads it, and `scoreWord` and `totalUnit` as their text, which
is what every reader of them takes (04 §2.19.2). It exports `names`,
`zoneOf`, `localeOf` and `build(name, { load, fail, times, seed })` for a
comparison too large to commit (`Fixtures/README.md`).

`projects.mjs` stops when `project.js` or `completions.js` exports a name it
does not read (it reads `readings.js` for `fmtReal` and `fmtShort` only, the
rest being unit 2g2's). It only asks what the Swift ports are meant to answer
as the JS does, and stops on a `null` step where `resolveMilestones` reads
one, which the JS throws on; its dates are in the forms both V8 and
`JSDate.parse` read, or are no date to either. `projectSteps`,
`projectProgress` and `completionSnapshot` hand the goal engine no moment, so
each runs with the clock pinned to its case's (a local `pinned`, as
`games.mjs` has its own); the moment is written beside it. It exports
`names`, `zoneOf`, `localeOf` and `build(name, { load, fail, times })` for a
comparison too large to commit (`Fixtures/README.md`); the de-DE file is
built with `LC_ALL=de_DE.UTF-8`.

`kept-page.mjs` stops when `kept.js`, `ownRecords.js` or `trackerPage.js`
exports a name it does not read (it reads the head of `trackerPage.js`, and
names the rest, `heroModel` to `mainAction`, as unit 2k2's). `lastDayWord`
is private: its source is cut out of `trackerPage.js` and run with the
module's own imports, and the run stops when it is no longer there as
written or calls something else. A project's linked steps are judged by the
goal engine, which `kept.js` hands no moment, so every `kept.js` call runs
with the clock pinned to its case's `now` (a local `pinned`), and
`project.js`'s warnings are held back (`KeptTests` checks them by hand). It
only asks what the Swift ports are meant to answer as the JS does; the list
of what it leaves out is at the top of the module. It exports `names`,
`zoneOf` and `build(name, { load, fail, times })` for a comparison too large
to commit (`Fixtures/README.md`); run each file's build with `TZ` set to its
zone.

`project-steps.mjs` stops when `projectSteps.js` exports a name it does not
read or changes its limits (100 steps, 200 clusters, 400 bytes). It only asks
what the Swift port is meant to answer as the JS does; the list of what it
leaves out is at the top of the module. `stepsModel` without a `ctx.now` and
`paceLine`'s progress hand the goal engine no moment, so each runs with the
clock pinned to its case's (a local `pinned`), and the moment is written
beside it. It exports `names` and `build(name, { load, fail, times })` for a
comparison too large to commit (`Fixtures/README.md`); run it with `TZ` set
to Europe/London.

`feed-item.mjs` stops when `feed.js` or `feedItem.js` exports a name it does
not read. It builds each account's `entriesByTracker` in the trackers' order
and stops when one is not, so the one order the port cannot copy (06 §6 item
7) is never asked about. A text that holds half of a surrogate pair is
written without it and marked `lone`. It exports `names`, `localeOf` and
`build(name, { load, fail, times })` for a comparison too large to commit;
build each file with `TZ` set to Europe/London and `LC_ALL` to its locale.

`shell.mjs` reads three things Node cannot import, from their text.
`BootScreen.jsx#shapeOf` (private, in a JSX file) is evaluated unchanged
against its real imports, with the places of that file's `PLACES`. The route
table of `routes.jsx` is read path by path, in its order, and React Router's
own `matchRoutes` then says which route an address draws, so
`RouteParser.redirect` is held to the router and not to a second reading of
its rules. The five paths `nav.js`'s movers write inline are read from its
source. The module stops if any of the three is no longer there as it reads
it, if `nav.js` exports a `*_PATH` it does not know, or if the route table
changes size. `overlays.js` and `keyboard.js` keep state, so each script and
each run of presses imports its own copy (a query string on the URL);
`keyboard.js` is run against a fake `document`, as check-shell runs it, and
`theme.js#resolveTheme` against a fake `matchMedia`, both taken away again.
`returnPathFor` is `new URL(path, origin)` underneath, so its rows move with
the Node version (22.23.5, ada 2.9.2). Like `links.mjs` it exports
`build(name, { load, fail, times, seed })` for a comparison too large to
commit (`JSShellFixture.swift` says how the suites read one); with `times`
above 1 the gate's rows are every combination.

`value-types.mjs` runs each service as it is. `services/supabase.js` reads
`import.meta.env`, which Node does not have, so a service that imports it is
bundled with esbuild and that one module replaced (as
`scripts/check-referrals.mjs` loads `referralService.js`): by no AppView for
the ladder and the follow list, and for `loadOpenChallenges` by one that
answers each query from the module's own rows. `fetch` is stood in for while
a Bluesky read runs and put back after. The exporter stops if the ladder
loses an export it reads, if the follow list stops leaving out an actor with
no `did`, or if `loadOpenChallenges` lists other rows than the ones the
module holds as open. For the clocks it runs `state/trackerStore.js` the way
`scripts/check-shell.mjs` does, bundled with its outbox in memory, with a
`Map` for localStorage, a PDS that holds only the timer record a step puts
there, and the clock pinned by `atClock`; it stops if a step leaves no clock
in the snapshot, or one that is not the state's and
`exportData.js#exportDocument`'s. The keys are written with escapes, so the
list is ASCII and no editor can turn one spelling into another. It needs the
root's `npm install` and nothing else.

`callback.mjs` calls `oauth-client-backend.js#readCallbackQuery` as it is
(the module loads in Node: only the client's constructor reads
`import.meta.env`), so run the tool after changing that file too. A row of
`urls` is the function over
`new URL(url).search`, as `initialize()` calls it, with the address it
would leave the page on. It stops at a search Node's `URLSearchParams`
reads other than the URL standard does (the corner `core.mjs` leaves out of
its own rows) and at an address the URL parser respells outside its query,
so every row is one a browser and the Swift port agree to be asked about.
It exports `build(name, { load, fail, times, seed })` for a comparison too
large to commit (`CallbackQueryTests` says how it reads one).

`bff.mjs` runs the web's backend client itself. It bundles
`oauth-client-backend.js` with esbuild, twice: with `VITE_BACKEND_URL` set
and with it empty (as `scripts/check-shell.mjs` bundles it; the
constructor reads `import.meta.env`, which Node does not have). Each
scenario is one browser with `localStorage` seeded (the tokens, the
pointer, the profile cache) and `window`, `navigator`, `fetch` and
`setTimeout` stood in for while it runs, and a new client for each page it
loads (a sign-in's return, and the reload after a sign-out, as on the
web); `fetch` answers from the step's
list, or from a seeded draw by the path asked for, and keeps each request.
A step is one call (`initialize`, back from a sign-in with a nonce the
browser holds, `revalidate` once or twice at once, `proxyCall`,
`readSpace`, `agent.uploadBlob`, `signOut`), written with what it sent,
what it answered, the client's fields, the three kinds of saved key and
every status its listener was handed, once the session check a proxy call
may start without waiting for has ended. The module's header lists what it
leaves out and stops at: the calls and answers where the port differs on
purpose (an upload with no session, a body that is the JSON `null`, a
`code` every JS object has). It exports `build(name, { fail, times, seed })`
for a comparison too large to commit (`BFFClientTests+Differential.swift`
reads one from the folder `TRACKERKIT_BFF_FIXTURES` names). It needs the
root's `npm install` (esbuild) and nothing else; run the tool after
changing `oauth-client-backend.js`.

`identity.mjs` imports the three modules as they are (they read the
globals `localStorage` and `fetch` at each call), with a fresh instance of
`didResolver.js` for each scenario, so each has its own handle cache.
`fetch` answers from the step's list, or from a seeded draw by the address
asked for, and keeps each address; like the real one it throws a TypeError
for a text the URL parser refuses, before anything is sent. The module's
header lists what it leaves out and stops at: the values the port reads as
typed where the JS hands on what it found, and an address the URL parser
respells (a TypeError the JS throws reading a DID document is in: the port
throws a URLError there too). It exports
`build(name, { load, fail, times, seed })` for a comparison too large to
commit (`IdentityTests` reads one from the folder
`TRACKERKIT_IDENTITY_FIXTURES` names). It needs nothing beyond Node; run
the tool after changing those three modules or `trackerPage.js`.

`postgrest.mjs` imports `@supabase/supabase-js` from the root's
`node_modules` (it brings `postgrest-js` with it) and writes both versions
into the fixture, so a bump of either makes `--check` fail until the file
is written again and the suites have run against it. The client is made
with `createClient(url, anonKey, { db: { schema: 'trackerapp' }, global: {
fetch } })`, as `services/supabase.js` makes it, and asked for a session
once before anything is recorded (its auth half starts timers the first
time). While a read runs, `setTimeout` keeps each wait and runs at once,
and the module stops if the waits are not one fewer than the requests. It
exports `build(name, { fail, times, seed })` for a comparison too large to
commit (both suites read one from the folder
`TRACKERKIT_POSTGREST_FIXTURES` names). It needs the root's `npm install`
and nothing else; run the tool after a change to either package.

`services-repo.mjs` imports `trackerService.js` as it is and hands each
call an agent of the shape `oauth-client-backend.js#_buildAgent` gives
one, answering from a script by method and collection, so the six reads
`loadAllTrackers` makes at once take the same answers whichever way they
interleave. The module stops if an answer is left unused or a call has
none. A TID a writer draws is written as a name of its own: the clock goes
on from every TID the process drew before. It exports
`build({ load, atClock, fail, times, seed })` for a comparison too large to
commit (`TrackerServiceTests` reads one from the folder
`TRACKERKIT_SERVICES_REPO_FIXTURES` names). Run the tool after a change to
`trackerService.js`, `tid.js` or `spaceUri.js`.

`services-post.mjs` does the same for `connectionService.js` and
`postService.js`, with the same rule for unused answers, except where a
call's coming or not is what a row tests (where a listing stops, whether a
post reaches its upload and its put): what no call took is taken out of the
row's script. A post's card image is fetched from a `fetch` the row
answers, and its five-second race runs with a `setTimeout` that fires at
once for a `slow` image (whose fetch never answers) and never for any
other, so no row waits five seconds. It exports
`build({ load, atClock, fail, times, seed })` (`ConnectionServiceTests` and
`PostServiceTests` read the two files from the folder
`TRACKERKIT_SERVICES_POST_FIXTURES` names). Run the tool after a change to
`connectionService.js`, `postService.js`, `connection.js`, `richtext.js`
or `tid.js`.

`design-pure.mjs` reads a primitive where its answer comes out. A primitive
keeps its maths and its words inside the component, so the module bundles
`src/ui` with esbuild (as `export-icons.mjs` bundles `icons.jsx`), renders
each component with React's server renderer and reads the static markup
back: an `aria-label`, a hidden span, a bar's height, a polyline's points.
What a primitive exports is called as it is (`initialsOf`, `formatElapsed`,
`countShows`, `badgeText`). What runs only on an event is taken from the
file's text: `decimalsOf`, `clamp`, the reading of a typed draft and the
filter on a keystroke, which `Stepper.jsx`, `AmountInput.jsx` and
`CountInput.jsx` each carry a copy of. The module stops if one is no longer
there, or if the three no longer agree where `StepValue` follows one rule,
and it stops if a component no longer renders what a row reads (a name, a
column for each value). The metrics are every declaration of five
`/* @group */` blocks of `tokens.css`; one written a way the module does not
read (a new unit, a `calc()`) stops it. Two of its lists are the engine's
own answers and not a primitive's: `mathMaxMin` (`Math.max` and `Math.min`,
which `clamp` holds a value with), and `lower` with `finalSigma`
(`toLowerCase()`, which a Section's action is named through, and which
moves with the Unicode version Node carries, as `core.mjs`'s answers do). A double a component is handed is
written as its bits, so the Swift suites build each input exactly. It needs
the root's `npm install` and nothing else.

`ids.mjs` gives `tid.js#generateTid` its clock and its random draw: each
sequence imports its own copy of the module (a query string on the URL) with
`Math.random` and `Date.now` pinned for that call only. `tid.js` keeps its
base32 private, so the exporter takes that one function out of the file's
text, and stops if it is no longer there or no longer agrees with
`deterministicRkey`.

**The app's preview file.** `ios/Tracker/Resources/Preview/fixture-snapshot.json`
is the snapshot of the default (`artboard`) account and nothing else, so it
decodes as a `StoreSnapshot` (00 §3.15). It is built at 20:20 on 18 October
2026 in Europe/London (`2026-10-18T19:20:00.000Z`), the moment and zone
`PreviewFixture` pins. Its `preferences.theme` is `system`, where the
harness's default is `light`: the loaded record wins over the device's
appearance (10 §3.6), so a `#Preview` or a `-fixture` run can be seen in
light and in dark. It holds no device state. A check-in's clock times and
Later stay on the device (D-1); they are `device` in the test fixtures.

A preview that needs them, or another variant, adds an `appPreview` output
to `trackerkit-data/preview.mjs`. Its name starts with `fixture-`: the app's
folder is synchronized, so every file in it is bundled, and `ios/project.yml`
leaves `fixture-*.json` out of Release (00 §1.3 edit 8). The tool refuses
any other name.

## models-fixture.mjs

Lines 95 to 305 of `scripts/check-tracker-models.mjs`, copied verbatim: the
bench's fixture (a pinned Saturday, 16 trackers and their entries), which is
local to that script (00 C-57). `trackerkit-data/models.mjs` imports it and
writes `Fixtures/models-fixture.json`.

Never edit the copied lines. When the bench's fixture changes, the exporter
stops and says so: copy the lines between the two markers again, correct the
line numbers in the header, and run the tool.

## export-icons.mjs

```sh
node ios/Tools/export-icons.mjs            # write every output
node ios/Tools/export-icons.mjs --check    # write nothing; exit 1 if one is missing, stale or stray
node ios/Tools/export-icons.mjs --list     # every glyph, its stroke width and its image set
```

It writes the 20 tracker glyphs as template vector assets (10 §7), so a
tracker wears the same line glyph on iOS as on the web. Every other icon is
an SF Symbol and has no asset (I-27).

| Writes | Reads |
|---|---|
| `ios/Tracker/Resources/Assets.xcassets/Icons/Icon-<name>.imageset/Icon-<name>.svg` | `src/ui/icons.jsx`: how `Icons.<name>` is drawn |
| `…/Icons/Icon-<name>.imageset/Contents.json`, `…/Icons/Contents.json` | `src/utils/trackerGlyph.js`: `TRACKER_GLYPHS`, the names a tracker can wear |

**Run it** after changing either file. `--check` says whether anything
moved, and names anything under `Icons/` the tool does not write. Commit what
changes with the JS change that caused it.

The names are `TRACKER_GLYPHS`, which are TrackerKit's `GlyphName` cases, and
the app's `ConceptIcon` has a case for each, so the asset for a glyph is
`Image("Icon-\(name)")`: `Icon-run`, `Icon-yesNo`. `Icons/` is a plain group
(no namespace). Each image set holds one universal vector with Preserve
Vector Data on and Render As set to Template Image, so a view tints it and
draws it at any size.

Each svg is what React renders for `Icons.<name>` at size 24 with no other
prop (the glyph's default stroke width, round caps and joins, a part's own
stroke width where it has one), made to stand alone: the `xmlns` is added,
`currentColor` becomes `#000`, and `aria-hidden` and `focusable` go. The tool
bundles `icons.jsx` with esbuild, as the check scripts bundle JSX, so it
needs the root's `npm install` and nothing else.

A second run changes nothing: nothing in it reads the clock, the zone or the
locale. The tool stops rather than write a glyph an asset catalog would not
draw as a browser does (one off the 24 grid, an element that is not a basic
shape, text, a `class` or a `style`).

In a browser each file draws pixel for pixel what the web's own svg draws.
What Xcode's asset compiler makes of them has not been seen: look at the
glyphs on the first Mac build (10 §7 has the fallback if the strokes render
poorly).

## export-tokens.mjs

```sh
node ios/Tools/export-tokens.mjs            # write every output
node ios/Tools/export-tokens.mjs --check    # write nothing; exit 1 if one is missing or stale
node ios/Tools/export-tokens.mjs --list     # every token, role and composite, light and dark
node ios/Tools/export-tokens.mjs --browser  # write nothing; compare with what Chromium computes and draws
node ios/Tools/export-tokens.mjs --self-test  # write nothing in the repo; hold the tool to its own rules
```

It writes the app's colours from the web's token file (10 §3.2 to §3.5), so
no colour in Swift is typed by hand and the contrast tests read the numbers
the app draws with.

| Writes | Reads |
|---|---|
| `ios/Packages/TrackerKit/Sources/TrackerKit/DesignTokens/NeutralTokens.swift` | `src/ui/tokens.css`: every colour token on `:root` and `:root[data-theme="dark"]` that is not a label's (61), and the one colour in each of four `--shadow-*` tokens |
| `ios/Packages/TrackerKit/Sources/TrackerKit/DesignTokens/LabelTokens.swift` | `src/ui/tokens.css`: the `--l-*` roles (15) for each label (7) in both themes, and `--solid-ring-w` |
| `ios/Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/design-tokens.json` | the same values as the tool resolved them, and the mixed colours of 10 §3.4 |
| `ios/Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/contrast-checks.json` | `scripts/design/check-tokens.mjs --verbose`: what the web's own contrast check prints for the same `tokens.css` |

**Run it** after changing `src/ui/tokens.css`, or a `color-mix()` line the
tool's `COMPOSITES` list follows. `--check` says whether anything moved, in
all four files. Commit what changes with the CSS change that caused it, then
run `swift test`: `ContrastTests` is the port of the web's own contrast
check, and it holds the Swift constants to the first fixture and its own
ratios to the second.

Both fixtures are written by `export-trackerkit-data.mjs`, which owns that
folder (00 C-57): `trackerkit-data/design-tokens.mjs` returns this tool's
`fixtureValue()`, `trackerkit-data/contrast.mjs` runs the web's check, and
this tool runs those two exporters (`--only design-tokens,contrast-checks`)
after it has written the Swift. So one run of either tool leaves both
current, and `--check` of either sees a stale one. A change to the pair list
in `scripts/design/check-tokens.mjs` alone moves only `contrast-checks.json`;
either tool writes it.

**What it resolves.** The cascade is read the way
`scripts/design/check-tokens.mjs` reads it: a scope is the root's
declarations for a theme plus a label's roles, and `var()` is resolved
inside it. A colour is a hex, `rgb()`/`rgba()`, `transparent` or
`color-mix(in srgb, …)`, mixed as a browser mixes it (premultiplied, the
shares normalised). The arithmetic is exact, in fractions of whole numbers:
a mix that lands on .5 is a tie and rounds half up, where a double can land
a hair under it and lose a step. A token has to come out as whole channels
and a short decimal alpha, or the tool stops. Tokens keep the order
`tokens.css` gives them, and each constant's doc comment is the comment the
CSS has on its line.

No colour is passed over without a word. The tool stops, naming the token,
at a colour spelled a way it does not read (`hsl()`, `oklch()`, `color()`,
a named or system colour, `currentcolor`, a hex of the wrong length), at a
token that is a colour in one theme only, at a token only the dark block
declares, at a label's own token (`--brick-…`) that no `--l-*` role reads,
and at a shadow of 10 §3.5 that holds such a colour. `--browser` asks
Chromium the same of every custom property on the root, for what the tool's
list of spellings does not know.

- A token that names one other token in both themes (`--paper`,
  `--placeholder`, the `--kbd-*` and `--night-*` names, `--focus`) is written
  as that token under another name, not as a second value.
- The labels are `TrackerLabel`'s cases (`Util/Labels.swift`), which is
  written by hand. A label that `tokens.css` adds or drops stops the tool:
  change the enum and the tool's `SWIFT_LABELS` together.
- **Composites** (10 §3.4) are not in `tokens.css`: the module CSS mixes
  them where it draws. `COMPOSITES` holds each one as the CSS the web
  stacks, top first, and the tool stops if the module file it names no
  longer has that `color-mix()` word for word. The Swift function
  `LabelTokens.composite` (`DesignTokens/Contrast.swift`) is written by
  hand and tested against the fixture's table, so a change here is a change
  there and in the spec's table.

A second run changes nothing: nothing in it reads the clock, the zone or
the locale.

**`--browser`** needs Playwright, which is not in `package.json` (a global
`playwright` or a local `playwright-core`, as the preview harness finds
it). It asks Chromium four things and exits 1 if one fails:

0. whether any custom property on the root is a colour the tool holds no
   token for (each is tried as a `color` and as a `background-color`; one
   that is not a colour is invalid there and falls back);
1. what the cascade computes for every token and role in both themes
   (`getComputedStyle`), which must equal the tool's value;
2. what each `color-mix()` layer of a composite computes, which must equal
   the tool's mix to the six places Chromium prints. No layer today mixes a
   translucent token. One that did would differ by up to about 2e-3 on a
   scale of 0 to 1: Chromium keeps a comma-syntax `rgba()` as four bytes, so
   `rgba(23, 22, 29, .18)` is 46/255 (0.180392) inside a `color-mix()`,
   though it prints as 0.18 by itself and `rgb(23 22 29 / .18)` stays 0.18.
   Allow that much for such a layer, or put the alpha on that grid first;
3. what it draws for each composite's stack, read back from a screenshot.
   The raster works in 8 bits, so this is looser (`drawnWithin` in the
   tool, measured, not derived). A mix by itself is drawn as computed,
   except that a channel on an exact .5 tie may be rounded down (48 at 78%
   with 123 is 64.5: 65 here, 64 drawn). A stack is blended a layer at a
   time in 8 bits, so one translucent layer already lands up to two steps
   away (`rgb(38 83 125 / .3)` on 163 is 125.5: 126 here, 124 drawn) and
   two up to three; the tool allows a step for each layer in the stack, the
   opaque one too.

Last run (Chromium 157, 22 November 2026): of 302 custom properties
Chromium reads 181 as colours, all held; 332 token values equal, 112 mixed
layers equal, and of 168 composites drawn 87 equal, 79 one step away and 2
two steps away (the RepeatForm row for grey, three layers deep).

**`--self-test`** needs nothing but Node and writes nothing in the repo. It
holds the tool to its rules: `tokens.css` with one line added or changed in
memory (each colour the tool would leave out stops it; a length, a font or
a shadow it has no token for does not), the raster's allowance, and a whole
run in a copy of the files it touches under the system's temporary folder,
with one token moved a step (`--check` calls the Swift and both fixtures
stale, a run writes them, and both tools then find everything current). Run
it after changing the tool.
