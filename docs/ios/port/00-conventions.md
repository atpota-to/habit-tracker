# iOS port 00 · Conventions (binding)

**Precedence.** Where any port spec (`01-model.md` …
`13-screens-social-you.md`, `14-books-and-films.md`, `20-healthkit.md` …
`23-swiftui-xcode27.md`, `24-supporters-storekit.md`, `25-health-opt-in.md`,
`26-health-history.md`, `27-bluesky-graph.md`, `28-moderation.md`) disagrees
with this file, **this file wins**; 26 wins over 20 and 25, 27 over 01, 02,
03, 06, 11 and 13, and 28 over 02, 03, 06, 11, 12 and 13. Where this file is silent, the **owning spec** wins (§4 names
the owner of every file and type). The coordinator's architecture decisions
A1–A6 (restated in §0) bind this file too. The specs are not rewritten to
match: builders apply this file's paths (§4), names (§5) and rulings (§7)
while they port, and treat every spec-local name listed in §5 as an alias for
the canonical one.

Owner questions are in §8 (I-1 … I-163, I-166, I-167, I-169 to I-177 and I-179 to I-191; the updates of 26 December 2026
settled I-38, I-51, I-105, I-110 and I-122 and part of I-41). I-6 and I-12
were decided by the owner on 2026-10-20 (24 and 25 specify them), I-105 on
2026-12-26 (26); I-42 to I-49 are the questions those two specs raised, I-54
to I-108 the 2026-12-16 and 2026-12-17 updates' (web `ddecb23` and `2ac5180`),
I-109 that of the update to web `7ad3c23`, I-110 to I-129 what the build
raised (2026-12-25; I-110, deleting an account, is settled), I-130 to
I-134 those of 26, I-135 that of emoji and any colour (web D-37,
2026-12-28), I-136 to I-140 those of the web's changes of 2026-12-31
(all settled), I-141 the widgets', I-142 that of the web's splash and
I-143 that of a private space in the web's first run (both settled), I-144
that of the badge beside your name, I-145 that of the web's pages under
You going back to where they were opened, I-146 that of the web's Support
card, priced sheet and supporter badge, I-147 that of the web's Search
and commands, I-148 that of what the web's private space keeps,
I-149 that of the web's Trends and Insights, I-150 that of the web's
consistency pass, I-151 that of a yearly goal on the web, I-152 that of
the web's Home with trackers and none to log day by day, I-153 that
of the web's first run asking who can see a check-in, I-154 that of
a card leaving the web's feed, I-155 that of how precise a measured
tracker is on the web, I-156 that of the web's list of people with full
access, I-157 that of the web's Friends and Bluesky follows, I-158
that of the web's challenges of nearly any kind, I-159 that of picking
how a tile is drawn there, I-160 that of the consistency pass's Low
findings, I-161 that of the web's feedback board, I-162 that of the web's
sheet of what a friend logged, I-163 that of the web's 12-hour times and
I-166 that of the web's You as your profile (all twenty-three
2027-01-01), I-167 that of the web's Friends opening on All, I-169
that of a group's members on the web, I-170 that of the web's
challenges won by the longest streak, I-171 that of the web's Updates,
I-172 that of the web's trackers that count records naming you,
I-173 that of its page of the groups on our own host, I-174 that of
its Admin page, I-175 that of which Bluesky app things open in there,
I-176 that of who may start a group on our own host, I-177 that of
its yes or nos to do so many times a month, I-179 that of its emoji and
colour following a tracker's name, I-180 that of its inviting friends,
I-181 that of its trackers dragged into another order, I-182 that of
picking which publications count, I-183 that of its community challenges,
I-184 that of its Coffee, kept in Arabica, I-185 that of what each tap of a
count adds, I-186 that of its sheets opening with the keyboard down,
I-187 that of a group's address checked as it is typed, I-188 that of
sharing one tracker or one log, I-189 that of its names and pictures
where they were missing, I-190 that of its Personal care ideas, and I-191 that of
feedback behind its plus (all twenty-three 2027-01-02).
I-17, I-18, I-20 and I-96 are settled as C-316 says
(2027-01-01). The build
proceeds on each open one's RECOMMENDED default
until the owner answers; never block on them, and never "decide" one
differently in code.

**Web baseline.** The specs follow the web at `d56a583` (main): #177 whole
(P9.2 and P9.3, D-30: pace toward a goal), #175's fixes, #176 (P10,
D-31: Books and Films kept in Bookhive and Popfeed, and the scroll edges)
and #179 (`routeParse.js` reads GPX with a linear scanner in place of
`parseGpx`'s expression). `d56a583` is `7ad3c23` plus #179, which changed
only `parseGpx`'s tokenizer in `routeParse.js` (with a test-only export,
`gpxTokensForTest`), two new groups in `check-routes.mjs` (and that
export in its split group's list) and one row of `data-map.md` §4.10
(routes), parts cited by 09 alone; what every other spec cites of the
web is as at `7ad3c23`.
`14-books-and-films.md` is #176's spec (owner 14).

**Since then:** the web's own faults ([web-faults.md](../web-faults.md)) were
mended on 25 and 26 December 2026, in three rounds, and went to `main` with
#183 (`679fe686`) on 27 December, with the web's Delete account (C-258). The
specs follow them: what a spec says the web does is what the web does with
those fixes in. New files of the web's are cited: `src/utils/recordNotFound.js`,
`foreign.js`, `groupMaking.js`, `unclearAnswer.js` and `readFirst.js`,
`src/screens/accounts/LeaveSheet.jsx`, `rowMoved.js` and `useForget.js`,
`backend/lib/hosts.js`, `unclear-answer.js` and `xrpc-status.js`, and the check
scripts `check-sync.mjs`, `check-services.mjs` and, in the backend,
`check-hosts.mjs`. `git diff d56a583 origin/main` shows them all; the iOS app
has its half.

**Emoji and any colour (web D-37, P14.1 to P14.3; 2026-12-28).** A tracker's
mark is its emoji and its colour any hex. The specs follow the web as `main`
has it at `acf0bef2` (commits `018aae2`, `e847ba2`, `9d88e81` and, for
`src/utils/pickers.js`, `b7a68ae`). What it changed that a spec quotes:
`utils/labels.js` and the new `utils/customColor.js` and `utils/labelStyles.js` (04 §2.13, §2.13.1;
10 §3.3.1), `utils/trackerGlyph.js`, `trackerForm.js`, `firstRun.js`,
`firstRunIdeas.js`, `emojiSearch.js` and `spec.js` (05 2.7.5),
`groups.js#challengeEmoji` (06), `ui/Emoji`, `ui/Swatches`' `more`,
`ui/ColorField`, `screens/shared/TrackerGlyph.jsx`, `EmojiSheet.jsx` and
`ColourSheet.jsx`, and the new `utils/pickers.js` (10 §7.1, §9.4; 12 §10.4,
§10.4.1, §10.4.2, §11). Its rulings are C-285 to C-289.

**Old check-ins follow their tracker (web D-38, P15.1 and P15.2; 2026-12-30).**
A tracker taken off its owner's profile takes its old check-ins with it. The
specs follow the web's `201f7a92`: `services/feedService.js` reads the view
`trackerapp_feed_entries` (`sql/033`; 03 §1.13, §2.6), `utils/feedItem.js`'s new
`entryOnProfile` (06), the friend card's More and the entry's page (13), and the
note in a tracker's Sharing (12). It needed no ruling: the two apps do the same.

**From the web's polish of 2026-12-29 (`574c75f2`)**, its two rules and not its
drawing: what a load brings in is never celebrated (`completions.js#rebaseOnLoad`;
04 2.18.3, 11 §2.11), and one confirmation toast at a time (02 §2.24). Not
carried: the motion where a view, a figure or a check-in's card changes in
place. A toast pushed away with a swipe was carried on 2027-01-01 (11 §2.10,
with the web's `f2c6a83e`, a press on its action that a finger shifts).

**The web's landing takes presses (web P7.6; 2026-12-31).** Six of the tiles
on the web's signed-out board log when pressed, and Reading's clock runs
from the page's open (`src/utils/landingPlay.js`, `src/hooks/useLandingPlay.js`;
the web's sample line now ends "Press a tile to try it: nothing is saved.").
Carried since 2026-12-31 (I-136 settled as (b), C-310; 05 §2.32.3, 10 §9.9,
11 §10.1a): `LandingPlayRules` is the port of `landingPlay.js`, held to it by
`Fixtures/landing-play-london.json`, which `export-trackerkit-data.mjs`
writes. `landingModel.js` and `landingSample.js` are unchanged, so
`LandingModel`, `LandingSample` and their fixtures hold.

**The tagline (2026-12-31).** `APP_TAGLINE` is `Track anything in your life,
alone or with friends.`, the owner's words, in place of `Check in once or twice a
day. Track anything.` With it go `APP_DESCRIPTION`, the landing's headline, the
web's tab and the scene title (`Track anything in your life`), and every card
that ends on the tagline (01 §3.16 and §4.17, 05, 06, 11 §2.3 and §10, 13). It
needed no ruling: the two apps say the same. The Swift was edited on Linux with
no toolchain, so it was not compiled or run there.

**The cards' last sentence and the landing's iPhone section (2026-12-31).** A
card with no figure, and the invite's card, end `Your records stay in your own
account.`: `, not in the app` is gone from `shareText.js` (06 §2.16 and its
vectors, 13), since the privacy page says the server keeps its own copy of
public records. The Swift follows (`ShareText.yours`), edited on Linux and not
compiled or run. The web's landing also gained a section, `Coming soon to iPhone
and iPad` (`screens/landing/IosSoon.jsx`), which the app doesn't draw: C-303.

**Trackers opens on the board, and the boot screen's sidebar (web D-39, P16.1;
2026-12-31).** Two web changes, both carried the same day, on a Mac (the web's
own session was on Linux with no toolchain, and wrote them down as the
questions I-137 and I-138). (1) The web's Trackers place opens on the board:
`app/nav.js#TRACKERS_PATH` is `BOARD_PATH` (`/trackers/board`) and the list is
`LIST_PATH` (`/trackers`). No address changed what it opens, so `RouteParser`
and `DeepLink` hold as they are. `Paths.trackersPath` is `Paths.boardPath` and
the list is `Paths.listPath`; `PageTransition.placePaths` and its two views of
one screen follow the web's; `TrackersViewState()` starts on the board; and the
router's `openTrackers()` opens the board, `openList()` the list (C-307, 12
§1.3). (2) The web's `gate.js#bootChrome` has a third answer, `'side'`: the
sidebar and no tab bar, for someone signed in, or just back from signing in,
before first run is known to be done, where it answered `'bare'`; and the
render between the session's answer and the store starting keeps what the wait
drew. `GatePhase.bootChrome` has `.side` and takes `storeIdle`, and the session
known at launch is read once (`AuthSession.hadSessionAtLaunch`), as the web
reads it once at page load (C-308, 11 §2.1). No exporter reads `gate.js`,
`nav.js` or `pageTransition.js`, so none was run: the expected values in
`GatePhaseTests`, `PathsTests` and `PageTransitionTests` are `check-shell.mjs`'s
own, and `gate.js` run in Node.

**The tab bar's height (web `616b1224`, 2026-12-31).** `--tabbar-h` is
`calc(60px + var(--tabbar-inset))` and `--tabbar-inset` is `max(8px,
var(--safe-bottom))`, where the height was 84px. 10 §2's row had it already;
the Swift now does: `DesignMetrics.Size.tabbarRow` (60) and
`tabbarInset(safeBottom:)`, `tabbarH(safeBottom:)` in place of the constant
(nothing in the app read it: the native tab bar sizes itself), with
`DesignMetricsTests` holding both to the stylesheet's words.

**A tracker's own widget and a Log widget (2026-12-31; the app's own, nothing
of the web's).** Two widgets beside Today, Next check-in and Challenge: one
tracker's figure, set up per widget, and a handful of trackers each one tap
from logged (21 §10.4 and §10.5, C-309, I-141). The snapshot carries each
tracker's page head for today and for each day, month and year that turns in
the coming week (§3.17's `figures`), and which of its last seven days have
something logged (`loggedDays`), which a medium widget draws.

**From the web's polish of 2026-12-31 (`e49254e4`)** (someone else's
tracker's tile, on Discover and a profile's Trackers; web spec §10.46),
carried: the tracker's emoji on a surface chip at the tile's head with More
level with it, the name at the section size (two lines at most), and whose it
is held at the foot above Track this too (`trackerTile`'s `emoji`,
`trackerGlyph.js#emojiFor`'s, is `TrackerTile.emoji`).
10 §9.9 has the tile, 13 §2.10 and §5.6 the two screens. It needed no ruling:
the two apps draw the same. No exporter reads `friendsProfile.js`, so no
fixture moved.

**From the web's change of 2026-12-31 to Discover** (the owner: a tile there
should say the type of tracker, not its description or the detail of how it is
set up; web spec §10.46), carried: a Discover tile says only what kind of
tracker it is under its name (`friendsProfile.js#discoverTile` is
`FriendsProfile.discoverTile`). It printed "An amount · 20 km a week" and the
description: `discoverLine` and `discoverParts` are gone from both apps and
`goalPhrase` from this one (06 §2.5; the web keeps `goalPhrase` for its link
previews, D-44, which this app doesn't draw), with the tile's several unlike
notes (10 §9.9's `TileNote`). 13 §2.10 has the screen. No ruling: the two apps draw the same.
I-80 is closed by it (§8). No exporter reads `friendsProfile.js`. And, the
same day (the owner: let a tile open in a sheet, to see the details first), a
press on a Discover tile opens its sheet, what Track this too would copy:
the description, the kind, the goal, how it is set up, whose it is and Track
this too (`friendsProfile.js#discoverDetails` is
`FriendsProfile.discoverDetails`, `DiscoverSheet.jsx` is `DiscoverSheet`; 06
§2.5, 13 §2.10). C-306 is where the app's differs.

**Levels (web D-46; 2026-12-31).** New scoring and a new curve, on the web
(`utils/leveling.js`), in SQL (`sql/035`) and here (`Leveling.swift`), which
change together. 04 §2.14 and its vectors, 05's XP rows and 13 §10 have the
new rules and words. The older passes' notes in 04's and 25's logs quote the
numbers of their day.

**What was reached, and the badges (web D-46, P21.3 and P21.4; 2026-12-31).** A
tracker keeps a list of the goals, checkpoints and projects it has reached
(`reached`, on the six tracker lexicons), written as it happens: 04 §2.22
(`Reached`), 02 §2.24 (`ReachedRecorder`), C-305. Goals and finished projects earn
100 XP and checkpoints 25, and there are 38 badges in families (04 §2.14, 05 §2.31.3,
13 §10.3). The check-in's summary says what it earned (11 §5).

**The app's mark (web D-42; 2026-12-31).** The web's mark is a tilted sheet
on two sheets of paper on the ink tile, in place of the white dot and its
halo: one drawing, `src/ui/brandMark.js`, coloured by ten `--brand-*` tokens
(10 §3.2, §3.6, §5.1, §9.12). The app follows. `ios/Tools/export-mark.mjs`
(new) writes the app icon and the stack as an image (`AppMark`, PNGs at 34
points) from that drawing; `AppMark` draws the image on its tile;
`Radius.sidebarMark` is 7.6; `Palette` and the gallery's lists have the ten
colours. It needed no ruling: the two apps draw the same picture.
`export-tokens.mjs` was run (71 neutral tokens). The session was on Linux:
TrackerKit's tests were run there, and the app's Swift was parsed, not
built, so nobody has seen the new icon or mark in a simulator.

**The web's landing under its board, recut (2026-12-31).** Three web
changes, all carried on 2027-01-01 (I-139 settled as (c), C-313; 11 §10). (1) The headline has a second line, `You own the
data. Other apps can use it too.`
(`src/utils/landingFeatures.js#HERO_SUB_LINES`, the owner's pick; two
sentences, the line breaking only between them). (2) A section
follows the board, `What else it does` (`screens/landing/Features.jsx`):
three cards with made-up sample rows, `Trackers that log themselves`,
`Challenges` and `Groups` (tagged `Beta`), then four shorter items,
`Check-ins`, `Books and films`, `Workouts and routes` and `Agent access`.
(3) `How your data works` and `Coming soon to iPhone and iPad` are each a
heading and its lede beside one panel of three rows, where each was three
cards (`screens/landing/WordRows.jsx`, was `WordCards.jsx`); their words did
not change, so 11 §10.2's table holds. `landingModel.js` and
`landingSample.js` are unchanged; `landingFeatures.js` is exported to
`Fixtures/landing-features.json`. The views were written on Linux and only
parsed.

**Trackers suggested from the account's other apps (web D-45, plan Phase 20;
2026-12-31).** Carried on 2027-01-01 (I-140 settled as (b), C-314; 05, 11
§9.1, 12 §10.4). The web's first run and its New tracker
read the other apps' records already in the account's repo and offer
trackers that count them (`src/utils/appSuggestions.js`,
`hooks/useAppSuggestions.js`, `trackerStore#readOtherApps`); one made in
first run starts with its last 30 days, or everything for Books and Films
(`trackerStore#importPastFrom`, `seedOnboarding`'s `past`). Four things the
specs quote changed with it, and the app follows each: (1)
`firstRun.js#joinSentence` has a sentence where it answered nothing, when
every pick is one no check-in can ask about: `Bluesky posts stays on
Trackers, with nothing for a check-in to ask.` (`FirstRun.joinSentence`
still answers the empty string there; 05, 11); (2)
`firstRunIdeas.js#ideaIndex(extra, lead)` takes the suggestions as a second
list, and `firstRun.js#seedItemsFor` gives a suggestion's item a `past`
(neither changes what the exporter reads, which passes no suggestions); (3)
`connection.js#KNOWN_SOURCES` ends with two more sources, `app.rocksky.scrobble`
(`Rocksky scrobbles`) and `network.cosmik.card` (`Semble cards`), which the
app's list doesn't have (04, 05, 12); (4) `connectionForm.js#summaryRows`
takes `{ pastFrom }` and its past row can read `From 1 Dec`, between `Not
brought in` and `Brought in 31 Dec` (`pastFromOf`; 05, 12).
`export-trackerkit-data.mjs` was run, since the harness has a new variant,
`other-apps`: it wrote `fixture-other-apps.json`, the variant's name in
`fixture-default.json` and its vector in `preview-worlds-london.json`, and
nothing else. No Swift changed, and none was compiled or run: the session
was on Linux and could not fetch a toolchain, so the new vector has not been
through `PreviewWorldTests` or `PreviewStoreTests`.
**A helper nothing called, removed (2026-12-31).**
`utils/feedItem.js#feedDetailText` printed a form's number column that has a
`scale` and no `dimension` as the integer it is stored as (`550` for 55 kg).
Neither app called it, only the checks, so the web removed it and the app
follows: `FeedWords.detailText` is gone with its tests (06 §1.2, §2.2, §3.3,
§5.7 and its last update log; [web-faults.md](../web-faults.md) §2). It
needed no ruling. No exporter reads `feedItem.js`;
`export-trackerkit-data.mjs` was run and wrote nothing. The session was on
Linux: TrackerKit's tests were run there, and nothing under `ios/Tracker`
changed or was compiled.

**teal.fm's plays, in both collections (2026-12-31).** The web's
`KNOWN_SOURCES` names teal.fm's plays under two collections: `fm.teal.feed.play`,
which its scrobblers write now, before the older `fm.teal.alpha.feed.play`,
whose line in the picker now reads `Each song you play, in the older
collection`. Both are dated by `playedTime`, the only date a play carries. The
Music lover presets name the newer one (05 §1.21, §2.21.1, §2.22, the preset
tables, §5.15; 12 §10.9). The app follows: `Connections.knownSources`,
`ConnectionForm`'s examples, `ConnectionWords.fieldExample` and the picker's
icon. It needed no ruling: the two apps do the same. A tracker stored on the
older collection is unchanged in both. `export-trackerkit-data.mjs` was run
(the presets, their built fields, the marks and the connected preview
fixture, whose plays are now in the newer collection and carry no
`createdAt`, as real ones don't). The session was on Linux: TrackerKit's
tests were run there, and the app's Swift was parsed, not built.

**A path through a list (2026-12-31, the same session).** The web's
`getByPath` reads through a list: a part of a dot path that is not the list's
own (an index, `length`) is read from each thing the list holds, so
`artists.artistName` is every artist of a teal.fm play (05 §2.21.2, §5.15, §6
question 7). It mended web-faults AW: the Music lover idea `music-artists` and
the field's placeholder named `artistName`, which no play carries, and now name
`artists.artistName` (12 §10.9). The app follows: `Connections.getByPath`
(its private `member`) and `ConnectionWords.fieldExample`. It needed no
ruling: the two apps do the same. `export-trackerkit-data.mjs` was run again
(the same four files).

**A play's old field (2026-12-31, the same session).** The owner's answer on
the trackers already stored with `artistName`: on either of teal.fm's
collections that field is read as `artists.artistName`. The web's
`connection.js#fieldPath` is new; `deriveEntries` reads by it,
`cleanConnection` stores it, and `connectionForm.js`' `editableConnection`
and `summaryRows` open and word a connection by it (05 §2.21.2, §2.22,
§5.15). The app follows: `Connections.fieldPath`, and the same four callers.
So such a tracker counts at once, its settings show the path it reads, and
its record takes that path the next time its connection is saved; no record
is rewritten by itself. No ruling, and the exporter wrote nothing.

Merged with `main` the same day, after D-45: the web's `KNOWN_SOURCES` has
ten sources, these two of teal.fm's and D-45's two at the end, and the app's
`knownSources` eight (I-140). 05's counts of eight are the app's list. D-45's
`other-apps` world went through `PreviewWorldTests` and `PreviewStoreTests`
then, for the first time, and passes; `thereAreChecks` now counts 92.

**A challenge's window inside one month (2026-12-31).** A web fault, mended
in both (`../web-faults.md` §2, AX): `groups.js#ruleLine` joined the start's
bare day number to the end's whole date, so en-US read `between 1 and
November 20`. `groups.js#dayRange` (new) says the month once on the side the
reader's locale writes it (`between November 1 and 30`; en-GB as it was,
`between 1 and 30 November`), cut from the whole date's own parts. The app
follows: `Groups.dayRange` over the new `DateWords.parts`, which is
`formatToParts` (04 §2.0.3, §3.2; 06 §2.8, §3.7, §5.13). It needed no ruling:
the two apps say the same. `export-trackerkit-data.mjs` was run and wrote
nothing, en-GB's words being as they were. TrackerKit was built and its tests
run on Linux; the app's own files did not change.

**The web's splash (2027-01-01; plan P7.8).** Carried the same day (I-142
settled as (b), C-312; 11 §2.1a). The
web's loading screen where nobody is known to be signed in was the address's
loading shape with no chrome, or for a flow's address a plain page (11 §2.1's
`bootChrome == .bare` and `flowBootShape == .neutral` rows); it is now one
screen whatever the address, the splash: the app's mark on its tile, in
motion (its sheets fan out from the foot, the E's days are ticked in reading
order, then a wave runs through them), the app's name under it, and under
that the update gate's `Updating the app`, which the app has no use for (the
update gate is not ported, 11 §2.1). It draws nothing for its first 600ms
and dissolves into the page that follows (`src/ui/splash.js`,
`src/ui/splash.css`, `src/app/splash.js`, `app/useBootReveal.js`; web spec
§10.5 "Loading", §3.5). `gate.js#bootChrome` and `flowBootShape` answer as
they did, so `GatePhase`'s vectors hold; only what is drawn for `bare`
and `neutral` changed. Signed in, both apps' loading screens are as they
were. The drawing and its timing are exported to `Fixtures/splash.json`; the
view was written on Linux and only parsed.

**A profile's Follow row (2027-01-01; web spec §10.47).** On a phone the
web's Follow and Share row starts at the 16 pt gutter the tabs and tiles
keep, where it started 22 pt in with the head's words
(`screens/profile/Profile.module.css`'s `.actions`), and the page's loading
shape follows (`app/BootPlaces.module.css`). Carried the same day (13 §5.3
item 4): `ProfileHeader`'s actions and `ProfileBoot`'s take the leading
step out that the tabs already took. It needed no ruling: the two apps do
the same. The two Swift files were edited on Linux and only parsed
(`swiftc -frontend -parse`), not built, run or seen.

**A profile's tile opens its sheet (2027-01-01; web spec §10.46).** The owner:
a tile on a profile's Trackers should open the sheet a Discover tile does.
Carried the same day (13 §2.10, §5.5 and §5.6): `ProfileTrackersTab` presents
`DiscoverSheet` through `View.discoverSheet(_:showsOwner:)`, which
`DiscoverSection` now uses too, without Whose it is; signed out it opens with
no Track this too. It needed no ruling: C-306 covers it. Edited on Linux and
only parsed, not built, run or seen.

**A private space in the web's first run (2027-01-01).** Carried the same
day (I-143 settled as (b), C-315; 05, 11 §9.3). On the web, where spaces work on the device, each pick on first
run's last step can be kept in the account's private space: the menu under
`Who can see each one` has the third word, `A private space` (never for
Books or Films), one lock line stands under the step's words (`A private
space keeps it to only you, and it can’t be moved out later.` then the
not-encrypted sentence, `firstRun.js#SPACE_MEANS`), Finish makes the
personal space first, over the network, and a pick kept there joins no
check-in (web spec §6 "Health trackers ask", §10.48). What the specs quote
that changed, and the app follows: (1) `firstRun.js#planCheckins`
is `(ideas, times = {}, { inSpace })` and answers `apart` beside
`checkins`, `left` and `askable`: the picks `inSpace` names, which no
check-in takes (05's `(ideas, times = {}) → { checkins, left, askable }`);
(2) `joinSentence` ends, for a plan with some `apart`, `Mood stays on
Trackers: a public check-in can’t ask about a private tracker.` (its words
since D-50; `Mood and Sleep stay …`, `Five of them stay …` past
three), after `You can move it later.` and never after `No check-in for
now…`; (3) `seedItemsFor` is `(ideas, visibility, { now, skip, space })`:
a pick whose visibility is `space` gets `space` on its item and
`visibility: 'unlisted'` in its fields, and is left out when `space` isn't
a personal space or the pick is a library tracker; (4) new:
`spaceOffered(idea)`, `whoChoices(idea, { spaces })`, `visibilityFor(idea,
choice, accountDefault, { spaces })` and `SPACE_MEANS`; (5)
`trackerStore#seedOnboarding` passes an item's `space` to `createTracker`.
`Fixtures/first-run.json` holds the app to them. The step's view was edited on
Linux and only parsed.

**One-line settings rows, a choice card with a title alone, and the badge
beside your name (2027-01-01; web spec §10.49, §10.50).** Three changes the
owner asked for from phone shots of the web. (1) A settings row is one
line, its title and its value: `Who can like and reply` no longer reads
`For new trackers` under its title, nor `Show my streak on my profile`
`Check-in records stay public.`; `youSettings.js`'s `ENGAGEMENT_SCOPE` and
`STREAK_HONESTY` are gone, and each sheet says it (`ENGAGEMENT_SHEET_WORDS`
as the description, `STREAK_HONESTY_FULL` as the note, both as they were).
Carried the same day (05's table and checks, 13 §11.2 and §11.3):
`SettingsRows.Row` has no `subtitle`, `YouSettings.engagementScope` and
`streakHonesty` are gone, and `SettingsRowsView` draws the title and the
value. (2) A choice card in a row with a title and no description is 50 pt
(`--row-h-min`) with its radio, title and badge centred, where it was 62 pt
with 28 pt of nothing under the title (`ui/ChoiceCard.module.css`'s
`.titleOnly`; New group's Who can join, a game's Who won, a sheet of bare
words). Carried the same day (10's row layout): `ChoiceFace` takes
`Size.rowHMin` and centres where `description == nil`. Neither needed a
ruling: the two apps do the same. (3) On You, the badge you wear ends the
name's last line as text, a no-break space and the badge held to the name's
last word (`You.module.css`'s `.nameLine`, `.wornHold`), where it was a
wrapping flex item that took a line of its own under a name that filled its
lines. Not carried (I-144): `YouHead` still lays the name and the badge out
in a `FlowLayout`. `export-trackerkit-data.mjs` was run and wrote nothing
(no fixture holds the two lines). The Swift was edited on Linux: the
package's `SettingsRowsTests` and `YouSettingsTests` pass there (48 tests),
and the two app files (`ChoiceCard.swift`, `SettingsRowsView.swift`) were
only parsed (`swiftc -frontend -parse`), not built, run or seen.

**Group names under our domain (2027-01-01; web D-48, plan P23.1).** Carried. A
group started on our host is refused an address or a name that is offensive or
passes for an official one, by the host's gate and by the backend
(`docs/GROUPS.md`, "Names under our domain"). The app has no rules of its own:
it says what came back. `atgroups.js#groupErrorWords` has three words more
(`AtGroups.errorWords`): `InvalidHandle`, `That address can’t be used here. Try
another.`; `NameNotAllowed`, `That name can’t be used here. Try another.`;
`RateLimitExceeded`, `That’s too many for now. Try again later.` And
`NewAtGroupForm.jsx` goes to the name for a name refused
(`NewAtGroupState.Landing.refused(Field?)`; 13 §6.7).

**A page under You goes back to where it was opened (2027-01-01; web plan
P7.9, web spec §10.51).** Not carried (I-145). The owner sent a recording of
the web on a phone: Home's bell opened Notifications, the You tab lit up,
and the page's `‹ You` then went to You, not back to Home. On the web a page
under You (Notifications, Check-ins, Achievements, Blocked accounts, Private
spaces, Invite friends, Delete account) now goes back to the page it was
opened from and names it, and one that Home's own page opened stays in Home,
the Home tab lit, until that Back. The app is as it was: a mover sets the
tab `tabForPath` names and appends to that tab's stack (11 §1.2), so the
bell still shows Notifications on the You tab and its back button shows You.
What the specs quote that changed: (1) `hooks/useYouBack.js` (11 §1.2, §6;
13 §1.2, §4.1): `backParent(location, fallback)` answers `{ parent, pushed,
named }`; pushed from a parent the link named it is that parent's word and
Back pops (`Home` is one now, beside `You` and `Settings`:
`nav.js#YOU_PARENTS`, and `FromHomeLink` on Home's bell and its `Check-ins
are paused` row); pushed from anywhere else its word is `Back` alone and it
pops, where it read `‹ You` and was a link to You; not pushed, the
fallback's word, and the parent replaces the page (`useBack`; it was a link
that pushed). (2) New in `nav.js`: `openerOf(location)`, the page that
opened this one; `placeOf(location, me)`, the place a page is shown in, its
address's but for a page under You that Home's page opened; `fromHere()`,
the `state` the movers `openNotifications`, `openAchievements`,
`openCheckins`, `openSpaces`, `openInvites` and `openBlockedAccounts` now
carry; and the paths `NOTIFICATIONS_PATH` and `ACHIEVEMENTS_PATH`. (3) The
web's shell lights `placeOf`'s place where it lit `tabForPath`'s, and
`pageTransition.js#transitionFor` takes `place`, the place the page being
left is shown in, in its options. `tabForPath` answers as it did for every
address, and `transitionFor` as it did for every call without `place`, so
`RouteParser.tabForPath`'s and `PageTransition.kind`'s vectors hold. No
exporter reads `nav.js`, `pageTransition.js` or `useYouBack.js`, so none was
run, and no Swift changed: the session was on Linux and compiled nothing.

**What else the private space keeps (2027-01-01; web D-50, web spec §10.54).**
Carried in the core, not in the screens (I-148). On the web the personal space now
also keeps the times set for check-ins, five settings, private check-ins, a private
tracker's running clock, boards and photos on private entries. The package is held to
the lexicon files, so it knows them (C-319): `TrackerCollection.privateSettings`, the
personal space's 16 collections, `CheckinsValue.order`, `PrivateSettingsValue`,
`CheckinTimes`, `PreferencesValue.inPrivateSpace`. The one sentence under a check-in's
times changed in both apps (04 §`PRIVACY_LINE`, 11 §the setup): `Anyone can see when
you check in and what you skip. The times you set aren’t public.` What the specs
quote that the web no longer says: `SPACE_PHOTOS` (04, 11, 12; gone from
`utils/journal.js`, the app keeps it, as its photos don't go into a space);
`PRIVACY_LINE_REMINDING` (gone); that a private pick in first run joins no check-in
(C-315; on the web it now makes its check-in private, `planCheckins`' `privateOk` and
`config`, which the app never passes, so its plan is as it was, and only the sentence's
words changed); and that a
space tracker is never in a check-in, on a board or on a synced clock (now a
group's only).

**Support the app on the web: a card, the price, and a badge that is a mark
(2027-01-01; web plan P18.8, D-47, web spec §10.52).** Not carried (I-146).
The owner sent a phone shot of the web's Support sheet: the way to it was
buried in Settings, it named no price, and it was one paragraph and two
buttons; then, of the first build, that the badge should be a badge with no
word in it, with a sheet behind it, and that `No ads` up front read as
something support buys. On the web now: (1) someone who isn't a supporter
has a **Support card** on You (after the badges) and at the top of Settings,
and from 1000px a `Support the app` link over the sidebar's account; the
`support` row of 13 §11.2 is drawn only for a supporter (its `Shown` was
`Stripe on, a Patreon URL, or you are a supporter`). (2) `/api/stripe/status`
answers **`prices`**, `{ monthly?, yearly? }`, each `{ amount, currency,
interval, count, taxIncluded }` or null, read from Stripe by the backend
(`backend/lib/stripe.js#planPrices`), and the web's sheet is a pitch: its
first words (`Ethogram is paid for by the people who use it, not by ads or
by selling your data.`), what is free as the trackers in use, what support
gives as ticked lines with a preview of your name wearing the badge, and in
the sheet's foot a button for each plan that says what pressing it costs
(`Support for $5 a month`, the primary; `Support for $50 a year` over `2
months free`; two buttons since the web's P18.9, 2027-01-01, a radio group
over one button before it), then one line about stopping and tax. The rules and words are the new `src/utils/supportPitch.js`
(pure; `scripts/check-support.mjs`); `utils/limits.js#supportWords` and
`withoutSupportWords` answer as they did, so `Fixtures/limits.json` holds,
but the web's sheet no longer prints them (24 §8.3 quotes them as the web's,
verbatim: they are now only the app's). (3) The web's **supporter badge** is
a mark with no word (`ui/icons.jsx`'s `supporter`: a seal with a heart cut
out, in ink), after the name in running text and in You's and a profile's
heading (a profile's `Supporter` chip among its chips is gone); it is a
button named `Supporter`, and a press opens a sheet saying whose it is
(`Priya Nair supports Ethogram.`, `…, as you do.`, `You support Ethogram.
Thank you.`) with `Support the app`, `Your support` or `Done`
(`supportPitch.js#supporterSheetWords`, `app/overlays.js#openSupporter`,
`screens/you/SupporterSheet.jsx`); in a leaderboard row, which is a link,
it is the mark alone. 13 §10.4 and 24 §5.1 describe the chip the web had.
The app is as it was: its row in the Support group, its StoreKit sheet with
Apple's prices on the plan buttons (24 §8), and the chip. No exporter reads
`supportPitch.js`, `useSupportInfo.js`, `SupporterBadge.jsx` or the shell;
`export-trackerkit-data.mjs` was run and wrote nothing (135 files). No Swift
changed: the session was on Linux and compiled nothing.
**What a moderator can do (web D-66; 2027-01-01).** Carried, whole
(`28-moderation.md`; web plan Phase 40, this is P40.3; web spec §6
"Moderators", §10.78; `docs/MODERATION.md` §4). On the web an account the
backend's `MODERATOR_DIDS` names can hide one record for everyone, keep an
account off feeds or stop showing it, and dismiss reports, each undone the
same way, and the person isn't told. What the web added, and where each is
in the app: (1) `src/utils/moderator.js`, the rules and every word →
`Util/Social/Moderator.swift`, held to it by `Fixtures/moderator.json`,
which `export-trackerkit-data.mjs` writes from the JS (`moderatorModel()`:
every function over made-up reports and actions, `itemsShown` and
`trackersShown` included, and since the review `canHide`, `alreadyWords`,
`probeKeys` and `probeOwner`). (2) `/oauth/session`'s `capabilities.moderator`
(`backend/lib/moderators.js`) → `BFFCapabilities.moderator`,
`AuthSession.moderator`. (3) `src/services/moderationService.js`
(`loadModerated`, the probe `rpc trackerapp_moderated`, a GET for 20 things
or fewer; the queue and the actions at `backend/api/moderation/review.js`)
→ `Services/ModerationService.swift`. (4) `src/services/views.js#onView`,
the five reads that ask a new view of `sql/038` first and the older name
where the index has none, remembered five minutes, a refusal being an
answer → `AppViewClient.execute(_:onView:)` in
`FeedService`, `LevelingService` and `ChallengeService`. (5)
`src/state/moderationStore.js`, `src/hooks/useModerator.js` and
`src/screens/moderation/moderate.js` → `ModeratorStore`,
`ModeratorActions` and the app's `ModeratorHandle` (`@AsModerator`). (6)
`src/hooks/useModerated.js` (the page gate, `withTaken`) →
`ModeratedReads`, `TakenDownModel`, and a `.takenDown(stopped:)` state on
`RemoteTrackerPage`, `ActivityPage` and `ChallengePageModel`, `down` on
`ProfilePage.Blocks` (C-325, C-326), and `useTakenDown` for the challenges
you joined → `TakenDownList` in `ChallengeListModel`, `JoinedChallengeModel`
and `FriendsGroupsModel`, with `Challenge.jsx#OffYourList` →
`ChallengePageModel.removeTakenDown()` (C-329). (7) `src/screens/moderation/items.jsx`,
`ModerateSheet.jsx`, `TakenDown.jsx` and `src/screens/settings/Moderation.jsx`
with its Settings row → `Screens/Moderation/` and
`Screens/Settings/ModerationView.swift`, `AppRoute.moderation`,
`OverlayPayload.moderate` (C-327, C-328). (8) The harness's `--moderator`
and `--moderated <marks>` → the Debug build's `-moderator` and `-moderated`,
over `Store/Preview/PreviewModeration.swift`. What the web changed that a
spec quotes: a hidden check-in leaves the feed (no card says it was
hidden); a stopped account's profile has no name, face or handle for anyone
but a moderator; link previews fail closed (the web's alone). The exporter
was run and wrote `Fixtures/moderator.json`, its line in the fixtures'
`README.md`, the two `preview-worlds-*.json` and
`Tracker/Resources/Preview/fixture-catalogues.json`. The session was on
Linux: TrackerKit was built and tested there, and the app's Swift was only
parsed, never built, run or seen (the README's log has the counts).

**The web's Search and commands, and its keys (2027-01-01).** Not carried
(I-147). The web has a palette over the signed-in app (`⌘K` or `Ctrl K`, the
sidebar's Search, `/` where a page has no search: web spec §6 "Search and
commands", D-49), a sheet listing every key, and more keys (`G` then a
letter for the places, `L` to log, `?`, and `E` and `H` on a tracker's
page: web spec §8 "Keys"). The app has none of it: its ways in from outside
are the system's (Spotlight, Siri and Shortcuts, 21). What the specs quote
that changed: (1) the web's Keyboard shortcuts choices read `N makes a
tracker, L logs, / searches, G then a letter goes to a place, and ? lists
every key.` and `No single-key shortcuts. Search and commands, Tab and
Enter still reach everything.` (`youSettings.js#shortcutChoices`), with
`See every shortcut` under them; **the app keeps the words 13 §12.6
quotes**, which are true of the keys it has (C-318); (2) `app/keyboard.js`
also takes a chord (`Mod+k`) and a sequence (a binding that is a map of
next keys, within `SEQUENCE_MS`), and a single key's rules are as they
were, so 11's `KeyboardRules` still ports what it ported; (3) New tracker takes `?kind=<id>` for every kind, not only
`auto`, `books` and `films` (`NewTracker.jsx`; 12's route takes the three);
(4) New area and New board can open over any page
(`overlays.js#openNewArea`, `openNewBoard`), where 11 and 12 open them from
Trackers; (5) `app/nav.js` gained `PLACE_PATHS`, `boardPath`,
`newTrackerKindPath`, `goPlace` (a key's or the palette's way to a page,
which tells a page under You where it was opened from, as `fromHere()`'s
movers do: I-145) and the path constants `LEADERBOARD_PATH`,
`EDIT_PROFILE_PATH` and `BLOCKED_PATH`, each the address it already was; (6) a sheet's body that
scrolls with nothing in it to Tab to is a Tab stop (`ui/Sheet.jsx`), a web
keyboard matter with no counterpart in 10. `utils/palette.js` and
`utils/shortcuts.js` are new and nothing in TrackerKit ports them;
`export-trackerkit-data.mjs` was run and wrote nothing. No Swift changed:
the session was on Linux and compiled nothing.

**Trends and Insights (2027-01-01; web D-51, plan Phase 26).** Not carried
(I-149). On the web a tracker's page has a Trends section under its head
(the figures for a range, a chart with an axis, the picked bar in words), a
month shaded by how much each day held, and the days of the week against
each other, on someone else's tracker too (public values only); Trackers
has a third view, Insights, at `/trackers/insights` (a period, a scope,
three figures, What changed, Your week); and a challenge's
page says How it’s going before its standings, whose rows say where they
stand against the pace (web spec §6 "Trends and Insights", §10.55). Nothing
is stored and nothing on the server changed. The app's screens are as they
were. What the specs quote that changed: (1) `/insights` and `/insights/*`
redirect to `/trackers/insights`, where they went to the board (11's route
table, 12 §1's); (2) the Trackers switch reads `List | Board | Insights`
and the three are each other's view (`pageTransition.js`'s `swap`; 11, 12
§1.3); (3) Home's `This week` card's action is `Insights`, to Insights on
this week, where it read `All trackers` (11 §10's card; 12 §1.2's list of
`TRACKERS_PATH` links); (4) an area's More has `See insights` before `Open
on Trackers` (12's area page); (5) a tracker's month is a shaded calendar
where the tracker has amounts (`ui/charts/MonthHeat`), a yes or no and the
inspector keeping the ticked one; (6) `groups.js#boardRows` takes `notes`
in its options and puts `note` on a row, and `ui/Standings` draws it under
the figure; `groups.js` also exports `readsAsTime`, `countsWhole` and
`targetNumber`; (7) new pure modules `utils/trend.js`, `utils/insights.js`
and `utils/challengeLines.js` (asserted by `scripts/check-insights.mjs`),
`app/nav.js#INSIGHTS_PATH` and `insightsPath`, and the tokens
`--dur-chart` and `--chart-stagger`. Called as the app's ports are (no
`notes`), `boardRows` answers what it did: `export-trackerkit-data.mjs`,
`export-tokens.mjs` and `export-collation.mjs` were run with Node 22 and
wrote nothing. No Swift changed: the session was on Linux and compiled
nothing.

**The web's consistency pass (2027-01-01; web spec §10.56).** An audit of
every web screen in both themes and sizes, and its 3 High and 16 Medium
findings mended. Three things are carried, each in TrackerKit and tested on
Linux. (1) A custom colour too near the page is drawn a shade off it in
that theme (`customColor.js`'s rule 6; 10's rule 6, `CustomColor.swift`,
`custom-colours.json`). (2) A finished check-in's group on Trackers reads
`Done 07:12` in the board as in the list (`TrackersBoard.meta`; 12), and
Home's row button is worded by `OneTap.sheetWord` as Trackers' is (Rate,
Note), a counter that adds more than one saying how much (`+250`). (3) The
free limits have one new sentence, `limits.js#pastLimitWords`, over Trackers
while some trackers are past the limit ("3 trackers are read only. You can
keep 10 active trackers without supporting the app, the oldest first.
Archive older ones to use them."): `LimitsWords.pastLimit(_:)`, held by a
new `pastLimit` row of `Fixtures/limits.json`; nothing in the app draws it
yet. Three tokens are new in `tokens.css` and ported as numbers alone:
`--sunken-edge` (`NeutralTokens.sunkenEdge`), `--sub-max`
(`DesignMetrics.Space.subMax`) and `--hint-w`, `--hint-h`
(`DesignMetrics.hintW`, `hintH`). The rest of the pass is how the web
draws things and is not carried (I-150, which lists it).
`export-trackerkit-data.mjs` and `export-tokens.mjs` were run and their
output committed (`limits.json`, `custom-colours.json`,
`NeutralTokens.swift`). The Swift was edited on Linux: the package's whole
suite passes there but the four `TypedNumberTests` checks that fail on
Linux only, and the three app files touched (`OneTapButton.swift`,
`HomeTodaySections.swift`, `GalleryTiles.swift`) were only parsed (`swiftc
-frontend -parse`), not built, run or seen.

**This year in a goal's Counts (2027-01-01; web plan P9.4, D-30's 14).** Not
carried (I-151). On the web a goal's Counts reads `Everything` · `This
year` · `From a date` (`COUNTS`: `all`, `year`, `start`), where it read
`Everything` · `From a date`. `This year` writes a goal the form could
already write, with no date picked: `countFrom: 'start'`, `startDate`
1 January and `deadline` 31 December of the year it is picked in (each
the day's noon UTC, `dates.js#dayStamp`), and while it is picked neither
From nor By when is drawn (web spec §6 "Pace toward a goal", §10.33). No
lexicon changed and nothing is stored that wasn't. What the specs quote
that changed: (1) `goalForm.js#goalFormFrom` takes a third argument,
`{ now }`, and its form has two more keys, `yearly` (the goal counts from
its start and its two dates are this year's ends) and `yearPrev` (what
Counts, From and By when held before This year, put back on leaving it);
(2) `goalForm.js` exports `yearDays`, `yearGoal`, `formIsYearly`,
`formCounts` and `countsPatch`, and `GoalPlanFields.jsx` calls the last
two where it set `countFrom` and `startDate` itself (04 §2.9's table, 12
§10.6's Counts, §13's `COUNTS` row); (3) `GoalFields.jsx#startGoal` takes
`{ now }` and starts Books' and Films' Reach as this year's, 12 in the
year, where it was `defaultGoal`'s 10 a week (12 §10.6, §13;
`trackerForm.js#defaultGoal` is unchanged). `goalFromForm`,
`formCanCountFrom`, `formCountsFrom`, `formStartDay` and
`checkpointIssues` are as they were, and so is every goal word. A goal the
web made with This year is one the app already reads and paces; by 12
§10.6 its form there reads `From a date`, From 1 January, By when
31 December (not run). `scripts/check-goal-pace.mjs` asserts the new rules
(its `This year:` groups). `export-trackerkit-data.mjs` was run with
Node 22 and wrote nothing. No Swift changed: the session was on Linux and
compiled nothing.

**Home with trackers and none to log day by day (2027-01-01; web plan P7.12,
web spec §10.57).** Not carried (I-152). On the web Home has one more
state: an account with live trackers of which none is logged by hand day by
day (each counts itself, is Books or Films, is a project or is past the free
limit; `homeModel.js#nothingByHand`, which gives those trackers in check-in
order, or null). Home then lists them under `Your trackers`, drawn as
today's rows are, each with its own button (`Add`, `Log`, `Open`, none for
one that counts itself), and under them a card: `Nothing to log each day
yet`, `Make a tracker for something you do most days. Then log it here in
one tap, or let a check-in ask you about it.`, button `New tracker` (the
words are `NOTHING_BY_HAND`). While it shows, `Set up a check-in` is not
drawn. What the specs quote that changed: (1) the web's `Your projects` row
and its `projectsOnly` are gone, that account being one of this state's (11
§3.2's item 5 and its iPad paragraph); (2) `useHomeModel.js`'s model has
`standing`, and its `counts` no longer carry `projects` or `projectNames`.
`todayTrackers`, `steadySplit`, the one-tap rules and every other word of
Home are as they were. The harness's new variant, `only:<names>`, is left
out of the preview fixtures the exporter writes (`preview-fixtures.mjs`).
`scripts/check-home.mjs` asserts the new state. `export-trackerkit-data.mjs`
was run with Node 22 and wrote nothing. No Swift changed: the session was on
Linux and compiled nothing.

**Trackers is grouped by area until you choose (2027-01-01; web D-53, plan
Phase 28).** The web's list and board, which share one grouping, were by
check-in unless the address said `?group=folder`; they are now by area
unless it says `?group=checkin`, and a plain address, `?group=folder` and
any other value are all by area (`utils/boardGroups.js#DEFAULT_GROUP`,
`groupFrom`, `groupQuery`; `GROUP_CHOICES` is the select's order and words,
Area first). Carried the same day (C-320, 12 §1.2 and §1.3):
`TrackersViewState.Grouping` has `start` (`.folder`), `init(address:)`,
`query`, `choices`, `label` and `phrase`, and everything that began by
check-in begins there (a new scene's state, a stored word it doesn't know,
`openList()`, `openBoard(key:)`); `DeepLink` reads an address's grouping
through `init(address:)`; `GroupSelect` draws `choices`. A scene still keeps
the grouping it last showed. `export-trackerkit-data.mjs` reads
`boardGroups.js` since, and writes `Fixtures/trackers-grouping.json`, which
`TrackersViewStateTests` holds the Swift to; it and the fixtures' README are
all the exporters wrote. The Swift was edited on Linux: the package's suite
ran there, and the app's files and its tests (`DeepLink.swift`,
`GroupSelect.swift`, `PreviewJourney.swift`; `DeepLinkTests`,
`AppRouterTests`, `TrackersViewModelTests`; the UI tests `TrackersTests`,
`TrackerPageTests`, `ShellTests`) were only parsed (`swiftc -frontend
-parse`), not built, run or seen. The UI tests that were written against
the check-in grouping now open `?group=checkin`, so each keeps the screen it
was written against; `testAreas` opens a plain `/trackers`.

**When an automatic figure was (2027-01-01; web plan P33.4, web spec
§10.75).** Carried the same day, with C-246 amended and no new ruling: the
app does what the web does. In Friends, on a profile and on Home an entry
stamped with its day alone is when the index last heard of it, in its words
and its place (`Dates.countedAt`, `dayEnd`, `FriendsFeed.itemTime`, Home's
`friendsToday`), where it was placed at noon UTC and said no time; and what
was counted for someone in a day is a card of its own
(`FriendsFeed.clusterItems`, `firstLead`; 05 §2.10.9, 06 §1.9 and §2.3).
One of what a source counts is singular on someone else's figures too, as it
was on your own ("1 post"): a `FeedItem` carries its tracker's `connection`,
which `FigureHelpers.itemTracker` hands to `Connections.unitFor` (05 §2.21.2,
06 §2.2, §2.3 and §2.5, 07 §2.3). Every unit the app writes has its singular
now (articles, links, episodes, replies, Rocksky's plays: a known source's
`units`, and `unnamedUnits`).
The exporters read nothing of it. The Swift was edited on Linux: the package's
suite ran there and no view changed; the app was not built, run or seen.

**A friend's card is one sitting (2027-01-01; web D-59, plan Phase 33, web
spec §10.67).** Carried the same day, with no ruling of its own: the app does
what the web does. A card of what no check-in asked for closes after 15 quiet
minutes, measured from its earliest entry, where it was an hour from its
newest (`FriendsFeed.sessionGapMin`, 06 §1.9 and §2.3); a tracker logged more
than once on a card has a line for each log with its time, and its chip the
total or the bare name (`cardWords`); a yes or no said twice, same day and
note, is one item (`foldRepeats`); and `clearDay` deletes every record of a
day, whichever app wrote it, and gives them back for Undo (02 §2.11, 05's
`deleteEntry`), or only this app's with `own: true`, which a check-in's Undo
asks (11, `CheckinFlowEngine`). `ActivityPage` keeps the card it was opened
from whole (`gapMin: .infinity`). The exporters read nothing of it; the
harness gained the variant `sittings`, so `export-trackerkit-data.mjs` wrote
`fixture-sittings.json` and named it in the two lists. The Swift
was edited on Linux: the package's suite ran there, no view changed, and the
app was only parsed (`swiftc -frontend -parse`), not built, run or seen.

**What a friend logged, as a sheet (2027-01-01; web D-62, plan P36.1, web spec
§6 "What a friend logged", §10.72).** Not carried (I-162). On the web a press
on a chip of a friend's card, on its note or on its route opens that log as a
sheet: what was logged, About this tracker, the card's like and replies, and
Track this too. 13's friend card draws its chips and notes as text. A feed
item on the web carries its tracker's record for it (`trackerRecord`), which
the app's `FeedItem` does not. No exporter reads any of it.

**Who can see a check-in, on first run's last step (2027-01-01; web spec §6
"First run, who can see a check-in", §10.48).** Carried but for the
check-in's own row (C-321, I-153). The owner sent a phone shot of the web's
step with Books alone: it said `Anyone can see when you check in and what
you skip. …` though no check-in was made, and Books' menu had two words with
no reason. On the web now: (1) that line is `firstRun.js#checkinsLine(plan)`,
said only while the step makes a check-in or adds to one, in the words of
those (`checkinSetup.js#listPrivacyLine`), where it was `PRIVACY_LINE`
whenever a time was ticked; (2) `firstRun.js#libraryLockLine(ideas, {
spaces })` says once, under the list and only where spaces work, why Books
and Films have no third word: `Books can’t go in a private space: it’s kept
in Bookhive, where anyone can see it.`; (3) where a private check-in can be
kept, each check-in the step makes has a row of its own, Public or A private
space (`planCheckins`' `chosen`, each planned check-in's `who` and
`choices`, `checkinRows`, `checkinsToPick`), and the lock line has two more
forms (`spaceMeans({ trackers, checkins })`; `SPACE_MEANS` is unchanged).
The app has (1) and (2): `FirstRun.checkinsLine`, `FirstRun.libraryLockLine`
and `FirstRunState`'s two properties, held to the web by `first-run.json`
(each `joins` row's `line`, and `locks`), and `SetupStepView` draws them
(11 §9.3). (3) needs private check-ins, which the app doesn't have (I-148).
`planCheckins`' new option is one the app never passes, so its plan and its
sentence are as they were. `export-trackerkit-data.mjs` was run with
Node 22 and wrote `first-run.json` and the fixtures' `README.md`. The
package's first-run suites pass on Linux; `SetupStepView.swift` was only
parsed (`swiftc -frontend -parse`), not built, run or seen.

**Full access without paying (2027-01-01; web D-55, web spec §10.62).**
Everything a supporter has also goes to people on a list admins keep and to
every current member of Anisota (`sql/037_full_access.sql`). What the specs
quote that changed: (1) `/api/stripe/status`'s `source` may be `anisota` or
`grant`, only when nothing paid for counts, `sources` may hold them, and the
answer has `admin`; (2) `limits.js#cleanReading` keeps `via` for those two
alone and `endedWords(via)` begins `withoutSupportWords`'s sentence, which is
as it was for everyone else; (3) the privacy policy has a paragraph and a line
more, and `POLICY_DATE` is January 4, 2027 (`Terms.policyDate`;
`TERMS_VERSION` is unchanged, so nobody is asked again). Carried (C-322): the
sheet's sentence, the row's word, `SupportReading.via` and the words of what ended, held to
the web by `limits.json`. Not carried (I-156): the page that keeps the list.

**A card that leaves the feed (2027-01-01; web plan P7.13, web spec
§10.59).** Not carried (I-154). On the web's Friends feed a check-in of
your own that you delete, or take off your profile, from its card's More
leaves at once, whatever the AppView still answers, and its card closes up
(240ms; the cards under it move up), Undo opening its place again. What
the specs quote that changed: (1) `utils/feedItem.js` exports
`ownRowGone(item, { did, trackers, entriesByTracker, gone })`, which
`hooks/useFriendsFeed.js` asks of each of the AppView's rows before
`mergeOwnItems`: true of a row of yours whose entry the store holds off
your profile, whose entry this page deleted this session
(`state/deletedHere.js`, new: the public at-uris the store's enqueue saw
deleted and not put back, in memory), or whose tracker is deleted here or
off your profile; never of a row the store doesn't hold and didn't delete
(13's friend card, `FriendsFeedModel.goneFromProfile`, which goes by the
tracker alone); (2) the toast after `Take {who} off your profile` carries
`Undo` (6 s, so a toast with an action's 8), which calls
`setEntryVisibility(…, 'public')`; the toast after `Make {who} public` is
as it was (13's More menu on your own card quotes both as 4 s with no
action); (3) `ui/Presence` and `utils/listPresence.js`, new, draw a feed
card leaving and arriving; a card re-keyed by losing its first entry stays
the card on the page. `myFeedItems`, `entryOnProfile`, `mergeOwnItems` and
`clusterItems` are as they were, so `FriendsFeed`, `FeedItem` and their
fixtures hold. `scripts/check-friends.mjs` asserts the new rules.
`export-trackerkit-data.mjs` was run with Node 22 and wrote nothing. No
Swift changed: the session was on Linux and compiled nothing.

**How a tile is drawn (2027-01-01; web D-58, plan P32.1 and P32.2, web spec
§10.65).** Not carried (I-159). On the web's board (1) a tile whose goal adds
up over longer than a week (`boardTiles.js#outlastsWeek`: a total for the
month or in all, one by a date, a monthly limit) starts as the goal's
progress, kind `progress` with `chart: { value, max, mark? }`, where 12 §4.4
has the week's bars or boxes; (2) Edit opens the pictures a tracker can be
drawn as, and the pick is a `tile` field on its record (all six tracker
lexicons: `progress`, `week`, `calendar`, `year`, `figure`). Every other tile
is as 05 and 12 say, and `tileModel`'s callers on the landing and
`previewModel` are untouched. `export-trackerkit-data.mjs` was run with Node
22 and wrote only the harness's new `tiles` variant (`fixture-tiles.json`, its
name in `fixture-default.json`, its row in `preview-worlds-london.json`).
The model reads the field (`TilePicture`, 01 §2.3) and nothing acts on it.

**How precise a measured tracker is (2027-01-01; web D-54, plan P8.8).** Not
carried (I-155). On the web a measured amount, and a form's measured column,
has How precise beside its Unit, and its record may carry `precision: {
unit, places }` (`app.ethogram.number` and the dataset's `#field`, a
`#precision` def of their own): the places it is read and typed at, for
whoever reads it in that unit. No stored figure changes by it. What the specs
quote that changed: (1) `units.js` exports `placesOffered`, `cleanPrecision`,
`precisionFor`, `decimalsOf` and `stepOf`, `measureOfSpec` adds a `precision`
where there is a valid one, and `formatNumberIn` and `formatMeasure` take
`places`; (2) `figures.js#figureDecimals` and `figureStep` go through
`decimalsOf` and `stepOf`; (3) `figureHelpers.js` exports `typedPlaces` and
`typedInputMode`, and `typedToStored` rounds to the places chosen; (4)
`trackerForm.js` exports `setPlaces` and `setColumnPlaces`, `draftMeasure` and
`columnMeasure` say `places`, and `precisionOptions` takes the places offered;
(5) `measureRecord.js#cleanMeasure` keeps `precision` only where it measures;
(6) `goalPace.js#rateWords` prints what is left to a tenth where its own
places would print it as nothing. With no `precision` every one of them
answers as before, but for (6), which also reaches a typed unit in whole
figures. What the app should do with a record that has one, by reading its
code (not run): it reads at the unit's own places; a save in settings keeps a
tracker's, since it writes only the keys that changed; but a save that changes
a form's columns writes them whole from rows that don't hold it, so a
column's is lost. `export-trackerkit-data.mjs` was run with Node 22 and wrote
nothing. No Swift changed: the session was on Linux and compiled nothing. The
model has read the key since later that day (`PrecisionDef`, on a number
tracker and a form's column: 01 §1.2, §2.2), since the suites over the
lexicons fail on a key no lens reads; nothing else of it is carried.

**No number atproto can't hold (2027-01-01; web plan P7.15, architecture rule
23).** Nothing to carry was found by reading, and none was run: the app's
figures are `Int` from the draft on. What the web has that the app hasn't is a
guard: `scale.js#numberFault`, asked by the store before it changes anything
and by the queue (`refuseFigures`), for a fraction or a figure past 2^53, and a
connected day past it left out. `trackerDraft.js#clamp6` truncates now, as the
Swift did (05).

**The ideas (2027-01-01; web D-60, web plan Phase 34, web spec §6 "Ideas",
§10.70).** Carried the same day (C-324), written on Linux: the core is
tested there and the screens were only parsed. What the specs quote that
changed on the web: (1) the catalogue, 159 presets in 23 groups where 05
§2.33, 11 and 12 quote 77 in 15; it is no longer quoted anywhere, and 05
§2.33.0 says what holds; (2) a preset's goal may be a goal for the year
(`utils/yearGoal.js`, `utils/presetGoal.js`, new), built on the day the
tracker is made, so no preset carries `dueInDays`; (3) first run's fifteen
chips are catalogue presets with a second line (`utils/presetNotes.js`,
new), More ideas is the groups as chips, and the last step says under each
pick what it will be (`trackerForm.js#ideaLine`, new); (4) New tracker lists
the ideas of the kind picked (`ideasForKind`, `kindIdeasTitle`, new) and the
kinds' examples changed; (5) an area template ticks its group's `starter`
and there are 25 of them; (6) `healthData.js` has three more groups of
words. `ideas.json` is new, and `onboarding-presets.json`,
`preset-fields-london-2026-10-18T2020.json`, `first-run.json` and
`tracker-marks.json` were written again.

**Challenges of nearly any kind (2027-01-01; web D-57, web plan Phase 31,
web spec §10.64).** Not carried (I-158), but for the preview. What the specs
quote that changed on the web: (1) New challenge's Something new has twelve
kinds (13 §8 has the app's five), the seven new ones set up with New
tracker's editors (`utils/challengeMake.js`, new), a Counts select for a form
or a workout, and Count it with on the last step (`groups.js#countModel`);
(2) the challenge lexicon's `#template` may carry a `connection`, which the
app keeps (`ChallengeTemplate.connection`, 01) and doesn't act on: joining such
a challenge with a new tracker makes a plain amount to log by hand, as it did; (3) in a group's challenge
`compatibleTrackers` also gives your public trackers, and a member may be
counting with one: the app's board has no rows for it, so that member shows
no figure; (4) More has Count it with another tracker; (5) the join cards
read `Your Run tracker` and `A new tracker for this`, and the refusal
`A tracker in a private space can’t count for a challenge outside it.` where
02 and `StoreTypes.swift` quote the older one; (6) `sql/036`'s board has one
more column, `measure`, and rows for averages, forms, workouts and projects;
the app asks for the columns it did, and reads such a board's totals in the
unit it has. Carried: `PreviewAppView` computes the board as 036 does, held
to the web's stand-in by `preview-worlds-*.json`.

**Feedback (2027-01-01; web plan P35, web D-61, web spec §10.71).** Not
carried (I-161). The web has a public feedback board at `/feedback`: bugs,
suggestions and questions that people send, vote for and reply to, kept in
userinput.app's `app.userinput.*` records in each sender's own repo, with
the board's owner and moderators setting a status, pinning, hiding and
closing replies. What the specs quote that changed: (1) Settings' rows gain
`Feedback` in the group that holds `Support the app` (12's settings rows),
opening the board; (2) Delete account's "This stays" list gains `Feedback
you sent, and your votes and replies there` (`utils/accountDeletion.js#staysLines`,
web contract §13.1; the app's own list is its own and is unchanged);
(3) the privacy policy has a Feedback line, a sentence under access to
other apps' data and Microcosm under the services relied on, with
`POLICY_DATE` and `TERMS_VERSION` as they were; (4) the backend declares
nine more collections (`backend/lib/scopes.js`' `INTEGRATIONS.userinput`),
asked for by the web's step-up and never at sign-in, so the app's sign-in
is unchanged. Everything else is new files (`utils/feedback.js`,
`services/feedbackService.js`, `state/feedbackStore.js`,
`screens/feedback/`). `scripts/check-feedback.mjs` asserts it.
`export-trackerkit-data.mjs` was run with Node 22 and wrote nothing. No
Swift changed: the session was on Linux and compiled nothing.

**Community challenges (2027-01-02; web plan P55, web D-81, web spec §10.93).**
Not carried (I-183). On the web a public challenge in the app's own account is a
community one: it has a page (`/community`), a section on Groups and challenges
and a line in Notifications. The records are ordinary challenges, so this app
opens, joins and ranks one as it does any public challenge. What the specs quote
that changed: (1) a challenge's line reads "Community challenge · 214 people" on
the web for those, where this app says "Public challenge"; (2) New challenge asks
what it's about (the record's `description`, which the app's edit already has),
and the web's challenge page shows it for every challenge, which 13's doesn't;
(3) Friends' featured card offers a community challenge before a stranger's; (4)
Notifications has a row of a new type, `community`, made on the device and never
sent by the index, so the app meets none; (5) the privacy policy's line about
updates names them too, with `POLICY_DATE` moved on (`Terms.policyDate`,
`terms.json`) and `TERMS_VERSION` as it was.

**Inviting friends (2027-01-02; web plan P52, web D-78, web spec §10.90).** Not
carried (I-180) but for how someone who earned their support is spoken to
(C-338). What the specs quote that changed: (1) an invite has an address of its
own, `/invite/<handle>[/challenge/…|/group/…]` (`utils/inviteLink.js`), where
the web's links were `/?ref=<handle>`; the app still gives those, and they still
count, but one of the new addresses opened in the app names nothing it knows
and goes wherever an unknown address does; (2) Friends' Invite, a challenge's
Share and a group's page open one sheet, and Friends and You have a card; (3)
first run asks who invited them first, as a step of its own, with Also follow
them ticked; the app asks in the profile step as before; (4) the supporter
status's answer has `invites`, which the app doesn't read, and a new `source`
and `sources` word, `invites` (C-338); (5) the privacy policy and the terms have
a line each, with `POLICY_DATE` moved on (`Terms.policyDate`, `terms.json`) and
`TERMS_VERSION` as it was; (6) `sql/042`'s private table is in the preview's
catalogue (`fixture-catalogues.json`).

**Updates (2027-01-02; web plan P42, web D-68, web spec §10.80).** Not carried
(I-171). The web has a page of news about the app at `/updates`, written in it
and kept as standard.site's records (`site.standard.publication`, `…document`)
in the app's own account, and lists them in Notifications. What the specs quote
that changed: (1) Settings' rows gain `Updates` (12's settings rows) and the
landing's foot a link; (2) Notifications has a row of a new type, `news`, which
the web makes on the device and the index never sends, so the app meets none;
(3) the unread count is the web's own, so a device of each app can differ by an
update nobody read; (4) the privacy policy has a line for it, with
`POLICY_DATE` and `TERMS_VERSION` as they were; (5) the backend declares two
more collections (`backend/lib/scopes.js`' `INTEGRATIONS.standard`), asked for
by the web's step-up and never at sign-in, so the app's sign-in is unchanged;
(6) `utils/feedback.js`'s way of counting characters is `utils/graphemes.js`
now. Everything else is new files. `scripts/check-news.mjs` asserts it. No
Swift changed.

**Which Bluesky app things open in (2027-01-02; web plan P46, web D-72, web spec
§10.84).** Not carried (I-175). On the web a profile's Open on Bluesky, View on a
post just made and the composer's new Open in another app go to the Bluesky app
picked in Settings, or open a list of seven to pick from. What the specs quote that
changed: (1) `utils/shareCompose.js#bskyPostUrl` is gone from the web (06), where
an app's address is `utils/bskyLinks.js`'s, over Aturi's `@aturi.to/waypoints`;
the app keeps `ShareCompose.bskyPostUrl` and goes to bsky.app; (2) a profile's
More says `Open in Anisota` once an app is picked; (3) the composer has a
second small button beside Copy link; (4) Settings' Sharing gains `Bluesky app`
after Post to Bluesky as you log; (5) one optional field is new, `bskyApp`, on
`app.ethogram.preferences` and `app.ethogram.privateSettings`: the model reads and
keeps it (01 §2.7) and nothing acts on it; (6) the privacy policy's Bluesky posts
line says what an app you take a post to gets, `POLICY_DATE` as it was. No
exporter reads any of it. `scripts/check-bsky-apps.mjs` asserts it.

**So many times a month (2027-01-02; web plan P48, web D-74, web spec §10.86).**
Not carried (I-177). For a yes or no whose streak goal is by the week, the month or
the year (with no `rate`), the web says where the period stands and not its streak of
whole periods. What the specs quote that changed, all over the new
`utils/timesGoal.js`: (1) `boardTiles.js#tileModel` is `kind: 'times'` (a slot for
each time) or `'progress'` past twenty, "1" "of 4 this month", and `rowFigure` the
same in one line, where both said "0 month streak"; (2) `trackerPage.js#heroModel` is
"This month", "1" "of 4 times", with `slots` and "3 to go, 14 days left.", and
`weekStats` has no Days done and missed for one; (3) `homeModel.js`'s row and its
table of the week ("1 of 4 in Oct"), and `checkinFlow.js#cardMeta`, say the count;
(4) `dates.js` exports `monthShort`. The exporters were run and wrote nothing:
none of their fixtures holds these words, and the harness's `times` variant is left
out of the app's sample accounts (`ios/Tools/preview-fixtures.mjs`).

**The emoji and colour follow the name (2027-01-02; web plan P51, web D-77, web
spec §10.89).** The core's part is carried, New tracker's is not (I-179). On the
web a new tracker takes its emoji from the words of its name, and a label colour
that goes with it, until either is picked by hand, and the emoji sheet takes one
press. What the specs quote that changed: (1) first run gives a typed idea its
emoji by the new word list and a colour too, where it had none (05 §2.7.5;
`FirstRun.ideaMark` over `TrackerMark`, `Resources/tracker-words.json`);
(2) `emojiSearch.js#emojiForWords` is gone, and `EmojiSearch.emojiForWords` with
it; (3) on the web New tracker's Details never reads "Pick an emoji" and never
holds Next for one (11 to 13 still describe the app's, which does:
`trackerForm.js#createBlocker` and its `EMOJI_BLOCKER` stand); (4) the web's emoji
sheet has no Cancel and "Use 🎸", while `pickers.js#useEmojiWords` stays for the
app's. `check-tracker-mark.mjs` asserts the web's.

**Coffee (2027-01-02; web plan P56, web D-82, web spec §10.94).** Not carried
(I-184). On the web Coffee is a third library beside Books and Films, kept in
Arabica (`social.arabica.alpha.*`). What the specs quote that changed: (1)
`trackerForm.js#KINDS` has a thirteenth, `coffee`, after `films`, and
`KINDS_WITHOUT_IDEAS` with it; (2) `library.js` (14) has `LIBRARIES.coffee`,
`yearlyLibraryOf`, and no longer takes a connection with a condition for a library
that has none; (3) `onboardingPresets.js` has `coffee-brews`, last under Food and
drink; (4) `appSuggestions.js` has Coffee after Films; (5) `GLYPH_EMOJI` has `cup`;
(6) the landing's shorter item reads "Books, films and coffee"; (7) the policy has a
Coffee line, `POLICY_DATE` as it was; (8) Delete account says what stays in Arabica.
`export-trackerkit-data.mjs` and `preview-fixtures.mjs` leave each of these out, so
the only line they write is one more name in `tracker-marks.json`. In the app such a
tracker is a connected number, which fills itself in and is counted the same.

**A group or a circle (2027-01-02; web plan P58, web D-84, web spec §10.99).** Carried,
words and all (C-336): an Atmosphere Group is a group, and a private group is a circle.
What the specs quote was changed with it (04 §3, 05 §2.31, 06 §2.8 and after, 12 §9, 13
§2.4 and §6 to §8, 25). Three places where iOS said better than the web are the web's now
too: a challenge in an Atmosphere Group says Group (C-301), Friends lists the group as
itself (C-294), and Delete account says what of one stays (C-302). `check-groups.mjs`,
`check-home.mjs`, `check-spaces.mjs` and `check-account-deletion.mjs` assert the words.

**Sharing one tracker or one log (2027-01-02; web plan P19.7, web D-44, web spec
§10.98).** Not carried (I-188). On the web the three dots on a friend's card, a
tracker's page, a history row, a journal entry, a session and a public tile begin with
Share: that page's own address with `?ref=`, only where it has a card of its own. What
the specs quote that changed: those menus' items and the names of their buttons ("Change
or share the entry from …", "More: share Run, report it or block Mira Okafor"). The
addresses are ones the app already opens.

**Names and pictures where they were missing (2027-01-02; web plan P7.25, web spec
§10.100).** Not carried (I-189). What the specs quote that changed: (1) someone else's
tracker's eyebrow (12 §9) is the owner's picture and `Mira Okafor’s tracker` signed in
too, and `Whose it is` says their name, their handle under it; (2) Home's strip (11) says who
under its count, `homeModel.js#friendsNames`; (3) `groups.js#boardRows` passes a row's
`avatar` on as `avatarSrc`, which the exported fixtures never have.

**A group's address checked as it is typed (2027-01-02; web plan P57, web D-83, web
spec §10.97).** Not carried (I-187), but the server's half holds here by itself: an
admin of People with full access may start a group with an address or a name kept for
us, since `/groups/rpc` decides. What the specs quote that changed: (1) New group's
address (13) shows a check, a cross or an arc, its words from
`atgroups.js#addressView`, over `GET /groups/address`; (2) a refusal is said at the
field it is about, no longer in the foot; (3) a start may be refused `NotOperator`
(`groupErrorWords`), whose words are the server's. `check-atgroups.mjs` and the
backend's `check-groups.mjs` assert it.

**Which publications an articles tracker counts (2027-01-02; web plan P53, web
D-79, web spec §10.91).** The count is carried (C-339) and the picker isn't
(I-182). On the web a tracker over standard.site's or Leaflet's articles can count
only the publications picked, one or several. What the specs quote that changed:
(1) one optional field is new, `orEquals`, on `#connectionFilter` (01 §2.2), and
with it `connection.js`'s `testFilter` and `cleanConnection` (05 §2.21); (2)
`connectionForm.js` (05 §2.22): `summaryRows` has a row `Only in` after Counts,
`conditionWords` joins the values with "or", `previewWords` says "None are in the
publications you picked." where that is why, and `readyConnection`'s blocker has
`Pick a publication`; (3) `copyTracker` (someone else's) and
`templateFromTracker` (here only the first, I-158) leave the pick behind; (4) the privacy policy's line about
your other apps' records says whose host is asked for a publication's name,
`POLICY_DATE` as it was. `utils/publications.js` and `hooks/usePublications.js`
are new. `scripts/check-connection.mjs` asserts it.

**What each tap of a count adds (2027-01-02; web plan P7.23, web spec §10.95).**
Not carried (I-185). Somebody typed their goal, 26, into New tracker's "Each tap
adds", then pressed the "+26" it made and had no way back. What the specs quote that
changed: (1) a count's details and How you log it (12 §10.5 and
§11.4) say "Each tap adds 1" as a sentence with a Change button,
which opens the stepper (`trackerForm.js#tapAddsWords` and `tapStep`, new), and the
unit has the row to itself; (2) a count's plus in a row, on a tile and at the foot
of its page is `hooks/logNow.js#stepNow`, which toasts "Added 1 to Water" with Undo;
(3) `addSheet.js#loggedWords` takes no day's total (null) and then leaves it out,
and is otherwise as it was. `logNow.js` moved from `screens/add/` to `hooks/`. No
exporter's output changed. `check-add-sheet.mjs` and `check-tracker-form.mjs` assert
the web's.

**A sheet opens with the keyboard down (2027-01-02; web plan P7.24, web spec §8,
§10.96).** Not carried (I-186). On a touch device no web sheet takes keyboard focus
as it opens or changes step. What the specs quote that changed: the exceptions 10
§8.1, 11 §2.17, 12 §1 and C-202 name are fewer. A note `Add a note` opens, the name
New board and Rename open, New area's Name and the search a book's or film's Back
brings back no longer take focus on the web; the big number tapped to type it, a new
condition's field and Find people's search still do. `mobileAutofocus.js#sheetFocus`
is new. No exporter's output changed. `check-shell.mjs` asserts the web's.

**Trackers dragged into your own order (2027-01-02; web plan P54, web D-80, web
spec §10.92).** Not carried (I-181). On the web's board Edit lets a tile be dragged
to another place in its group, or moved by two buttons in its sheet, whose title is
"How Books is displayed" now. What the specs quote that changed: (1) an area's move
is a write of its members and a check-in's of the order it asks in, as they always
were, so the app draws both; (2) the trackers in no area or no check-in may carry a
`position` (an integer, on all six tracker lexicons; the lower the earlier, those
without one first), and `boardGroups.js`' `checkinGroups` and `folderGroups` draw
them by it, where the app's `BoardGroups` still draws the last edited first;
(3) `copyTracker` never copies it, the app's either (02 §2.15). The model reads and
keeps it (01 §2.3), and nothing else acts on it. No exporter's output changed.
`check-tile-order.mjs` asserts the web's.

**Beta (2027-01-01; web spec §7 "Beta").** Not carried, on purpose, so there
is no question to answer: the web draws a `Beta` tag beside the app's name
and says `Ethogram is in beta, and parts of it may change.` in Settings'
About (`constants/app.js#APP_STAGE`, `APP_STAGE_LINE`), and the app says
neither (`docs/ios/app-review.md`, "What review may object to"). No Swift
changed and no exporter reads either word.

**Today on a board tile (2027-01-01; web spec §10.60).** Carried the same
day; no ruling, since the app does what the web does. (1) A yes or no's
streak tile reads `5 day streak` where it read `5 days running`, by the
goal's cadence: `TrackerPage.streakPeriod(_:)` (`day`, `week`, `month`) is
asked by `BoardTiles`' tile, its summary and the row's words, and by the page's head
as before (05's `tileModel`, 12 §4.4). New tracker's preview
tile says `0 day streak` (`TrackerForm+Preview.swift`). (2) A tile's name is
15pt on 17pt lines, its head padded 1.5 above and below (`Tile.swift`; 10
§9.9's Tile). (3) The "still to come" outline is 1.5pt in counted dashes:
`DashedOutlineGeometry` (TrackerKit, `ChartGeometry.swift`) over the web's
`ui/dashes.js`, drawn by `dashedOutline(_:in:)` and by `MiniLine`'s hollow
dot (10 §3.5 and its charts). `export-trackerkit-data.mjs` was run
with Node 22 and wrote `landing-play-london.json` (the landing's Stretch).
The package's suite passes on Linux but the four `TypedNumberTests` checks
that fail there only; the app's files were only parsed
(`swiftc -frontend -parse`), not built, run or seen.

**Bluesky follows from Friends, and a profile that isn't here yet
(2027-01-01; web plan P29.1 to P29.3, D-56).** Not carried (I-157). On the
web, Friends' "You follow them on Bluesky" no longer reads the newest 200
follows through Bluesky's AppView (`friendsService.loadBskyFollows`, which
is gone from the web) nor needs a public tracker: it reads the whole follow
list from your own repo and asks the index who is here, as 27 does for the
setting (`bskyGraphService.readBskyList`, `accountsHere`), lists whoever is
here and not followed here yet, shows on a phone as one row that opens a
sheet, and has `Follow all`, which turns on 27's setting for follows
(`setBskyGraph`, blocks as they were); a Following feed with nobody in it
says when none of them is here. A profile of an account whose own host lists
nothing of this app's in its repo (`friendsService.loadAccountHere`,
`com.atproto.repo.describeRepo` with no sign-in) says `{Name} isn’t on
Ethogram yet` in place of its tabs, level and counts, with `Invite them`.
No lexicon, SQL, consumer or backend change. What the specs quote that
changed: 03's `loadBskyFollows` (§3.18 there) is no longer the web's, and
13 §2.11's model is the earlier one; both stand as what the app does.
`utils/friendsBluesky.js` keeps `midSentence`, `tracksLine`,
`blueskySuggestions` and `SUGGEST_MAX` as they were (`blueskySuggestions`
gained an optional `here`, absent = as before), so `FriendsBluesky.swift`
and its tests still hold; no exporter reads that file. The harness gained
someone on Bluesky who isn't here (Greta Lindqvist, `socialFixture.mjs`'s
`ELSEWHERE`) and the variant `no-follows`, which the exporter carries into
the app's sample account: `fixture-people.json` lists her,
`fixture-no-follows.json` is new, and `fixture-default.json` and
`preview-worlds-london.json` name the variant.

**Friends opens on All (2027-01-02; web D-65, web plan P39.1, web spec
§10.76).** Not carried (I-167). Two things 13 §2 quotes changed on the web.
(1) **Where it opens** (13 §2.1): on the view last pressed, and on All where
that is Following and nobody you follow has logged anything for three days, or
you follow nobody, with one line over the feed ("Nothing new in Following, so
this is everyone.", "You don’t follow anyone yet, so this is everyone."). The
rules and words are new in `utils/friendsFeed.js` (`quietFollowing`,
`newestTime`, `standInWords`); nothing there that the app ports changed. (2)
**The Invite menu** (13 §2.2, §2.3) is gone: one button that says `Invite`
(named `Invite friends`) opens the share sheet with 13's url, title and text.
The app's `FriendsView` and `InviteMenu` are still 13's. The exporters wrote
nothing.

**A group's members (2027-01-02; web plan P7.19, web spec §10.77).** Not
carried (I-169). On the web a group's page, of either kind, shows its first
five members and `See all`, which opens a page of its own, `Members`, with a
search by name, handle or role; whoever runs the group is first there and on
the group's page. Waiting to join is the same since later that day (web plan
P7.20): the newest three, a message cut at about 120 characters, and
`See all 24` to a `Waiting to join` page. 13 describes the app's pages, which
list everyone. No record, rule or word the two share changed.

**You is your profile (2027-01-01; web D-63, web plan P37.1, web spec
§10.73).** Not carried (I-166). The web's You is no longer D16: it is
someone's profile (13 §5) pointed at yourself, with Trackers, Check-ins and
Badges, and the settings rows 13 §13.2 lists on it are on Settings alone, a
button beside the picture. The app's `YouView` is still 13 §13.2's. No rule
or word the two share changed, and the exporters wrote nothing.

**The consistency pass's Low findings (2027-01-01; web plan P7.11, web spec
§10.66).** Not carried (I-160). The 22 Low findings of the audit behind
I-150 are mended on the web. Each is how the web draws something; none
changes a record, a rule the two apps share, or a word. What the specs quote
that changed on the web: (1) **first run's phone top row** (11 §9, "Chrome")
is a flow's: the mark or Back, the segmented progress with `1 of 3`, then
`Skip`, the sync words always on a line of their own under it, and the foot
one full-width button on every step with what is picked on the line over it;
`useSyncFit.js` is gone from the web, and the app's `FirstRunBar` is still
the row 11 describes. (2) **A session's category in the log sheet** (11's
`PickGroup` `Category`) is chosen from `timeTracking.js#categoryChoices`,
the page's own choices, so it ends with `No category`; `categoryOptions`
stays in `timeEntry.js`, tested, and is what the app's sheet lists
(`LogSheetState.categories`). (3) **A tracker foot's second action** (12
§7.4's table, §8.1) is a pick in the tracker's colour for `Add past` and
`Log a past one` too, which 12 has as secondary buttons. (4) **Track this
too** on someone else's tracker is in the page's foot on a phone and a row
under the head on desktop, with one line saying what it makes. (5) **The tab
bar** is not shown on a phone on pages further in from a page with its own
foot (a tracker's History and Settings, a group's page); the app's tab bar
is the system's. One token is new in `tokens.css`, `--checkin-ring` (the
check-in hero's edge in dark), in the check-in surface group, which no Swift
table reads: `export-tokens.mjs`, `export-trackerkit-data.mjs` and
`export-collation.mjs` were run with Node 22 and wrote nothing. One Swift
comment changed (`FirstRunBar.swift`, where it named `useSyncFit.js`), and
the file was only parsed: the session was on Linux and built nothing of the
app.

**Finding people asks an index of every account first (2027-01-01; the
owner's ask, web data-map §3.7).** Carried the same day (03 §1.2, §2.8.5 and
§3.8). Every search for a person by name or handle, the sign-in's field
included, asked Bluesky's public AppView alone; it now asks
`https://typeahead.waow.tech`, a community-run index that answers the same
method, and Bluesky where that fails, hasn't answered in two seconds or finds
nobody. One that failed is left alone for a minute. `onError` hears a search
only when neither answered. An AppView chosen on the device is still the only
one asked. In Swift: `HostSettings.peopleSearch` and `peopleSearchHosts()`,
`PublicAppView.get`'s `at:` and `timeout:`, and `BskyService`, which keeps
the minute, so it is made once (`AppServices`). Two things are the app's own:
a search whose task was cancelled leaves nobody alone, since SwiftUI cancels
one at each letter typed; and the app names itself to neither host (the
index's docs ask native apps for an `X-Client` header, which the app doesn't
send until the owner says so). No words changed ("People on Bluesky", "No one
on Bluesky matches “x”."). The policy has a line for it, under January 3, the date the
day's other changes had given it (`Terms.policyDate`, `terms.json`).

**New artists and New albums, from the plays (2027-01-01; web D-45's 11, web
plan P20.7).** Not carried (I-200, a number taken clear of the open pull
requests). The web's catalogue of suggestions (05
§2.28a, C-314) has two more entries after Articles published: New artists and
New albums, over the three collections Songs played reads, each a number
tracker whose connection counts new values (`metric` `distinct`) of a name:
`artists.artistName` and `releaseName` in a teal.fm play, `artist` and
`album` in a Rocksky scrobble. On the web an entry now has a `metric` and a
source a `field`; such a row's figure is the different names played in its
window, with the verb `played` ("12 played in the last 7 days · teal.fm");
`trackedSuggestion` asks that a tracker count the same way, and for new
values the same field; and `sameIdea` leaves the preset `music-artists` out
of More ideas while New artists is suggested, where `sameLabel` alone left
out Songs played. The app's `AppSuggestions` has the six, its `tracked` asks
for a count, and `FirstRunState` goes by `sameLabel`: all as 05 describes, so
no spec is edited. A tracker made from either row on the web is an ordinary
connected one, which the app counts and shows as it does any (`Connections`
has `distinct`). `Fixtures/first-run.json` is unchanged, because none of its
plays names an artist or an album: `export-trackerkit-data.mjs` was run with
Node 22 and wrote nothing (143 files). No Swift changed, and the session, on
Linux, built nothing of the app.

**“Not in a check-in” alone has no heading (2027-01-01; web spec §10.68,
plan P28.4).** The owner, from a phone shot of the web's board grouped by
check-in with every tracker under that one heading, asked whether it needs
one. On the web `boardGroups.js#checkinGroups` titles the trackers no
check-in asks `Not in a check-in` only under another group: where they are
the one group (there are check-ins and none asks a live tracker) its
`title` is `null`, as it already was with no check-ins at all. Carried the
same day (C-323): `BoardGroups.checkinGroups` gives that group no title in
the same case, and the list and the board already draw an untitled group
with no heading (12 §1.3; accessibility label `Your trackers`). No exporter
reads `checkinGroups`, so none wrote anything; `BoardGroupsTests` has the
case (`theRestAloneIsUntitled`). The Swift was edited on Linux, where the
package's suite ran; no file of the app changed. The same web change made a
screen's file that failed once be asked for again (web spec §10.69,
`utils/chunkFiles.js`): that is the web's build and its loader, and the app
has neither.

**Times of day, 12-hour or 24-hour (2027-01-01; web D-64, plan Phase 38, web
spec §10.74).** Not carried (I-163). The web prints a time as `4:47 PM` until
the account picks 24-hour, in a `Time format` row under `Units`; the specs
quote its times as they were, `16:47`, and the app prints those. On the web
`checkin.js`, `dates.js` and `feedItem.js` no longer have `hhmm`, nor
`format.js` `timeLabel`: one module, `utils/timeOfDay.js` (`clockTime`,
`clockSpan`), words every time, and 04, 05 and 06 describe what the app
keeps. Two times said together name the half of the day once (`5:30 to
6:07 PM`). One optional field is new, `timeFormat` (`12h`, `24h`), on
`app.ethogram.preferences` and `app.ethogram.privateSettings`: the model
reads and keeps it (`TimeFormat`, 01 §2.7) and nothing acts on it. A CSV and
everything stored are as they were. No exporter words a time.

Contents: 0 decisions recap · 1 repository layout · 2 targets, identifiers,
entitlements, Info.plist · 3 canonical core types · 4 module ownership (every
file, plus the backend, SQL and web files outside `ios/`) · 5 rename table ·
6 concurrency and platform rules · 7 cross-spec conflicts resolved · 8 owner
decisions (some decided, the rest still open) · Review notes (critic findings
rejected or applied with a correction).

---

## 0. The architecture decisions this file builds on (A1–A6, restated)

- **A1 Layout.** `ios/project.yml` (XcodeGen 2.46) is the source of truth and
  generates a committed `ios/Tracker.xcodeproj` (objectVersion 77,
  synchronized folders). `ios/Packages/TrackerKit` is ONE SwiftPM package
  (`swift-tools-version: 6.4`, `.iOS(.v27)`, `.macOS(.v27)`) with targets
  `TrackerKit` (Linux-safe core: Foundation, FoundationNetworking, Observation
  only; builds and tests on Linux with Swift 6.4.1. **Amended by C-78:** plus
  Synchronization, for `Mutex`), `TrackerIntents` (App Intents, entities,
  snippets, Live Activity attributes; every file in `#if canImport(AppIntents)`;
  declares an `AppIntentsPackage`), `TrackerIntelligence` (Foundation Models
  `@Generable` types, tools, sessions; every file in
  `#if canImport(FoundationModels)`) and `TrackerKitTests`. Fallback if Xcode
  rejects App Intents metadata from a package: an Xcode framework target with
  the same sources (§7 C-40). App target `ios/Tracker/` (one synchronized
  root folder), widget extension `ios/TrackerWidgets/`. Bundle id
  `app.ethogram`, widgets `app.ethogram.widgets`, App Group
  `group.app.ethogram`, OAuth callback an https address (release, I-61),
  the scheme `app.ethogram://oauth/callback` the fallback (C-135).
- **A2 Records.** One stored envelope (`RepoRecord`: uri, rkey, cid?,
  collection, space?, `value` as raw `JSONObject`) with typed lenient lens
  views (01's `LexiconObject` structs) over the raw JSON; one patch type
  (`RecordPatch` with explicit removals); `JSONValue` numbers are `.int(Int)`
  and `.double(Double)`.
- **A3 Store.** `@MainActor @Observable final class TrackerStore` with the web
  action names; synchronous for local-only optimistic actions, `async` only
  where the network is awaited; outbox ordering on the main actor over an
  append-only JSONL log. TrackerKit is nonisolated by default except the store
  and the other UI-facing observables. App and widget targets use
  `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and
  `SWIFT_APPROACHABLE_CONCURRENCY = YES`; Hashable route enums are declared
  `nonisolated`.
- **A4 Auth** through the existing BFF: `ASWebAuthenticationSession` on the
  https callback, or the custom scheme as the fallback; the backend gains
  `NATIVE_HTTPS_REDIRECTS` and `NATIVE_REDIRECT_URIS` (exact-match
  allowlists, opaque-origin guard; a scheme sign-in forces the consent page;
  built as S0.5, 03 §2.5, C-135, C-137). The session token, one per account
  (P9.1, C-136), lives in the Keychain under the App Group access group so
  intents and widgets can read it.
- **A5 Reminders** are on-device local notifications (`UNUserNotificationCenter`)
  planned from the check-in schedule. No APNs, no schedule upload.
- **A6 JS semantics helpers** (JSCalendar local-time maths, `jsRound`,
  `toFixed`, `Number#toString`, JS text length units, form URL encoding,
  ICU-ish compare, JS coercions) live once, in `TrackerKit/Util/Core/`, and
  every other module uses them. Every function that reads the clock takes
  `now:` and a `JSCalendar`.

---

## 1. Repository layout

### 1.1 The tree (folder level; §4 lists every file)

```
ios/
├── project.yml                         XcodeGen spec (2.48.0 made the project), source of truth (edits: §1.3)
├── Tracker.xcodeproj/                  generated by `xcodegen generate`, committed (objectVersion 77)
│   ├── project.pbxproj
│   ├── project.xcworkspace/contents.xcworkspacedata   generated, committed (23 §3)
│   └── xcshareddata/xcschemes/Tracker.xcscheme
├── Tools/                              committed Node generators; outputs are committed, never hand-edited
│   ├── README.md                       run each tool after changing the JS modules it lists; commit the outputs
│   ├── export-trackerkit-data.mjs      owner 05: Resources/*.json, Tests/TrackerKitTests/Fixtures/*.json,
│   │                                   Tracker/Resources/Preview/fixture-*.json, one a sample account (C-57)
│   ├── models-fixture.mjs              owner 05: verbatim copy of check-tracker-models' module-local fixture (C-57)
│   ├── export-collation.mjs            owner 01: Node's Intl.Collator('en') → the generated block at the end of
│   │                                   Util/Core/JSCollation.swift (01 §4.14, C-19); re-run after a Node or ICU upgrade
│   ├── export-icons.mjs                owner 10: icons.jsx → Assets.xcassets/Icons/Icon-<name>.imageset (10 §7)
│   ├── export-tokens.mjs               owner 10: src/ui/tokens.css, check-tokens.mjs, theme.js → DesignTokens/NeutralTokens.swift,
│   │                                   LabelTokens.swift, Tests/TrackerKitTests/Design/TokenOracle.swift (10 §3.2–3.3, §3.7)
│   ├── routes-fixture.mjs, workout-import-fixture.mjs, route-walks.mjs
│   │                                   owner 05: the routes part's verbatim copies and walks (C-149; S0.8)
│   ├── preview-fixtures.mjs            which sample accounts the exporter writes for the Debug build (§3.15)
│   ├── check-release.mjs               owner 00: opens a Release archive and says what must not be in it (F7.3)
│   └── large-account.mjs               writes an account of thousands of records, for timing (never committed)
├── Config/                             OUTSIDE every synchronized folder (23 §4.10: an Info.plist or
│   │                                   .entitlements inside a synced folder becomes a resource)
│   ├── Base.xcconfig                   every TRACKER_* value with its default (§1.4)
│   ├── Debug.xcconfig                  #include "Base.xcconfig" then #include? "Local.xcconfig"
│   ├── Release.xcconfig                #include "Base.xcconfig" then #include? "Local.xcconfig"
│   ├── Local.xcconfig.example          template; the real Local.xcconfig is gitignored
│   ├── Tracker-Info.plist              keys with no INFOPLIST_KEY_ setting (merged; XcodeGen writes it)
│   ├── Tracker.entitlements
│   ├── Tracker.storekit                StoreKit Testing configuration (24 §9.6; in no target, made in N6.5)
│   ├── TrackerWidgets-Info.plist       NSExtension
│   └── TrackerWidgets.entitlements
├── Packages/TrackerKit/
│   ├── Package.swift                   §1.2
│   ├── Sources/
│   │   ├── TrackerKit/                 Linux-safe core (A1)
│   │   │   ├── Model/                  JSON/ Lens/ Defs/ Records/ + top-level model files (01)
│   │   │   ├── Util/                   pure models; Core/ holds every JS-semantics helper (A6)
│   │   │   │   ├── Core/  Analytics/  Goals/  Leveling/  Time/  Project/  Games/  Checkin/
│   │   │   │   ├── Trackers/  Forms/  Home/  Boards/  Connections/  Export/  Emoji/  FirstRun/
│   │   │   │   ├── Landing/  You/  Agent/  Platform/  Routing/  Shell/  Auth/  Health/
│   │   │   │   ├── Measure/  Privacy/  Workouts/               (Phase 8: 07, 08, 09)
│   │   │   │   └── Social/  Feed/ Friends/ Challenges/ Groups/ AtGroups/ Spaces/ Share/
│   │   │   ├── DesignTokens/           raw token values, contrast, chart geometry, a11y text (10)
│   │   │   ├── Store/                  Core/ Outbox/ Persistence/ Pure/ Social/ + TrackerStore*.swift (02)
│   │   │   ├── Net/                    BFF/ AppView/ Public/ + transport, config, errors (03)
│   │   │   ├── Services/               the JS services, LiveStoreServices (03)
│   │   │   ├── Intents/                Linux-safe intent facade + widget snapshot (21)
│   │   │   ├── Intelligence/           Linux-safe halves of the Foundation Models features (22)
│   │   │   └── Resources/              emojis.json, onboarding-presets.json (05; generated by Tools/, never hand-typed)
│   │   ├── TrackerIntents/             Entities/ Queries/ Intents/ Snippets/ LiveActivity/ Focus/ Spotlight/ Shared/
│   │   └── TrackerIntelligence/        Generable/ Logging/ Reflection/ + gate, service, failures, prompts
│   └── Tests/TrackerKitTests/          Model/ Util/(mirrors Sources/Util) Store/ Net/ Services/ Design/
│                                       Intents/ Intelligence/ Health/ Support/ Fixtures/ (+ WorkoutFiles/, C-149)
├── Tracker/                            app target: ONE synchronized root folder
│   ├── App/                            Effects/ Overlays/ Toasts/ Keyboard/ Intents/ Preview/ + shell files
│   ├── DesignSystem/                   Tokens/ Icons/ Foundations/ Layout/ Actions/ Choosing/ Fields/ Lists/
│   │                                   Overlays/ Charts/ Data/ Social/ Checkin/ Shell/ Gallery/ (10)
│   ├── Screens/                        Home/ Checkin/ Checkins/ Log/ Onboarding/ Landing/ Auth/ Accounts/ Shared/
│   │                                   Trackers/ Area/ Boards/ Tracker/{Time,Journal,Project,Game,Workout,Library}/ TrackerSettings/
│   │                                   Create/ Friends/ Profile/ Groups/ Challenge/ Leaderboard/
│   │                                   Notifications/ Moderation/ Achievements/ You/ Settings/ Health/ (25)
│   ├── Platform/                       Auth/ Health/ Notifications/ Background/ Store/ (24) + Haptics,
│   │                                   ImagePrep, NetworkMonitor, DeviceTraits, WorkoutFileTypes, PickedFiles (23)
│   └── Resources/                      Assets.xcassets/ Fonts/ Licenses/ Preview/ (DEBUG only) Localizable.xcstrings
│                                       PrivacyInfo.xcprivacy (C-80); no AppShortcuts.xcstrings in v1 (C-82)
├── TrackerWidgets/                     widget extension, synchronized: Widgets/ Controls/ LiveActivity/
│                                       + bundle, AppIntentsPackage, Assets.xcassets, PrivacyInfo.xcprivacy
├── TrackerTests/                       app-hosted unit tests (Xcode only): IntentsTests/ IntelligenceEvals/ ViewModels/ Store/
└── TrackerUITests/                     XCUITest: accessibility audits per gallery page and screen (10 §11)
```

Rules that follow from the tree:

- The app folder names above are fixed (A1 asked to fix them once). 23's
  `UI/` is `DesignSystem/` (10, 11, 12 all use it). Nothing under
  `DesignSystem/` imports `TrackerStore`, services, `App/` or `Screens/`
  (10 §1).
- **File names are unique per target** (23 §4.10: two files with one name in
  one synchronized target collide; swiftc refuses it too, "filename used
  twice"). This file's §4 keeps them unique (05's
  `Util/Connections/Connection.swift` is `Connections.swift`, §5); a builder
  adding a file checks. The check is mechanical and part of §1.2's Linux
  check: for each of `Sources/TrackerKit`, `Sources/TrackerIntents`,
  `Sources/TrackerIntelligence`, `Tests/TrackerKitTests`, `ios/Tracker`,
  `ios/TrackerWidgets`, `ios/TrackerTests`, `ios/TrackerUITests`,
  `find <dir> -name '*.swift' -exec basename {} \; | sort | uniq -d` prints
  nothing.
- **`ios/Tools/`** holds the committed generators (05 §4.2 step 0, 01 §4.14,
  10 §7, 10 §3.2–3.3). Their outputs are committed; re-run a tool when a JS module it
  reads changes, and commit the outputs with that change. `scripts/` is not
  changed by the Swift port. The two backend items (S0.5, S0.7; built
  2026-12-16, 262 and 184 checks) are web-side changes and keep the web's own checks current like any web change:
  `backend/scripts/check-native-auth.mjs` and `check-appstore.mjs`, and
  S0.7's `sources` case in the root `scripts/check-referrals.mjs` (24 §5.9;
  §4.7).
- `.gitignore` additions: `ios/**/xcuserdata/`, `ios/**/*.xcuserstate`,
  `ios/Packages/*/.build/`, `ios/Packages/*/.swiftpm/`, `DerivedData/`,
  `ios/Config/Local.xcconfig`.

### 1.2 `ios/Packages/TrackerKit/Package.swift` (canonical; replaces 01 §4.1, 21 §3.1, 22 §10.1, 23 §4.8)

```swift
// swift-tools-version: 6.4
import PackageDescription

// Every target is nonisolated by default (§6.1). No target sets .defaultIsolation(MainActor.self).
let strict: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("ExistentialAny"),
]

let package = Package(
    name: "TrackerKit",
    platforms: [.iOS(.v27), .macOS(.v27)],                 // .v27 needs tools 6.4 (23 §2.1)
    products: [
        .library(name: "TrackerKit", targets: ["TrackerKit"]),
        .library(name: "TrackerIntents", targets: ["TrackerIntents"]),
        .library(name: "TrackerIntelligence", targets: ["TrackerIntelligence"]),
    ],
    targets: [
        .target(name: "TrackerKit", resources: [.process("Resources")], swiftSettings: strict),
        .target(name: "TrackerIntents", dependencies: ["TrackerKit"], swiftSettings: strict),        // files: #if canImport(AppIntents)
        .target(name: "TrackerIntelligence", dependencies: ["TrackerKit"], swiftSettings: strict),   // files: #if canImport(FoundationModels)
        .testTarget(name: "TrackerKitTests", dependencies: ["TrackerKit"],
                    resources: [.copy("Fixtures")], swiftSettings: strict),
    ],
    swiftLanguageModes: [.v6]
)
```

- No manifest-level `#if !os(Linux)` (21 §3.1 used one): the per-file guards
  make the two Apple-only targets compile to empty modules on Linux, which
  23 §4.8 verified under `swift test`.
- No package test target for Foundation Models evals (22 §10.1 proposed
  `TrackerIntelligenceEvals`): evals need a device and live in the Xcode
  target `TrackerTests/IntelligenceEvals/`.
- No `resources:` on `TrackerIntelligence`: prompts are versioned Swift string
  constants in `Prompts.swift` (22 §10.1 proposed a `.xcstrings`; English only
  in v1, I-17, and string-catalog processing on Linux is unverified).
- **The skeleton commits both resource folders before any port work:**
  `Sources/TrackerKit/Resources/` with the generated `emojis.json` and
  `onboarding-presets.json` (run `ios/Tools/export-trackerkit-data.mjs`
  first), and `Tests/TrackerKitTests/Fixtures/` with its generated JSON plus
  a `README.md` naming the generator. A declared `.process`/`.copy` folder
  that does not exist fails the build ("Invalid Resource … File not found"),
  and git keeps no empty folder.
- Linux check: `swift test --package-path ios/Packages/TrackerKit`
  (Swift 6.4.1), plus §1.1's duplicate-basename check over every target.
  Mac check: the same, plus
  `xcodebuild -project ios/Tracker.xcodeproj -scheme Tracker -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build`
  (an empty `DEVELOPMENT_TEAM` with HealthKit and App Group entitlements is
  unverified for Simulator builds; first-Mac-build task: confirm whether the
  flag is needed and keep it in CI either way), plus a name-collision check:
  the public type names TrackerKit exports (from
  `swift package dump-symbol-graph` or a `grep` of `public (struct|enum|class|actor|protocol|typealias)`)
  intersected with the type names declared in `ios/Tracker` and
  `ios/TrackerWidgets` must be empty (C-25).

### 1.3 Edits to the `project.yml` in 23 §4.3 (apply exactly)

1. **Config files.** Add at the top level:
   ```yaml
   configFiles:
     Debug: Config/Debug.xcconfig
     Release: Config/Release.xcconfig
   ```
2. **Team.** Delete `DEVELOPMENT_TEAM: ""` from `settings.base` (a project
   setting overrides the project-level xcconfig, so it would hide
   `Local.xcconfig`'s team). It moves to `Base.xcconfig` (empty) and
   `Local.xcconfig`.
3. **App products.** `targets.Tracker.dependencies[0].products` becomes
   `[TrackerKit, TrackerIntents, TrackerIntelligence]`. The widget keeps
   `[TrackerKit, TrackerIntents]`.
4. **App Info.plist file keys** (`targets.Tracker.info.properties`), add:
   ```yaml
   TrackerBackendURL: $(TRACKER_BACKEND_URL)
   TrackerSupabaseURL: $(TRACKER_SUPABASE_URL)
   TrackerSupabaseAnonKey: $(TRACKER_SUPABASE_ANON_KEY)
   TrackerWebAppURL: $(TRACKER_WEB_APP_URL)
   TrackerTermsURL: $(TRACKER_TERMS_URL)                     # 24 §9.2 (was TrackerPatreonURL)
   TrackerPrivacyPolicyURL: $(TRACKER_PRIVACY_POLICY_URL)    # 24 §9.2, I-48
   TrackerOAuthCallbackURL: $(TRACKER_OAUTH_CALLBACK_URL)
   TrackerBookhiveURL: $(TRACKER_BOOKHIVE_URL)               # 03 §3.2, 14: empty reads as AppConfig.defaultBookhive
   TrackerWikidataSparqlURL: $(TRACKER_WIKIDATA_SPARQL_URL)  # 03 §3.2, 14: empty reads as AppConfig.defaultWikidataSparql
   TrackerCommit: $(TRACKER_COMMIT)
   TrackerBuildTimestamp: $(TRACKER_BUILD_TIMESTAMP)
   ```
   and the launch screen as a file key (the generated one is an empty dict;
   no `INFOPLIST_KEY_` setting writes `UIColorName`):
   ```yaml
   UILaunchScreen:
     UIColorName: LaunchBackground
   ```
   and change two existing keys:
   ```yaml
   NSUserActivityTypes: [app.ethogram.activity.viewTracker, app.ethogram.activity.checkin]   # was …checkIn (C-48)
   BGTaskSchedulerPermittedIdentifiers: [app.ethogram.refresh, app.ethogram.health-refresh]
   ```
5. **App build settings** (`targets.Tracker.settings.base`):
   `INFOPLIST_KEY_CFBundleDisplayName: $(TRACKER_DISPLAY_NAME)` (was the
   literal `Tracker`; I-2), and the widget's `$(TRACKER_DISPLAY_NAME) Widgets`;
   `PRODUCT_NAME: $(TRACKER_DISPLAY_NAME)`, which is what `CFBundleName` says,
   with `PRODUCT_MODULE_NAME` and `EXECUTABLE_NAME` `Tracker` and
   `WRAPPER_NAME` `Tracker.app`, so nothing else is renamed; **delete** `INFOPLIST_KEY_UILaunchScreen_Generation`
   (the file key of edit 4 replaces it, so no generated-vs-file merge of one
   key arises; 23 marks that order [?]); and the Health strings become 25
   §10.6's exact copy (it replaces 20 §2's: the app can copy into the
   person's account, in the UI's word, a route is location data, and mood is
   no longer saved in v1):
   ```yaml
   INFOPLIST_KEY_NSHealthShareUsageDescription: "Reads the Apple Health data you link to a tracker, such as steps, sleep or a run and its route, so that tracker fills in on its own. What it reads stays on this device unless you choose to copy it into your account."
   INFOPLIST_KEY_NSHealthUpdateUsageDescription: "Saves what you log in a linked tracker, such as water or weight, to Apple Health."
   ```
6. **UI test target.** Add:
   ```yaml
   TrackerUITests:
     type: bundle.ui-testing
     platform: iOS
     sources:
       - path: TrackerUITests
         type: syncedFolder
     dependencies:
       - target: Tracker
     settings:
       base:
         PRODUCT_BUNDLE_IDENTIFIER: app.ethogram.uitests
         GENERATE_INFOPLIST_FILE: YES
         TEST_TARGET_NAME: Tracker
   ```
   and `schemes.Tracker.test.targets: [TrackerTests, TrackerUITests]`.
7. **Unchanged and confirmed:** `projectFormat: xcode16_0`, synchronized
   folders, `SWIFT_VERSION: "6.0"`, `SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`,
   `SWIFT_APPROACHABLE_CONCURRENCY: YES`,
   `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY: YES`, the seven
   `UIAppFonts`, `UIBackgroundModes: [fetch]` (no `processing`: no
   `BGProcessingTask` exists), `NSSupportsLiveActivities: YES`, both
   entitlement files' contents, the widget target, `TrackerTests`.
8. **Release checks and DEBUG-only files** (`targets.Tracker`), add:
   ```yaml
   preBuildScripts:
     - name: Check web origin
       basedOnDependencyAnalysis: false
       script: '[ "$CONFIGURATION" != Release ] || [ -n "$TRACKER_WEB_APP_URL" ] || { echo "error: TRACKER_WEB_APP_URL is empty"; exit 1; }'
     - name: Check privacy policy                              # 24 §9.2, I-48
       basedOnDependencyAnalysis: false
       script: '[ "$CONFIGURATION" != Release ] || [ -n "$TRACKER_PRIVACY_POLICY_URL" ] || { echo "error: TRACKER_PRIVACY_POLICY_URL is empty"; exit 1; }'
   settings:
     configs:
       Release:
         EXCLUDED_SOURCE_FILE_NAMES: "fixture-*.json *GlanceView.swift"   # Resources/Preview/ and TrackerGlance/ stay out of Release (§4.3)
   ```
   Both scripts read only build-setting environment variables, so they work
   with `ENABLE_USER_SCRIPT_SANDBOXING: YES` (C-35). Checked 2026-12-25: a
   Release archive holds no `fixture-*.json` and none of the sample account's
   words (`ios/Tools/check-release.mjs`, which reads the archive).
9. **Not added (deliberately):** `CFBundleURLTypes` (C-15),
   `com.apple.developer.associated-domains` (the https OAuth callback needs
   it first: `webcredentials:<host>` in `Tracker.entitlements`, added only
   once S0.6's Mac check confirms that service, which comes from Apple's
   error text, not its docs (backend O4), and I-100 names the host; I-7
   later adds `applinks:$(TRACKER_WEB_HOST)`, whose AASA lists only I-7's
   paths, never the callback's (backend O1); 23 §6.9),
   `keychain-access-groups` (C-17), `aps-environment` (A5),
   `com.apple.developer.siri` (21 §3.2), `UIRequiredDeviceCapabilities:
   healthkit` (20 §2), `NSPhotoLibraryUsageDescription` (PhotosPicker is out
   of process), `UIDesignRequiresCompatibility` (ignored by the 27 SDK), any
   In-App Purchase or `storekit` entitlement key (none exists for IAP on iOS,
   24 §9.4), `NSHealthClinicalHealthRecordsShareUsageDescription` (clinical
   records are out of scope, 25 §1), a FIT type declaration (no published
   identifier; I-97), `CFBundleDocumentTypes` and
   `LSSupportsOpeningDocumentsInPlace` (the app opens no file from Files or
   the share sheet; I-99; 23 §6.18).
10. **StoreKit configuration** (24 §9.3), applied in N6.5 together with the
    file it names (24 §9.6; Xcode makes it): add at the top level
    ```yaml
    fileGroups:
      - Config/Tracker.storekit          # in the navigator, in no target
    ```
    and under the existing `schemes.Tracker.run` (beside `config: Debug`)
    `storeKitConfiguration: Config/Tracker.storekit`. XcodeGen 2.46 writes it
    as the launch action's `StoreKitConfigurationFileReference`. First-Mac-build
    check in N6.5: the Tracker scheme's Run → Options shows `Tracker.storekit`
    **[unverified]**.
11. **The GPX type** (23 §6.18, P8.6's import), a file key in
    `targets.Tracker.info.properties` (no `INFOPLIST_KEY_` setting writes it):
    ```yaml
    UTImportedTypeDeclarations:            # 23 §6.18: GPX as Apple DTS gave it, plus the MIME type
      - UTTypeIdentifier: com.topografix.gpx
        UTTypeReferenceURL: https://www.topografix.com/gpx.asp
        UTTypeConformsTo: [public.data]
        UTTypeTagSpecification:
          public.filename-extension: [gpx]
          public.mime-type: [application/gpx+xml]
    ```
    XcodeGen 2.46.0 writes it into `Config/Tracker-Info.plist` as an array
    holding one dictionary with exactly those keys (23 built it from its
    tag). `WorkoutFileTypes.allowed` (§4.3) reads it.

Regenerate on Linux: `USER=dev xcodegen generate --spec ios/project.yml --project ios`
and commit `ios/Tracker.xcodeproj` with the spec in the same change.

### 1.4 `Config/*.xcconfig`

`Base.xcconfig` declares every value with its default; `Local.xcconfig`
(gitignored, optional through `#include?`) overrides per developer; CI writes
its own `Local.xcconfig`. **`//` starts a comment in an xcconfig**, so URLs
are written with the `$()` break: `https:/$()/backend.example.com`.

```
TRACKER_DISPLAY_NAME = Ethogram
TRACKER_BACKEND_URL =
TRACKER_SUPABASE_URL =
TRACKER_SUPABASE_ANON_KEY =
TRACKER_WEB_APP_URL =
TRACKER_WEB_HOST =
TRACKER_TERMS_URL = https:/$()/www.apple.com/legal/internet-services/itunes/dev/stdeula/
TRACKER_PRIVACY_POLICY_URL =
TRACKER_OAUTH_CALLBACK_URL = app.ethogram:/$()/oauth/callback
TRACKER_BOOKHIVE_URL =
TRACKER_WIKIDATA_SPARQL_URL =
TRACKER_COMMIT = dev
TRACKER_BUILD_TIMESTAMP = 0
DEVELOPMENT_TEAM =
```

`AppConfig` (03 §3.2) reads the Info.plist keys; an empty string reads as
`nil` (backend unset → "not configured" paths; Supabase unset → the dark
AppView). A Release build with an empty `TRACKER_WEB_APP_URL` fails the
"Check web origin" pre-build script (§1.3 edit 8, C-35), and one with an
empty `TRACKER_PRIVACY_POLICY_URL` fails the "Check privacy policy" script
(24 §9.2; the page is I-48's). `TRACKER_TERMS_URL` defaults to Apple's
standard EULA (I-48). There is no `TRACKER_PATREON_URL`: iOS shows no
Patreon or web link (C-91). `TRACKER_BOOKHIVE_URL` and
`TRACKER_WIKIDATA_SPARQL_URL` (14's catalogue searches) read empty as
`AppConfig.defaultBookhive` (`https://bookhive.buzz`, trailing `/`s
stripped) and `AppConfig.defaultWikidataSparql`
(`https://query.wikidata.org/sparql`, as given), never as `nil` (03 §3.2).

`TRACKER_OAUTH_CALLBACK_URL` defaults to the fallback scheme, the Debug
default. A release build sets it to the https address the backend lists in
`NATIVE_HTTPS_REDIRECTS` (I-61; on the web app's own host by I-100's
default, so `TRACKER_WEB_HOST` names the `webcredentials:` domain), character
for character the backend's entry: the backend never normalises it, so a
trailing `/`, a case change or a query makes another address, refused, or on
the web app's own host taken as a web redirect (03 §2.5, §3.2). `AppConfig`
reads the kind from it: `nativeCallback` is `.https(host:path:)` for an
https address, `.customScheme("app.ethogram")` for the scheme (C-135).

---

## 2. Targets, identifiers, entitlements, Info.plist keys, capabilities

One table; "App" is `Tracker`, "Widget" is `TrackerWidgets`.

| Key or identifier | Value | Where | Required by |
|---|---|---|---|
| App product | `type: application`, iOS 27.0, iPhone + iPad (`TARGETED_DEVICE_FAMILY 1,2`) | project.yml | 23 |
| App bundle id | `app.ethogram` | App `PRODUCT_BUNDLE_IDENTIFIER` | A1 |
| Widget product | `type: app-extension`, `NSExtensionPointIdentifier = com.apple.widgetkit-extension`, embedded in PlugIns | project.yml, `TrackerWidgets-Info.plist` | 21, 23 |
| Widget bundle id | `app.ethogram.widgets` | Widget | A1 |
| Unit tests | `TrackerTests`, `app.ethogram.tests`, hosted by the app | project.yml | 21, 22, 23 |
| UI tests | `TrackerUITests`, `app.ethogram.uitests` | project.yml (§1.3 edit 6) | 10 §11 |
| Package products | App: `TrackerKit`, `TrackerIntents`, `TrackerIntelligence`; Widget: `TrackerKit`, `TrackerIntents` | project.yml | A1, 21, 22 |
| Swift settings | `SWIFT_VERSION 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY YES`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY YES` | project base (all Xcode targets) | A3, 23 §5.1 |
| `com.apple.developer.healthkit` | `true` | App entitlements | 20 §2 |
| `com.apple.developer.healthkit.access` | `[]` (no clinical records; out of scope, 25 §1) | App entitlements | 20 §2 |
| `com.apple.developer.healthkit.background-delivery` | `true` | App entitlements | 20 §2 |
| `com.apple.security.application-groups` | `[group.app.ethogram]` | App and Widget entitlements | A1, 21 §3.2 |
| Keychain access group | `group.app.ethogram` (an App Group is a keychain access group; no `keychain-access-groups` entitlement) | `KeychainTokenStore` `kSecAttrAccessGroup` | A4, C-17 |
| Keychain item | `kSecClassGenericPassword`, service `app.ethogram.bff-session`, account = DID (one item per account signed in here, P9.1), active DID under account `active`, `kSecAttrAccessibleAfterFirstUnlock` | `Platform/Auth/KeychainTokenStore.swift` | 03 §3.4, C-136 |
| OAuth callback | release: an https address in `TrackerOAuthCallbackURL` (`AppConfig.nativeCallback` `.https(host:path:)`), backend `NATIVE_HTTPS_REDIRECTS`; fallback and Debug default: `app.ethogram://oauth/callback` (`.customScheme("app.ethogram")`), backend `NATIVE_REDIRECT_URIS`, with the account's consent page forced (§1.4) | `TrackerOAuthCallbackURL`, backend | A1, A4, 03 §2.5, §3.2, C-135, I-61 |
| `CFBundleDisplayName` | `$(TRACKER_DISPLAY_NAME)` = `Ethogram` (I-2, D-14) | `INFOPLIST_KEY_CFBundleDisplayName` | 21 §3.2, 23 |
| `UILaunchScreen` | `{ UIColorName: LaunchBackground }` (the `LaunchBackground` color set); no `INFOPLIST_KEY_UILaunchScreen_Generation` | Info.plist file (§1.3 edits 4–5) | 23 §2.3 (27 SDK rejects apps without) |
| `UIApplicationSceneManifest` | `{ UIApplicationSupportsMultipleScenes: false }`, written out: the generated one says true, and this app keeps one window (the store, the outbox and the router are one each) | Info.plist file | 23 §2.3, §4.3 |
| Orientations | iPhone portrait + landscape L/R; iPad all four | App settings | 23 §4.3 |
| `NSHealthShareUsageDescription` | "Reads the Apple Health data you link to a tracker, such as steps, sleep or a run and its route, so that tracker fills in on its own. What it reads stays on this device unless you choose to copy it into your account." | `INFOPLIST_KEY_*` | 25 §10.6 (replaces 20 §2) |
| `NSHealthUpdateUsageDescription` | "Saves what you log in a linked tracker, such as water or weight, to Apple Health." | `INFOPLIST_KEY_*` | 25 §10.6 (replaces 20 §2) |
| `NSCameraUsageDescription` | "Takes the photos you add to an entry." The third purpose string: a journal entry's and a form row's photos can be taken as well as picked | `INFOPLIST_KEY_*` | 11 §8.3 |
| `NSSupportsLiveActivities` | `YES` (the running-timer Live Activity) | `INFOPLIST_KEY_*` | 21 §3.2 |
| `NSUserActivityTypes` | `app.ethogram.activity.viewTracker`, `app.ethogram.activity.checkin` | Info.plist file | 21 §3.2 |
| `UIAppFonts` | `Gabarito-Bold.ttf`, `Gabarito-ExtraBold.ttf`, `RethinkSans-Regular.ttf`, `RethinkSans-Medium.ttf`, `RethinkSans-SemiBold.ttf`, `RethinkSans-Bold.ttf`, `RethinkSans-ExtraBold.ttf` | Info.plist file | 10 §4.1 |
| `UIBackgroundModes` | `[fetch]` | Info.plist file | 20 §5.5, 02, 13 |
| `BGTaskSchedulerPermittedIdentifiers` | `app.ethogram.refresh` (outbox flush, reminder re-plan, notifications + badge, widget snapshot), `app.ethogram.health-refresh` (7-day Health reconcile) | Info.plist file; registered only by `.backgroundTask(.appRefresh(id))` in `App/TrackerApp.swift`, scheduled (requests submitted) by `Platform/Background/BackgroundTasks.swift` (C-41) | 02 §3.9, 11 §7.4, 13 §18, 20 §5.5 |
| `ITSAppUsesNonExemptEncryption` | `NO` | Info.plist file | 23 |
| `Tracker*` config keys | `TrackerBackendURL`, `TrackerSupabaseURL`, `TrackerSupabaseAnonKey`, `TrackerWebAppURL`, `TrackerTermsURL`, `TrackerPrivacyPolicyURL`, `TrackerOAuthCallbackURL`, `TrackerBookhiveURL`, `TrackerWikidataSparqlURL` (unset reads as the default), `TrackerCommit`, `TrackerBuildTimestamp` (from §1.4; no `TrackerPatreonURL`) | Info.plist file | 03 §3.2, §3.10, 14, 24 §9.2 |
| In-App Purchase | on by default for the explicit App ID; no entitlement key; nothing added to `Tracker.entitlements` | App ID / App Store Connect | 24 §9.4 |
| App Store products | group `Supporter`; auto-renewable `app.ethogram.supporter.monthly` and `app.ethogram.supporter.yearly`, both level 1, Family Sharing off, Billing Grace Period 16 days; plan B non-renewing `app.ethogram.supporter.oneyear` configured, not submitted (I-47) | App Store Connect (F7.4); ids are constants in `Util/Social/SupportPlans.swift` and the backend's `PRODUCT_TIERS`, never xcconfig keys | 24 §3.1, §3.4, §9.1 |
| App Store Server Notifications | Version 2; Production and Sandbox URLs both `https://<backend-domain>/api/appstore/notifications` | App Store Connect (F7.4) | 24 §5.7, §9.1 |
| StoreKit configuration | `Config/Tracker.storekit`, the Tracker scheme's Run option | project.yml (§1.3 edit 10) | 24 §9.3, §9.6 |
| `UTImportedTypeDeclarations` | `com.topografix.gpx` (conforms to `public.data`; `gpx`, `application/gpx+xml`); no FIT declaration (I-97); no `CFBundleDocumentTypes` or `LSSupportsOpeningDocumentsInPlace` (I-99) | Info.plist file (§1.3 edit 11) | 23 §6.18 |
| `CFBundleURLTypes` | none (the fallback scheme is intercepted by the auth session, never registered) | — | C-15 |
| Associated domains | none until S0.6 confirms the `webcredentials:` service (backend O4) and I-100 names the host; then `webcredentials:<host>` for the https OAuth callback. I-7 later adds `applinks:$(TRACKER_WEB_HOST)`, never for the callback's path (backend O1) | App entitlements | 23 §6.9, I-61, I-100; I-7 (06 Q5, 03 Q6) |
| Siri entitlement | none (App Intents only) | — | 21 §3.2 |
| Push / APNs | none | — | A5 |
| Notification category | `CHECKIN`, actions `Start` (foreground, opens `/check-in/{id}`) and `Later` (dismiss) | `ReminderCenter.registerCategories()` | 11 §7.4 |
| Notification request id / thread | `checkin.{id}.{date}.{n}` / `checkin-{id}`; `userInfo["url"] = "/check-in/{id}"` | `ReminderCenter` | 03 §2.9, C-12 |
| Widget kinds | `app.ethogram.widget.today`, `app.ethogram.widget.nextCheckin`, `app.ethogram.widget.challenge`, `app.ethogram.widget.tracker`, `app.ethogram.widget.log` | Widget | 21 §10, 11 §3.9, 13 §18 |
| Control kinds | `app.ethogram.control.timer`, `app.ethogram.control.markDone`, `app.ethogram.control.startCheckin` | Widget; constants in `TrackerIntents/Shared/WidgetKinds.swift` | 21 §10.2, 11 §14 |
| Spotlight index | `app.ethogram.trackers` | `TrackerIntents/Spotlight/TrackerSpotlight.swift` | 21 §6 |
| Darwin notification | `app.ethogram.intent-inbox` (a non-app process appended to the intent inbox) | posted and observed by `TrackerIntents/Shared/InboxSignal.swift`; the app's observer drains `IntentInbox` | C-16 |
| App Group files | `<group>/Library/Application Support/TrackerStore/` holds `snapshots/<did>.json`, `outbox/outbox.jsonl`, `inbox/intents.jsonl`, `widgets/widget-snapshot.json`; excluded from backup | `SharedContainer`, `SnapshotCache`, `OutboxLog`, `CoordinatedInboxFile`, `WidgetSnapshotWriter`/`WidgetSnapshotReader` | 02 §3.6, 21 §3.3, §3.17 |
| App Group defaults | `UserDefaults(suiteName: "group.app.ethogram")`: every JS localStorage key (02 §3.6), `runningClock` mirror, `focus-filter` (`FocusMirror`: `{ folderURI, quietSocial }`), theme cache `ui-theme` | `UserDefaultsKeyValueStore`; `SharedClockMirror`, `FocusMirror` (TrackerIntents) | 02, 21 |
| App sandbox defaults (Health only) | none: the Health device state is `Application Support/health-device.json` (C-88); no Health key in any `UserDefaults` (they are backed up) | — | 25 §9.1 |
| Health metadata | sync id prefix `app.ethogram:`; custom keys `app.ethogram.health.tracker`, `app.ethogram.health.entry` | `Platform/Health/HealthMetadata.swift` | 20 §6.1 |
| Health files | app sandbox `Application Support/`: `health-anchors.plist`, `health-hashes.plist` (sync id → content hash + last version, I-14 default, 20 §6.1), `health-overlay.json` (the overlay cache, C-81), `health-device.json` (per tracker URI: `syncHere`, the link's mirrored `metric`, consent receipts, `limitedFrom`, sensitive links; moved aside to `health-device.unreadable.json` when it can't be decoded, C-88), `health-workouts.json` (the workout ledger: which workouts this device copied or paired, rkeys only; moved aside to `health-workouts.unreadable.json`, 20 §7.6); all excluded from backup, `.completeFileProtectionUntilFirstUserAuthentication` | `Platform/Health/AnchorStore.swift`; `Store/HealthOverlay.swift` (URL injected by the app); `Platform/Health/HealthDeviceFileStore.swift` behind `Store/HealthDeviceStore.swift`; `Platform/Health/HealthWorkoutLedgerFileStore.swift` behind `Store/HealthWorkoutLedgerStore.swift` | 20 §5.4, §6.1, §7.6, §8, 25 §9.1–§9.2, C-18 |
| Privacy manifests | `Tracker/Resources/PrivacyInfo.xcprivacy`, `TrackerWidgets/PrivacyInfo.xcprivacy`: `NSPrivacyTracking` false; `NSPrivacyAccessedAPITypes` = `NSPrivacyAccessedAPICategoryUserDefaults` (`CA92.1`, `1C8F.1`) and nothing else: no file's modification date or attributes are read, so `NSPrivacyAccessedAPICategoryFileTimestamp` is in neither (`PrivacyManifestTests` reads the sources for the calls each category covers). `NSPrivacyCollectedDataTypes`: the widget's stays empty; the app's lists `NSPrivacyCollectedDataTypeHealth` and `NSPrivacyCollectedDataTypeFitness` from the first release (25 §10.4), `NSPrivacyCollectedDataTypePurchaseHistory` from N6.5 (24 §9.5), `NSPrivacyCollectedDataTypePreciseLocation` once a build can write a workout's route (Import from a file, 12 §7.13 and README A5.8, which ships first; or copying from Apple Health, 25 §2.2; 25 §10.4, I-106), `NSPrivacyCollectedDataTypeUserID`, `…Name`, `…PhotosorVideos`, `…OtherUserContent` once the owner confirms (I-12), `NSPrivacyCollectedDataTypeContacts` (who an account follows, I-112) and `NSPrivacyCollectedDataTypeSearchHistory` once the owner confirms I-12's third item, that 14's catalogue searches count as Search History (default: declare it, not linked). **As built (F7.3, 2026-12-25):** every one of these ten is declared, I-12's and I-106's on their defaults, and none waits in a comment; each Linked true (Search History false: the app sends the words with no account), Tracking false, purpose `NSPrivacyCollectedDataTypePurposeAppFunctionality`, matching the App Store Connect answers. **Since 2027-01-01** (C-311) an eleventh, `NSPrivacyCollectedDataTypeEmailAddress`, linked, whose purposes are that one and `NSPrivacyCollectedDataTypePurposeDeveloperAdvertising` (the newsletter) | both bundles (synchronized folders bundle them) | C-80, App Store (ITMS-91053) |
| Logging subsystem | `app.ethogram` (app `os.Logger`; TrackerKit logs through `LogSink`) | `App/AppContainer.swift` | §3.11 |
| Foundation Models | no entitlement, capability or key; no PCC entitlement in v1 (I-19) | — | 22 §10.3 |
| Capabilities | HealthKit (+ Background Delivery), App Groups, Background Modes (Background fetch), In-App Purchase (the App ID default, no key), from the `entitlements.properties` and Info.plist keys in project.yml only; automatic signing registers them on the App ID. Never use Xcode's Signing & Capabilities editor (it rewrites the generated `project.pbxproj`, lost on the next `xcodegen generate`, and enabling HealthKit adds `UIRequiredDeviceCapabilities: healthkit`, which 20 §2 and §1.3 edit 9 forbid); if someone does, remove that key and regenerate | App; App Groups on Widget | 20, 21, 23 |

---

## 3. Canonical core types (one owner each)

Declarations are binding for names, shapes and labels; bodies follow the
owning spec. Every public type declares `Sendable` explicitly (public types
get no implicit `Sendable` across the module boundary, 10 §3.1) and **every
public struct, class and actor that another module constructs has an explicit
`public init`** (memberwise inits and a class's implicit `init()` are
internal, 01 correction 15, 21 §3.5; reproduced: `ToastCenter()` from the app
fails with "initializer is inaccessible due to 'internal' protection level").
The classes this covers include `ToastCenter`, `SyncStatus`, `SpaceStore`,
`AtGroupStore`,
`CheckinDeviceStore`, `ShareLedger`, `CelebrationCenter`, `NotificationStore`,
`OnboardingState`, `ComposeRequests`, `AppViewTrust`, `SocialCaches`,
`StoreSignOut`, `HealthOverlay`, `HealthDeviceStore`,
`HealthWorkoutLedgerStore`, `LevelingModel`, `ChallengeListModel`,
`ChallengeBoardModel`, `GroupRowsModel`, `GroupBoardModel`, `SupportModel`,
`LibraryStore` (14 §3.9).

### 3.1 JSON (owner 01)

```swift
// Model/JSON/JSONValue.swift
public typealias JSONObject = [String: JSONValue]        // unordered; order-sensitive paths use OrderedJSON (§3.1b)
public enum JSONValue: Sendable, Hashable, Codable {
    case null, bool(Bool), int(Int), double(Double), string(String), array([JSONValue]), object(JSONObject)
}
// Decode order: nil, Bool, Int, Double, String, array, object (01 §4.2). A foreign 1.0 reads as .int(1).
// An Int is kept only when the literal's Decimal equals it (pitfall 27), and an integral value past 2^53
// that was not an integer literal stays .double (JS prints its shortest digits), as does any fraction.
extension JSONValue: ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral,
                     ExpressibleByStringLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {}
// NOT ExpressibleByNilLiteral: in a patch or JSONObject literal `nil` would silently become .null. Write `.null`.
public extension JSONValue {
    var stringValue: String? { get }; var boolValue: Bool? { get }; var intValue: Int? { get }
    var doubleValue: Double? { get }; var arrayValue: [JSONValue]? { get }; var objectValue: JSONObject? { get }
    var isNull: Bool { get }
}
// Model/JSON/JSONCoding.swift
public enum TrackerJSON {                                 // absorbs 03's Net/JSONBody.swift
    public static var encoder: JSONEncoder { get }        // [.withoutEscapingSlashes]; tests add .sortedKeys
    public static var decoder: JSONDecoder { get }
    public static func encode(_ value: JSONValue) throws -> Data
    public static func decode(_ data: Data) throws -> JSONValue
}
```

**3.1b `OrderedJSON`** (owner 01, added by this file): the three places where
the JS depends on object key order (05 OQ8 `flattenPaths` over a sample
record; 05 §2.23 `exportDocument` and 12 §13 the tracker JSON export, written
with `JSON.stringify(v, null, 2)`).

```swift
// Model/JSON/OrderedJSON.swift
public enum OrderedJSON: Sendable, Hashable {
    case null, bool(Bool), int(Int), double(Double), string(String), array([OrderedJSON]), object([Member])
    public struct Member: Sendable, Hashable { public var key: String; public var value: OrderedJSON
        public init(_ key: String, _ value: OrderedJSON) }
    public static func parse(_ data: Data) throws -> OrderedJSON   // RFC 8259, members in JS order (below)
    public init(_ value: JSONValue)                                 // array-index keys ascending, then code-unit order
    public var json: JSONValue { get }                              // drops order
    public func stringify(indent: Int = 0) -> String                // JSON.stringify(v, null, indent): numbers via
                                                                    // jsNumberString, "/" unescaped, non-ASCII raw
}
```

Member order is the JS `OrdinaryOwnPropertyKeys` order that `JSON.parse`,
`Object.entries` and `JSON.stringify` produce, not source order: **array-index
keys** (canonical non-negative integers `"0"`…`"4294967294"`, no leading zero,
so `"01"` is not one) come first in ascending numeric order, then every other
key in first-occurrence order; a duplicate key keeps its first position and
takes the last value. `parse` stores members already in that order with no
duplicates. Vector (`OrderedJSONTests`, from node):
`{"b":1,"2":2,"a":3,"1":4,"01":5,"b":6}` → `1, 2, b, a, 01` with `b` = 6.

### 3.2 Lenses (owner 01)

01 §4.3 verbatim, with two changes: **`LexEnum` refines `Codable`** (a
`String` raw enum declared `Codable` gets the conformance synthesized), so a
`Codable` struct can store a lexicon enum (04 correction 13 had to fall back
to a raw `String` only because `LexEnum` was not `Codable`); and **the
`Codable` pass-through lives in the `LexiconObject` protocol extension**, not
in each of the ~40 lens structs. A lens that forgot its hand-written pair
would silently get `Codable` synthesized over `raw` (encoding
`{"raw":{…}}`, decoding real JSON as `keyNotFound "raw"`); the extension's
implementations take precedence over synthesis (reproduced with Swift 6.4.1),
so no lens writes them.

```swift
// Model/Lens/JSONConvertible.swift
public protocol JSONConvertible: Sendable { init?(json: JSONValue); var json: JSONValue { get } }
public protocol LexEnum: RawRepresentable, CaseIterable, Hashable, Sendable, Codable, JSONConvertible
    where RawValue == String {}
// Model/Lens/LexiconObject.swift
public protocol LexiconObject: JSONConvertible, Codable, Hashable, Sendable {
    var raw: JSONObject { get set }
    init(raw: JSONObject)
}
public extension LexiconObject {
    init(from decoder: any Decoder) throws { self.init(raw: try JSONObject(from: decoder)) }   // the one pass-through
    func encode(to encoder: any Encoder) throws { try raw.encode(to: encoder) }
    func read<T: JSONConvertible>(_ key: String, as: T.Type = T.self) -> T?
    mutating func write<T: JSONConvertible>(_ key: String, _ value: T?)   // nil removes; never writes .null
    func has(_ key: String) -> Bool
    mutating func remove(_ key: String)
    func merged(with patch: RecordPatch) -> Self                          // JS { ...raw, ...patch }
}
public protocol LexiconRecord: LexiconObject { static var collection: TrackerCollection { get } }
```

Rules: lens property names equal JSON keys except `description →
descriptionText`, `entry → entryConfig`, `$type → lexType`, `presetId →
legacyPresetId` (01 §4.3). Datetimes are `String?`, parsed on demand with
`JSDate.parse`. Code that needs JS presence semantics or an unknown enum value
reads `raw` (01 §4.3 list; 04 verification: goal `type`, `direction`, milestone
`order`).

### 3.3 The record envelope `RepoRecord` (owner 01; replaces 01's `RecordRef<V>`/`TrackerRef` and 02's `RepoRecord`)

```swift
// Model/RepoRecord.swift
public struct RepoRecord: Sendable, Hashable, Identifiable, Codable {
    public var uri: String            // ALWAYS set, optimistic records included: buildAtUri or SpaceURI.buildRecord
    public var rkey: String
    public var cid: String?           // nil until a load replaces the optimistic copy
    public var collection: String     // NSID; a tracker's is its substrate collection
    public var space: String?         // bare space URI for a record in a permissioned repo
    public var value: JSONObject      // the raw record: the ONLY storage
    public var part: JoinedPart?      // only on a joined dataset row: 08's join sets it, its unjoin clears it (C-111)
    public var id: String { uri }
    public init(uri: String, rkey: String, cid: String? = nil, collection: String, space: String? = nil,
                value: JSONObject, part: JoinedPart? = nil)
}

public extension RepoRecord {
    var substrate: Substrate? { get }                 // Substrate(collection:); nil for non-tracker records
    var trackerCollection: TrackerCollection? { get }
    var spaceURI: String? { get }                     // JS spaceOf(record): space || SpaceURI.spaceOf(uri) ("" = nil)
    func lens<V: LexiconObject>(_ type: V.Type = V.self) -> V                     // V(raw: value)
    mutating func modify<V: LexiconObject, R>(_ type: V.Type, _ body: (inout V) throws -> R) rethrows -> R
    // Named lenses (get/set over `value`); use the one matching `collection`:
    var tracker: TrackerValue { get set };            var entry: EntryValue { get set }
    var folder: FolderValue { get set };              var challenge: ChallengeValue { get set }
    var participant: ChallengeParticipantValue { get set }
    var comment: CommentValue { get set };            var follow: FollowValue { get set }
    var like: LikeValue { get set };                  var block: BlockValue { get set }
    var dashboard: DashboardValue { get set };        var widget: DashboardWidgetValue { get set }
    var occurrence: CheckinOccurrenceValue { get set }
    var checkins: CheckinsValue { get set };          var preferences: PreferencesValue { get set }
    var progress: ProgressValue { get set };          var referral: ReferralValue { get set }
    var profile: ProfileValue { get set };            var timer: TimerValue { get set }
    var entryPart: EntryPartValue { get set };        var folderPart: FolderPartValue { get set }   // P8.3, P8.4
}

// Documentation aliases: the kind of record a parameter expects. They are the SAME type.
public typealias TrackerRef = RepoRecord;   public typealias EntryRef = RepoRecord
public typealias FolderRef = RepoRecord;    public typealias ChallengeRef = RepoRecord
public typealias ParticipantRef = RepoRecord; public typealias FollowRef = RepoRecord
public typealias LikeRef = RepoRecord;      public typealias BlockRef = RepoRecord
public typealias DashboardRef = RepoRecord; public typealias WidgetRef = RepoRecord
public typealias OccurrenceRef = RepoRecord; public typealias CheckinsRef = RepoRecord
public typealias PreferencesRef = RepoRecord; public typealias ProgressRef = RepoRecord
public typealias ReferralRef = RepoRecord;  public typealias ProfileRef = RepoRecord
public typealias TimerRef = RepoRecord;     public typealias EntryPartRef = RepoRecord
public typealias FolderPartRef = RepoRecord

// The private part joined into one of the owner's dataset rows: the JS `row.part` (01 §4.4). Flat, not a
// nested RepoRecord: a struct cannot store an optional of itself.
public struct JoinedPart: Sendable, Hashable, Codable {
    public var uri: String; public var cid: String?; public var rkey: String   // rkey = the entry's
    public var space: String?                  // the personal space URI (always set by the store)
    public var value: JSONObject               // the app.ethogram.entryPart record
    public var entryFields: [JSONValue]?       // the public entry's own `fields` as stored; nil = it had none
    public var lens: EntryPartValue { get }; public var record: RepoRecord { get }
    public init(uri: String, rkey: String, cid: String? = nil, space: String?, value: JSONObject, entryFields: [JSONValue]?)
}
```

- **Porting rule:** where 01/04/05/06 write `ref.value.<prop>` on a typed ref,
  write `ref.tracker.<prop>`, `ref.entry.<prop>` (or `ref.lens(X.self)`).
  `ref.value` is now the raw object, so every unported site fails to compile:
  that is intended.
- **Codable** (the snapshot, 02 §3.6): keys `uri`, `cid` (omitted when nil),
  `rkey`, `collection`, `space`, `value`, `part` (omitted when nil; a
  `JoinedPart` writes a nil `entryFields` as `null`, which 08's
  `publicValueOf` reads); a tracker also encodes `substrate` (the JS shape).
  Two rows are equal only when their parts are (C-168). A joined row's
  `value` holds the public and private fields together: never send it to
  the PDS; every writer starts from 08's `publicValueOf` (C-111). Plain `init(from:)` requires `collection` (or
  `substrate`/legacy `kind`, `value["$type"]`, the URI's collection).
  **The JS `persist()` shape** (entries and folders with no `collection` and
  possibly no `$type` or `uri`) is decoded per slice, because
  `Decoder.userInfo` is get-only and one `JSONDecoder` gives the whole tree
  one `userInfo`, so no per-slice default can ride it:
  ```swift
  public init(persisted: JSONObject, defaultCollection: String, did: String?) throws
  // collection: persisted["collection"], else substrate/kind, else value["$type"], else the URI's
  // collection, else defaultCollection; a missing uri (a JS optimistic entry) is rebuilt with
  // buildAtUri(did, collection, rkey) and throws when did is nil.
  ```
  `StoreSnapshot.init(from:)` decodes each slice as `[JSONObject]`
  (`[String: [JSONObject]]` for `entriesByTracker`) and maps it through that
  init with the slice's collection; only `decoder.userInfo[.trackerDid]`
  (uniform for the file) remains. There is no `.trackerDefaultCollection` key.

### 3.4 `RecordPatch` (owner 01; replaces 02's `typealias RecordPatch = [String: PatchValue]`)

```swift
// Model/Lens/RecordPatch.swift
public enum PatchValue: Sendable, Hashable { case set(JSONValue), remove }     // .remove == JS `undefined`/`delete`
public struct RecordPatch: Sendable, Hashable, ExpressibleByDictionaryLiteral {
    public private(set) var changes: [String: PatchValue]
    public init()
    public init(_ values: JSONObject = [:], removing: Set<String> = [])  // RecordPatch() still resolves to init()
    public init(dictionaryLiteral elements: (String, PatchValue)...)          // 02's ["goal": .remove] still compiles
    public var values: JSONObject { get }                                     // the .set entries
    public var removed: Set<String> { get }
    public subscript(key: String) -> PatchValue? { get set }
    public mutating func set<T: JSONConvertible>(_ key: String, _ value: T?)  // nil → .remove
    public mutating func setJSON(_ key: String, _ value: JSONValue?)          // nil → .remove; .null is kept as null
    public mutating func remove(_ key: String)
    public func touches(_ key: String) -> Bool                                // JS `key in fields`
    public var isEmpty: Bool { get }
    public func applied(to raw: JSONObject) -> JSONObject                     // JS { ...raw, ...fields }, shallow
}
```

### 3.5 Errors (owner 03)

```swift
// Net/XRPCError.swift
public struct XRPCError: Error, Sendable, Hashable, CustomStringConvertible {
    public var status: Int?          // nil = no HTTP response, or "Not authenticated"
    public var code: String?         // the backend's / XRPC error name verbatim (01's `errorName`)
    public var message: String
    // #166 (03 §2.3, C-130): a 403 SCOPE_MISSING's tags, and step-up's; defaulted on every other error
    public var collection: String? = nil   // SCOPE_MISSING: data.collection; a step-up failure's when set
    public var actions: [String] = []      // SCOPE_MISSING: "create" | "update" | "delete"
    public var base: Bool = false          // SCOPE_MISSING: one of the app's own collections
    public var retryAfter: Int? = nil      // step-up only: SCOPE_PENDING's seconds
    public init(status: Int?, code: String?, message: String,
                collection: String? = nil, actions: [String] = [], base: Bool = false, retryAfter: Int? = nil)
    public static let notAuthenticated: XRPCError
    public var isRecordNotFound: Bool        // code == "RecordNotFound" || message ~ /could not locate record|record not found/i; never the status alone (C-250)
    public var isSwapRefused: Bool           // code == "InvalidSwap" || a 400 "Record was at …" (I-122)
    public var description: String { message }
}
public func isRecordNotFound(_ error: any Error) -> Bool   // XRPCError.isRecordNotFound, else false (C-250)
func isRecordMissing(_ error: any Error, rkey: String, _ list: () async throws -> ListRecordsOutput) async -> Bool
    // the same, or a 404 that doesn't say and a whole list without it (C-263)
public func isTransientStatus(_ status: Int) -> Bool       // >= 500 || 408 || 429
public struct HTTPStatusError: Error, Sendable, Hashable { public var status: Int?; public var message: String }   // Public/ hosts
public struct PostgRESTError: Error, Sendable, Hashable { public var code: String; public var message: String; public var details: String?; public var hint: String? }
public enum WebAuthError: Error, Sendable, Hashable { case cancelled, failed(String) }
```

Domain errors stay with their owners (`RollupParseError` 04,
`ReminderInputError` is dropped with `ReminderMath`, C-11). The store's
`retryable(_:online:)` (02) reads `XRPCError.status`, `code` and `base`: it
keeps an op on `code == "SCOPE_MISSING" && base` (sign in again; the web's
`trackerStore.js#retryable`, C-130). A store write sent for a DID with no
token left throws `XRPCError(status: nil, code: "ACCOUNT_CHANGED")` without
a request, so the op stays queued (C-128).

### 3.6 Network client protocols (owner 03)

```swift
// Net/HTTPTransport.swift  (absorbs QueryValue/QueryItems from 03's Net/JSEncoding.swift)
public enum HTTPMethod: String, Sendable { case GET, POST, HEAD }
public struct HTTPRequest: Sendable { /* method, url, headers, body, timeout, idle, followRedirects (03 §3.3) */ }
public struct HTTPResponse: Sendable { /* status, lowercased headers, body; header(_:) */ }
public protocol HTTPTransport: Sendable { func send(_ request: HTTPRequest) async throws -> HTTPResponse }  // throws only without a response
public final class URLSessionTransport: HTTPTransport, @unchecked Sendable
public enum QueryValue: Sendable, Hashable { case string(String), int(Int), bool(Bool), list([String]) }
public typealias QueryItems = [(String, QueryValue?)]                     // ordered; nil value = pair dropped (JS v != null)

// Net/BFF/RepoAgent.swift — the ONE repo protocol (01's RepoClient is removed)
public protocol RepoAgent: Sendable {
    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue
    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON   // added: sample records (C-33)
    func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue
    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue
    func listInRanges(repo: String, collection: String, cuts: @escaping @Sendable () async -> [String]) async throws -> ListRecordsOutput?
        // nil (the default): read it a page at a time (03 §3.5a, C-330)
}
// + 03 §3.5's typed extensions (repo / space / memberspace) returning
//   GetRecordOutput, WriteOutput, ListRecordsOutput(ListedRecord), SpaceListRecordsOutput, SpaceMember.
public struct XRPCAgent: RepoAgent { /* over BFFClient */ }
final class OwnRepoReader: RepoAgent { /* an account's own public records from its host itself; BFFClient.ownReads(of:) (03 §3.5a) */ }

public actor BFFClient { /* 03 §3.4 verbatim: initialize, completeSignIn(callbackURL:), revalidate, loginURL,
                            resolveAuthURL, signOut (-> the DID carried on as), proxyCall(…, as:), readSpace,
                            uploadBlob(…, as:), statusUpdates, agent, agent(as:) (C-128);
                            #166: grants, hasWriteAccess(_:), requestAccess(collections:) (C-130);
                            P9.1: accounts(), accountUpdates, switchTo(_:), checkAccounts(), signOutAccount(_:),
                            forgetAccount(_:), nextAccount(), updateProfiles(_:) (C-136) */
    // ADDED (C-33): the raw /oauth/proxy body, so key order survives for OrderedJSON. proxyCall
    // decodes the same bytes; status and error handling are shared, not duplicated.
    public func proxyCallData(_ method: HTTPMethod, _ nsid: String, params: QueryItems = [],
                              atprotoProxy: String? = nil) async throws -> Data
}
// XRPCAgent.queryOrdered = OrderedJSON.parse(proxyCallData(.GET, nsid, …)), then its `data` member
// exactly where proxyCall unwraps it.
public struct AppViewClient: Sendable { public init?(config: AppConfig, transport: any HTTPTransport)
    public func execute(_ q: PostgRESTQuery) async -> PostgRESTResponse }        // nil client = dark AppView
public struct PublicAppView: Sendable { /* 03 §3.7 */ }
public actor IdentityResolver { /* 03 §3.7; also replaces 05's DidResolver */ }
```

### 3.7 `StoreServices` (owner 02 for the shape, 03 implements `LiveStoreServices`)

Reconciled signature (C-6). Lens in, lens out where a 01 lens exists (C-7).

```swift
// Store/Core/StoreEnvironment.swift
public protocol StoreServices: Sendable {
    func forOneLoad(of did: String) async -> OneLoad                                            // what one load reads through (C-330)
    // trackerService.js
    func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord]            // paged; byNewest
    func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]]               // byEntryTime per tracker
    func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord]
        // sorted exactly as the JS loader of THAT collection sorts (byNewest; `checkin` byOccurrence)
    func loadCheckinRecords(did: String, setup: @escaping @Sendable () async -> JSONObject?) async throws -> [RepoRecord]
        // the occurrences; the same load's read of the setup says how the list may be cut (03 §3.5a)
    func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord?   // nil = absent (isRecordMissing, C-263)
    func loadBskyProfileRecord(did: String) async throws -> JSONObject?                          // nil = there is none; a read that failed throws
    // raw repo I/O for the drain and confirmSingleton
    func getRecord(did: String, collection: String, rkey: String) async throws -> RepoRecord?    // nil = not found; its cid is the version a put names
    // both puts give back where the account's limit at its host stands after them (`docs/design/account-deletion.md` §9.2), nil when nobody says (C-278)
    @discardableResult func putRecord(did: String, collection: String, rkey: String, record: JSONObject, swap: SwapRecord?) async throws -> RateLimit?   // swap: `.version(cid)` or `.absent`; only an occurrence's put (I-122), a running clock's change (C-260) and a new copy from Apple Health (C-278) send one
    func deleteRecord(did: String, collection: String, rkey: String) async throws
    func spaceGetRecord(space: String, did: String, collection: String, rkey: String) async throws -> RepoRecord?   // as getRecord, of the account's own; asked before a new Health copy in a space
    @discardableResult func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws -> RateLimit?
    func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws
    // connectionService.js
    func listForeignRecords(did: String, collection: String, maxPages: Int) async throws -> (records: [JSONValue], capped: Bool)
    func previewConnection(did: String, connection: ConnectionConfig, scale: Int) async throws -> ConnectionPreview
    func listRepoCollections(did: String) async -> [String]?
    func fetchSampleFields(did: String, collection: String) async -> SampleFields
    // spaceService.js (never throws; failed = ordered, de-duplicated collections)
    func loadSpaceBundle(did: String, space: String) async -> SpaceBundle
    // postService.js
    func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult
    // didResolver.js
    func resolveHandleToDid(_ handle: String) async throws -> String?
}
public struct OneLoad: Sendable { public var services: any StoreServices
    public var stands: (@Sendable () async -> Bool)? }   // nil: the reads carry the session themselves
public struct SpaceBundle: Sendable, Hashable { public var space: String; public var trackers: [RepoRecord]
    public var entriesByTracker: [String: [RepoRecord]]; public var folders: [RepoRecord]; public var challenges: [RepoRecord]
    public var participations: [RepoRecord]; public var parts: [RepoRecord]; public var folderParts: [RepoRecord]
    public var failed: [String] }                       // owner 02 (StoreTypes.swift); parts, folderParts: P8.3, P8.4 (C-131)
// Services/PostService.swift (owner 03)
public struct Mention: Sendable, Hashable, Codable { public var did: String; public var handle: String }   // Hashable added (06)
public struct ComposedPost: Sendable, Hashable { public var message: String; public var mentions: [Mention]
    public var embed: JSONObject?; public var ogImageUrl: URL?; public var langs: [String]?
    public var rkey: String? }                          // nil: a new TID; a due post's own (C-248)
public struct PostResult: Sendable, Hashable { public var uri: String; public var cid: String?; public var rkey: String }
// Services/ConnectionService.swift (owner 03)
public struct ConnectionPreview: Sendable, Hashable { public var records: Int; public var entries: [SyntheticEntry]; public var capped: Bool }
public struct SampleFields: Sendable, Hashable { public var sample: OrderedJSON?; public var fields: [SamplePath]; public var count: Int? }
```

### 3.8 Clock, ids, connectivity, locale (owner 02)

```swift
// Store/Core/StoreEnvironment.swift
public protocol StoreClock: Sendable {
    func now() -> Date
    var cal: JSCalendar { get }        // the device zone at the time of the call
    var locale: Locale { get }         // the device locale (formatting only; copy is English, I-29)
}
public struct SystemStoreClock: StoreClock { public init() }                       // reads Date(), TimeZone.current, Locale.current
public struct FixedStoreClock: StoreClock { public init(now: Date, timeZone: TimeZone, locale: Locale) }   // tests, previews
public protocol IDSource: Sendable { func tid() -> String; func opId() -> String }
public struct SystemIDSource: IDSource { public init() }                           // TIDGenerator.shared (01 §4.12)
@MainActor public protocol ConnectivityProvider: AnyObject { var isOnline: Bool { get } }   // true until known otherwise
```

- `SystemStoreClock`, `SystemIDSource` and `TIDGenerator.shared` are the ONLY
  TrackerKit code allowed to call `Date()`, `TimeZone.current`,
  `Locale.current` or a random source. Every other TrackerKit function takes
  `now: Date` and `cal: JSCalendar` (and `locale: Locale` when it formats)
  as **parameters without default values** (C-31). Parameter labels are
  exactly `now:`, `cal:`, `locale:`.
- App views get the same values from the environment: `@Entry var
  storeClock: any StoreClock` set by `AppRootView`, and a minute tick from
  `TimelineView(.everyMinute)` (`MinuteClock`, 13 §1.3) passed as `now`.

### 3.9 `KeyValueStore` (owner 02)

```swift
// Store/Persistence/KeyValueStore.swift
public protocol KeyValueStore: Sendable {
    func string(forKey key: String) -> String?
    func setString(_ value: String?, forKey key: String)     // nil removes
    func data(forKey key: String) -> Data?
    func setData(_ value: Data?, forKey key: String)         // nil removes
    func removeAll(withPrefix prefix: String)                // per-DID cleanup on sign-out
}
public final class UserDefaultsKeyValueStore: KeyValueStore, @unchecked Sendable { public init(suiteName: String?) }  // App Group suite
public final class MemoryKeyValueStore: KeyValueStore { public init() }   // Mutex-backed; tests and previews
```

Keys are the web's localStorage keys verbatim (02 §3.6, 03 `HostSettings`,
04 `ClockMemory` `tracker-last-clock`, 11 `ui-theme`, `tracker-keyboard-shortcuts`,
03 `tracker-had-session`, `tracker-spaces-support-<did>`, `tracker-pending-ref`,
02 `tracker-groups-<did>`, 27 `tracker-bsky-graph-<did>`,
and P9.1's `tracker-accounts`: the accounts this device has signed in with,
public fields only, C-136).
Native-only App Group keys: `runningClock` (`SharedClockMirror`, 21 §3.3) and
`focus-filter` (`FocusMirror`, 21 §12: `{ folderURI, quietSocial }`, written by
`TrackerFocusFilter.perform`, read by Home and the Today widget). Health keys
are neither `KeyValueStore` keys nor `UserDefaults`: they live in
`health-device.json` in the app sandbox (C-88), which replaces 20's
`health.linkedMetrics` (20 §5.4) and C-66's `health.syncHere`.

### 3.10 `JSCalendar` and the JS helpers (A6; `Util/Core/`)

```swift
// Util/Core/JSCalendar.swift (owner 04; 04 §3.2 verbatim plus the two marked additions)
public struct JSDateParts: Sendable, Hashable { /* year, month0, day, hour, minute, second, millisecond, weekday0 */ }
public struct JSCalendar: Sendable, Hashable {
    public let timeZone: TimeZone
    public init(timeZone: TimeZone)                          // no default (C-31)
    public static var current: JSCalendar { get }            // app target and SystemStoreClock only
    public func make(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0, _ ms: Int = 0) -> Date
                                                             // new Date(y, …): a year 0…99 is 1900 + y (built, K1.1);
                                                             // startOfDay, adding*, parseLocal keep the year (§6.4)
    public func parts(of date: Date) -> JSDateParts
    public func startOfDay(_ date: Date) -> Date
    public func addingDays(_ n: Int, to date: Date) -> Date
    public func addingMonths(_ n: Int, to date: Date) -> Date
    public func addingYears(_ n: Int, to date: Date) -> Date
    public func startOfWeek(_ date: Date) -> Date            // Monday 00:00 (D-18)
    public func dayKey(_ date: Date) -> String               // `${y}-${MM}-${dd}`, year unpadded (= todayLocalDate)
    public func parseLocal(day key: String, hour: Int = 0, minute: Int = 0) -> Date?
    public var gregorian: Calendar { get }                   // ADDED: Calendar(identifier: .gregorian) in timeZone, for
                                                             // HealthKit intervals and UNCalendarNotificationTrigger only
}

// Util/Core/JSDate.swift (owner 01; was 01 Util/LocalDay.swift, 02 Util/ISOTime.swift)
public enum LocalDay { public static func string(from date: Date, cal: JSCalendar) -> String   // = cal.dayKey
                       public static func isValid(_ s: String) -> Bool }                        // ASCII ^\d{4}-\d{2}-\d{2}$
public enum ISOTime { public static func string(_ date: Date) -> String                        // Date#toISOString
                      public static func string(ms: Double) -> String? }                    // new Date(ms).toISOString():
                      // truncated toward zero, ±YYYYYY outside 0…9999, nil for NaN, ±∞ or |ms| > 8.64e15 (C-115)
public enum JSDate {
    public enum Forms: Sendable { case model, gpx }   // .model: the record subset (01 §3.6), V8's extended ±YYYYYY year
                                                      // too (-000000 refused); .gpx adds a space for the T and RFC 1123
                                                      // (09's GpxReader, other apps' records; C-116)
    public static func parseMs(_ s: String?, cal: JSCalendar, forms: Forms = .model) -> Double?   // Date.parse as epoch ms,
                                                      // nil = NaN or a refused form or past ±8.64e15 ms (C-115)
    public static func parse(_ s: String?, cal: JSCalendar, forms: Forms = .model) -> Date?       // parseMs as a Date
}

// Util/Core/JSNumber.swift (owner 01; was Util/JSNumber.swift)
public func jsRound(_ x: Double) -> Double                   // Math.round: ties toward +∞
public func jsNumberString(_ x: Double) -> String            // Number#toString
public func jsToFixed(_ x: Double, _ digits: Int) -> String  // Number#toFixed on the exact binary value

// Util/Core/JSCoercion.swift (owner 01; was Model/JSON/JSONCoercion.swift)
public func jsTruthy(_ v: JSONValue?) -> Bool
public func jsNumber(_ v: JSONValue?) -> Double              // JS Number(x); NaN for undefined
public func jsNumber(string s: String) -> Double             // JS Number(s): StringNumericLiteral after JSText.trim (C-182)
public func jsString(_ v: JSONValue?) -> String              // JS String(x) (06's JSText.string)

// Util/Core/TypedNumber.swift (owner 04; 04 §2.12.1, C-266)
public func typedNumber(_ typed: String, locale: Locale?, places: Int? = nil) -> Double   // NaN where it is none
public enum TypedNumber { /* text(_:locale:places:), digits(_:locale:places:), cleaned(_:locale:places:) (C-272),
                             latinDigits(_:locale:), plain(_:places:) */ }

// Util/Core/JSText.swift (owner 06; absorbs 01 Util/JSString.swift and 05 Drafts.clampText)
public enum JSText {
    public static func isWhitespace(_ s: Unicode.Scalar) -> Bool   // ECMAScript WhiteSpace+LineTerminator; not U+0085, not U+200B
    public static func trim(_ s: String) -> String                 // String#trim (02/03 `jsTrim`)
    public static func trimEnd(_ s: String) -> String
    public static func collapseWS(_ s: String) -> String           // replace(/\s+/g, ' ')
    public static func removeAllWhitespace(_ s: String) -> String
    public static func utf16Count(_ s: String) -> Int              // JS .length (maxLength, slice, charAt)
    public static func utf16Prefix(_ s: String, _ n: Int) -> String   // slice(0, n); a cut pair drops the high surrogate
    public static func utf16LastIndex(of needle: Character, in s: String) -> Int
    public static func scalars(_ s: String) -> [Unicode.Scalar]    // Array.from(s)
    public static func scalarPrefix(_ s: String, _ n: Int) -> String   // Array.from(s).slice(0, n).join('') (01 clampCodePoints)
    public static func utf8Count(_ s: String) -> Int
    public static func clampText(_ s: String, graphemes: Int, bytes: Int = .max) -> String   // trackerDraft.clampText (05)
    public static func utf8Equal(_ a: String, _ b: String) -> Bool // JS === on strings (code units), for dedupe/identity
}

// Util/Core/JSCollation.swift (owner 01)
public func jsLocaleCompare(_ a: String, _ b: String) -> Int      // String#localeCompare (ICU root, 01 §4.14): -1, 0, 1

// Util/Core/FormURLEncoding.swift (owner 06; absorbs 03 JSEncoding and 11's jsURIComponent)
public enum URIComponent { public static func encode(_ s: String) -> String      // encodeURIComponent
                           public static func decode(_ s: String) -> String? }   // nil where JS throws URIError
public enum FormURLEncoding {
    public static func encode(_ s: String) -> String                              // URLSearchParams serializer
    public static func query(items: QueryItems) -> String                         // drops nil; list comma-joined; bool true/false (XRPC)
    public static func queryDroppingEmpty(_ pairs: [(String, String?)]) -> String // og.js#qs / appLink.js: drops nil AND ""
    public static func decodeForm(_ query: String) -> [(String, String)]          // "+" → space, then percent-decode (callback URL)
}

// Util/Core/JSFormat.swift (owner 04; 04 §3.2, with cal: replacing timeZone:)
public enum JSFormat { /* formatNum(_:locale:), formatPlaces(_:_:trim:locale:), formatFixed(_:_:trim:locale:) (C-274),
                          formatCompact(_:locale:), formatReading(_:unit:dash:locale:),
                          pluralize, relativeTime(_:now:locale:cal:), timeLabel(_:locale:cal:), dayLabel(_:now:cal:locale:) */ }
// Util/Core/JSLocaleNumber.swift (owner 06)
public enum JSLocaleNumber { public static func fixed(_ n: Double, digits: Int, locale: Locale) -> String }
                             // `plain` removed: use JSFormat.formatNum. `enGB` removed (2026-11-22): its one
                             // caller, referrals' countWords, now follows the device locale (06 §2.14)
// Util/Core/DateWords.swift (owner 04)
public struct DateWords: Sendable { public init(locale: Locale, cal: JSCalendar)
                                    public func string(_ date: Date, _ template: DateTemplate) -> String }
// Util/Core/DayValue.swift (owner 04)
public struct DayValue: Sendable, Hashable { public var date: String?; public var value: Double? }
```

### 3.11 Logging (owner: this file)

```swift
// Util/Core/LogSink.swift
public enum LogLevel: String, Sendable { case debug, info, warning, error }
public struct LogSink: Sendable { public init(_ write: @escaping @Sendable (LogLevel, String) -> Void)
                                  public static let silent: LogSink; public func callAsFunction(_ l: LogLevel, _ m: String) }
```

TrackerKit never imports `os`; types that log (04 `project.missingLinkCtx`, the
drain) take a `LogSink`. The app passes one backed by
`Logger(subsystem: "app.ethogram", category: …)`.

### 3.12 `ToastCenter` (owner 02; drawn by 11's `ToastHost` with 10's `ToastView`)

```swift
// Store/ToastCenter.swift
public enum ToastKind: String, Sendable { case info, success, error }
public struct ToastAction: Sendable { public let label: String; public let perform: @MainActor @Sendable () -> Void
                                      public init(label: String, perform: @escaping @MainActor @Sendable () -> Void) }
@MainActor @Observable public final class ToastCenter {
    public struct Toast: Identifiable, Sendable { public let id: Int; public let message: String; public let kind: ToastKind
                                                  public let action: ToastAction?; public let dismissible: Bool
                                                  public var leaving = false }   // dismissed: drawn leaving, then removed
    public private(set) var toasts: [Toast] = []
    public init()                                                         // the app constructs it (§3 preamble)
    public static let actionTTL: Duration = .milliseconds(8000)           // ACTION_TTL (WCAG 2.2.1)
    public static let leaveInterval: Duration = .milliseconds(160)        // LEAVE_MS (web PR #167; C-125)
    @discardableResult
    public func push(_ message: String, _ kind: ToastKind = .info, ttl: Duration? = .milliseconds(3500),
                     action: ToastAction? = nil, dismissible: Bool = true) -> Int
        // nil or .zero ttl: stays; with an action, life = max(ttl, actionTTL)
    public func dismiss(_ id: Int)                  // marks it leaving; a Task removes it after leaveInterval (never the
                                                    // fade's end); a second dismiss or an unknown id changes nothing
    public func hold(_ id: Int, _ held: Bool)       // holdToast: pause while focused or pointed at, resume with what was left
    public func isShowing(_ id: Int) -> Bool        // toastShowing: present and not leaving
    public func clear()                             // P9.1, no JS: every timer cancelled, the list emptied at once, so no
                                                    // Undo acts on the next account (02 §3.10, C-127)
}
```

11's `push(message, type:, ttl: 3.5s, action: (label, handler)?)` and 12's
`tone:`/seconds are this call: `toasts.push(text, .success, ttl: .milliseconds(2500))`.
The web's `holdToast`/`toastShowing` are `hold(_:_:)`/`isShowing(_:)` (02 §3.8,
added 2026-11-22). 11's `ToastHost` draws the band (10 §9 Toast: placement,
the staying toasts' height published as an inset, the check-in page's top
placement) and calls `hold` from `ToastView.onHold`.

### 3.13 Haptics intent (owner 05; app mapping 10 §5.7)

```swift
// Util/Platform/HapticIntent.swift (TrackerKit)
public enum HapticIntent: String, Sendable, CaseIterable { case select, light, medium, heavy, success, warning, celebrate }
public enum HapticsGate { public static func shouldFire(enabled: Bool?, reduceMotion: Bool) -> Bool }   // enabled != false && !reduceMotion
// Platform/Haptics.swift (app)
@MainActor enum Haptics { static func fire(_ intent: HapticIntent) }   // UIKit feedback generators, gated by HapticsGate
extension HapticIntent { var feedback: SensoryFeedback { get } }        // 10 §5.7 table; celebrate = .success then .impact(weight: .light)
```

The store's closure is `haptic: @escaping @MainActor (HapticIntent) -> Void`
(02's `HapticKind.light/.medium` are `HapticIntent.light/.medium`). Views use
`.sensoryFeedback(intent.feedback, trigger:)` gated the same way.

### 3.14 Router names (owner 11; route payload rule from 13)

```swift
// Util/Routing/Paths.swift (TrackerKit; owner 11)
public enum Place: String, Sendable, Hashable, Codable, CaseIterable { case home, trackers, friends, you }
public enum TrackerSuffix: String, Sendable, Hashable, Codable { case history, log }
public enum TrackerSettingsSection: String, Sendable, Hashable, Codable, CaseIterable {
    case details, input, goal, metrics, checkins, sharing, connection, health, more }
    // metrics: the web's SECTION_IDS (P8.2, 12 §10.1); health: native only (25 §3.3)
public enum NewTrackerStep: String, Sendable, Hashable, Codable, CaseIterable {   // /trackers/new[/details|goal|who|all]
    case kind, details, goal, who, all                                            // 05's FormStep + ONE_PAGE ("all")
    public var formStep: FormStep? { get }                                        // nil for .all (the one-page form)
}
public enum Paths { /* path builders; areasPath = "/trackers?group=folder" (AREAS_PATH, P8.4), the legal paths */ }
public enum LegalPage: String, Sendable, Hashable, Codable, CaseIterable {   // P6.19's legal pages (11 §10.3, C-194)
    case privacy, terms, contact
    public var path: String { get }; public var title: String { get }
    public static func of(path: String) -> LegalPage?; public func url(_ config: AppConfig) -> URL?
}
public enum RouteParser { /* recordTarget, tabForPath -> Place, isMe, recordKind, legacy redirects (nav.js) */ }

// App/AppRoute.swift (app; nonisolated per A3)
nonisolated enum AppRoute: Hashable, Codable, Sendable {
    case checkins, checkinSetup(id: String)                       // "new" creates
    case tracker(uri: String, suffix: TrackerSuffix?)
    case trackerSettings(uri: String, section: TrackerSettingsSection?)
    case profile(actor: String, tab: ProfileTab?)
    case activity(uri: String)                                    // was 11's .activity(did:rkey:)
    case challenge(uri: String), groups
    case group(uri: String)                                       // a private group's space, or an Atmosphere Group's handle, DID or space (13 §1.2)
    case area(uri: String)                                        // a public folder's permalink (P8.4; isPublic false)
    case notifications, achievements, leaderboard, settings, blockedAccounts, spaces, invites, editProfile
    case acknowledgements                                         // native only, no web path (C-79)
    case appleHealth                                              // native only, no web path: 25 §6's review screen
    case notFound(path: String)
}
nonisolated enum FlowRoute: Hashable, Codable, Sendable, Identifiable {     // presented as fullScreenCover
    case checkin(id: String), checkinDone(id: String, rkey: String?)
    case newTracker(step: NewTrackerStep, kind: KindID?, startIn: TrackerDestination?)   // 12's superset; .all = one page
    case newChallenge, newGroup
    var id: Self { self }
}
// App/AppRouter.swift
@MainActor @Observable final class AppRouter {
    var selectedTab: Place = .home                 // never a tab the TabView hides (27 SDK may crash, 23 §2.3)
    var homePath: [AppRoute] = []                  // one stored path per tab: [Place: NavigationPath]
    var trackersPath: [AppRoute] = []              // cannot be bound with a default subscript (23 §6.1)
    var friendsPath: [AppRoute] = []
    var youPath: [AppRoute] = []
    var flow: FlowRoute?
    let hints = RouteHints()
    // movers: the web names of 11 §1.2 with 13 §1.2's signatures; each returns Bool (false before launch)
}
// App/RouteHints.swift
@MainActor final class RouteHints { /* one-shot seeds keyed by URI/DID/check-in id: CheckinStart, CarriedUndo,
    NewChallengeHint, GroupHandoff, New group's kind, profile/activity/challenge hints (13 §1.2), addCheckpoint (11 §1.2, 12 §10.1) */ }
struct CheckinStart: Sendable, Hashable { var rkey: String?; var card: String?; var fromSummary: Bool; var undo: CarriedUndo? }  // 11 §1.2 location.state
struct CarriedUndo: Sendable, Hashable { var plan: UndoPlan; var text: String; var name: String; var reopen: Bool }
    // .checkinDone's `last`: 11 §4.7 `{ ...plan, text, name, reopen }` (11 may refine the types)
struct NewChallengeHint: Sendable, Hashable { var group: String?; var invitees: [PersonRef] }   // 13 §8.1
struct GroupHandoff: Sendable, Hashable { var add: [PersonRef]; var name: String? }            // 13 §6.6: people to add, name when unnamed

// Util/Checkin/CheckinFlowEngine.swift (TrackerKit; owner 11)
public struct UndoPlan: Sendable, Hashable {
    // exactly 11 §4.7's fields: uri, before { answered, skipped, entries }, added, edited, removed,
    // number, clock, stopped, milestone; field types as 11 §4.7 ports them
    public init(…)
}
```

Route cases carry only identifiers and small value enums; everything else
(records, people, undo plans, hints) rides `RouteHints`, consumed once on
appear, so routes stay `Codable` for state restoration (`KeptPlaces`, 11 §2.8: the pages in each place, not a flow or a sheet). **Every type in an
`AppRoute`/`FlowRoute` payload is a TrackerKit (nonisolated) type that is
`Codable, Hashable, Sendable`, and declares `Codable` in its own file** (a raw
`String` enum gets no `Codable` unless declared; an app-side extension would
be a retroactive conformance). So 06's `ProfileTab`, 05's `KindID` and 01's
`TrackerDestination` add `Codable` where they are declared (reproduced: without
it, `FlowRoute`/`AppRoute` fail with "does not conform to protocol
'Decodable'"). `FormStep` no longer rides a route (`NewTrackerStep` does).

**Added 2026-11-22 (web 71efad6; 11 §1.2–§1.3, §2.2, §2.15):** `Paths.swift`
gains `PublicPage`, `publicPageOf(_:)` (the web's `nav.js#publicPageOf`: a
profile and its tabs, a tracker and its history, a challenge, a check-in),
`flowOf(_:)`, `groupPagePath(_:)` and `RouteParser.Me`; `AppRoute.isPublic`
reads `publicPageOf`. `GatePhase.swift` gains `SignedOutView`, `BootChrome`,
`FlowBootShape`, `BootShape` and their functions. The new TrackerKit file
`Util/Routing/PageTransition.swift` (owner 11) ports `transitionFor` and
`sameScreen` (`PageTransitionKind`, `NavAction`) with check-shell's cases as
vectors; 10 §5.5 maps each kind to native (C-101). `RouteHints` gains the made
toast (`openTracker(_:madeToast:)`: New tracker's toast travels to the new
page once) and the summary's `card`. `App/RecordRoute.swift` holds
`RecordUriState { uri, status, retry }` (the port of
`hooks/useRecordUri.js#useRecordUriState`), handed to the tracker,
challenge and activity screens (12, 13). Incoming URLs follow C-96.

**Added 2026-12-16 and 2026-12-17 (web `ddecb23` and `2ac5180`; 11 §1.2,
§2.8, §10.3, §11.3; 12 §10.1):** `AppRoute.area(uri:)` (12's screen: your
own folder is its area's page, someone else's opens their profile);
`RouteParser.recordTarget` gains `.area` for a folder in a public repo with
no suffix (a folder under `/space/…` or with a suffix is `.notFound`; the
`/folder/*` redirect still lands on Trackers). `PublicPage` gains `.legal`
(`privacy`, `terms`, `contact`, tested first), which has no `AppRoute`: a
received legal link presents the Safari sheet (`openLegal(_:)`). The movers
gain `openArea(_ folderOrUri:, replace: Bool = false) -> Bool` (falls back
to Trackers grouped by area), `openImportSheet(_ trackerUri: String)` and
`openAccounts(intent: AccountsIntent? = nil)` (both on `OverlayCenter`) and
`openLegal(_ page: LegalPage)`. `OverlayQueue`/`OverlayCenter` gain the
kinds `.import` (payload `trackerUri`) and `.accounts` (`intent:
AccountsIntent?`, one case `.add`); `needsAccount` covers both (the
whole list is in the next paragraph). `findOverlay` is not ported and
there is no `setOverlayBusy` (C-186). `TrackerSettingsSection.metrics` makes
`…/edit/metrics` parse.

**Books, Films and the pace's checkpoints (web `7ad3c23`; 11 §1.2, §2.8; 12
§10.1, §11.1; 14 §2.11, §9.2):** the movers gain `openLibrarySheet(_
trackerUri: String, uri: String? = nil, film: FilmWork? = nil)` (on
`OverlayCenter`), which opens the kind `.library` (payload `trackerUri`,
`uri`, `film`, each absent one nil; 14's `LibrarySheet` draws it), so
`needsAccount` = `compose`, `log`, `report`, `import`, `accounts`, `library`
(the web's `OVERLAY_NEEDS_ACCOUNT`). `FlowRoute.newTracker`'s parser reads
`?kind=auto`, `?kind=books` and `?kind=films` into 05's `KindID` `.auto`,
`.books` or `.films` and ignores any other web kind (25's native `?kind=health`
below stays the app's). `RouteHints` gains `addCheckpoint`, a one-shot seed:
a `Set<String>` of the settings routes' tracker URIs. The mover
`openTrackerSettings(_ uri: String, section: TrackerSettingsSection? = nil,
addCheckpoint: Bool = false)` inserts the `uri` as it pushes
`.trackerSettings(uri:, section: .goal)` when `addCheckpoint` is true and
`section == .goal` (the page's Add and Add a checkpoint, 12 §7.14), and so
does a received `…/edit/goal?add=checkpoint` (11 §1.2, §1.3); another section, or
no router yet, sets nothing. The settings view takes it once as it appears,
`hints.addCheckpoint.remove(uri) != nil`, only for `section == .goal` (12
§10.1). It is never part of the route, so a restored route adds none.

**Native-only routes from 25:** `TrackerSettingsSection.health` (`RouteParser`
accepts `…/edit/health` in the app only; the web has no such section, so a
web link never names it), `AppRoute.appleHealth` (pushed from the Settings
and You rows, no web path, like `acknowledgements`), and 05's `KindID` gains
`case health` (`?kind=health`, New tracker's *From Apple Health* card, shown
only where Apple Health is available).

### 3.15 Composition root (owner 02 for wiring, 23 for the App)

```swift
// App/AppContainer.swift (was 02's StoreBootstrap, 23's AppStore, 21's AppStore.shared)
@MainActor final class AppContainer {
    static let shared: AppContainer                 // built once by AppContainer.live() on first access
    let config: AppConfig; let auth: AuthSession; let store: TrackerStore; let spaces: SpaceStore
    let groups: AtGroupStore                        // after `store` (its `mayWrite`); its `signIn` set once `auth` is made (C-292)
    let sync: SyncStatus; let toasts: ToastCenter; let device: CheckinDeviceStore; let notifications: NotificationStore
    let onboarding: OnboardingState; let compose: ComposeRequests; let celebrations: CelebrationCenter
    let appView: AppViewTrust; let social: SocialCaches; let intelligence: IntelligenceService
    let reminders: ReminderCenter; let router: AppRouter
    let signOut: StoreSignOut                       // the SignOutCoordinator; built before `auth` (AuthSession.init takes it)
    let healthOverlay: HealthOverlay; let leveling: LevelingModel
    let healthDevice: HealthDeviceStore             // 25 §9.4; built before `store`, which takes `healthDevice:` beside `health:`
    let support: SupportModel                       // 13 file, 24 §6.7 behaviour
    let libraries: LibraryStore                     // P10: 14 §3.9; a leaf store built before `signOut`, which takes `libraries:`
    let appStore: AppStoreSupport                   // added in N6.5: app `Platform/Store/` (24 §7.3); live() calls appStore.start()
    var intentService: any TrackerIntentService { get }   // 21 §3.5 adapter over the store
    static func live() -> AppContainer
    static func preview(_ fixture: PreviewFixture) -> AppContainer   // DEBUG; PreviewStoreServices over the sample account `fixture` names
}
```

`AppContainer.live()` calls `appStore.start()` so `Transaction.updates` is
observed before launch finishes, the same moment C-41 sets the notification
delegate (24 §7.1); `support` and `appStore` go into the environment in
`AppRootView`. Until N6.5 attaches StoreKit, `support.offers` stays
`.unavailable` (24 §0).

**Several accounts (P9.1).** The container is built once and kept for the
life of the process: an account switch, an account added at sign-in and a
sign-out that carries on all end in `signOut.switchStores(to:)`, which
rebinds the same stores to the next DID in process. No `let` is replaced,
there is no `.id(did)` on the root and no new scene (C-127, 23 §6.1); the
shell starts over by C-197. `live()` builds the app's `AccountChangeHub`
(`App/AccountChangeHub.swift`) over the container's objects and sets it as
`signOut.leaving` and `signOut.arrived`, the one way any module hears of an
account change (C-129, 02 §3.10's table).

Preview pieces visible to the app (not only to tests): TrackerKit
`Store/Preview/PreviewStoreServices.swift` and `PreviewHealthSource.swift`
(whole files under `#if DEBUG`; Xcode builds the local package in the app's
configuration, so Release has neither), and the generated
`Tracker/Resources/Preview/fixture-*.json` (`fixture.mjs`'s
`buildFixture().snapshot`, one file a variant the web's harness shoots, listed
in `ios/Tools/preview-fixtures.mjs`, written by
`ios/Tools/export-trackerkit-data.mjs`, excluded from Release by §1.3 edit 8;
`fixture-snapshot.json` is the plain account the tests read,
`fixture-groups.json` the Atmosphere Groups of `groups.mjs`). `PreviewFixture`
(app) reads the launch arguments (`-fixture`, `-route`, `-now` and the rest:
README, "How to build, test and shoot it"), and TrackerKit's `PreviewWorld`
(`Store/Preview/`) stands in for the servers, `PreviewGroupHost` for `/groups/*`
and the groups' host; `Tests/TrackerKitTests/Support/FakeStoreServices` is
built on `PreviewStoreServices`. DesignGallery and every `#Preview` use
`AppContainer.preview`.

### 3.16 Other single-owner types every module meets

| Type | Owner, file | Shape (binding parts) |
|---|---|---|
| `Substrate`, `InputMethod`, `TrackerVisibility` (01's `Visibility`, renamed: SwiftUI exports `Visibility`, C-25), `Engagement`, `GoalType`, … every lexicon enum | 01, `Model/Enums.swift` | 01 §4.5; `LexEnum` (now `Codable`); `TrackerDestination` adds `Codable` (§3.14; built, K1.2). Phase 8's ten wire enums too, cases and raw values only (C-109): `MeasureDimension`, `UnitSystem` and `MeasureUnit` (07's case names), extended by 07 in `Util/Measure/Units.swift` (C-157); `FieldVisibility`, `RouteVisibility`, `FormEntryMode`, `SportID`, `MetricBasis`, `MetricAggregation`, `MetricPeriod` |
| `TrackerCollection`, `trackerNS`, `singletonRkey` | 01, `Model/Collections.swift` | 01 §4.8; the one registry |
| `RunningClock` | 02, `Store/Core/StoreTypes.swift` | `{ trackerUri: String, startedAt: String, category: String?, note: String? }`, Codable |
| `UnitsViewer` | 07, `Util/Measure/Units.swift` | `{ system: UnitSystem, did: String?, locale: Locale }`, `init(system:did:locale: = Units.enUS)`, `forOthers` (07 §3.2, C-274); the store's `unitsViewer` (02 C-122) |
| `Measure`, `FigureHolder`, `FieldRef`, `FigureOpts` | 07, `Util/Measure/Measure.swift` | `Measure { dimension, override: MeasureUnit?, ownerDid, reads: SportUnits?, trim, base, scale }`; `FigureHolder { uri, did, value: JSONObject }` with `init(uri:did:value:)`, `init(_ record: RepoRecord)`, `init(jsObject:)`; `FigureOpts { field: FieldRef?, system, owner, unit, trim, bare }`, `merged(with:)` (07 §3.3) |
| `DerivedMetric`, `LiveSession`, `MetricKind`, `MetricBasisOption`, `MetricTargetSpec` | 07, `Util/Measure/TrackerMetrics.swift` | 07 §3.6; a metric itself is 01's `MetricDef` (C-162) |
| `PartsState`, `PartsHold` | 08, `Util/Privacy/PrivateInputs.swift` | `PartsState(read:reachable:)`, default `(read: false, reachable: true)`; `enum PartsHold: String { loading, unavailable }`; 02 fills the state and declares neither (C-169) |
| `AreaPartGate` | 08, `Util/Trackers/Areas.swift` | `enum AreaPartGate: String { ready, loading, unavailable }`, `hold: PartsHold?` (C-174) |
| `SessionConflict` | 04, `Util/Analytics/Analytics.swift` | `{ trackerUri, startedAt, sessions: [Stop] }`, `Stop { rkey, endedAt, seconds }`, Sendable, Hashable, Codable |
| `TrackerLabel`, `TrackerLabels` | 04, `Util/Labels.swift` | §7 C-23 |
| `GlyphName`, `TrackerGlyph` | 05, `Util/Trackers/TrackerGlyph.swift` | 21 cases in `TRACKER_GLYPHS` order (`film` between `project` and `plug`, P10); app `ConceptIcon(rawValue:)` maps them |
| `GoalStatus`, `GoalEngine`, `GoalSeries` | 04, `Util/Goals/GoalEngine.swift` | 04 §3.5 (built, K2.2 wave 3); `GoalStatus`, Hashable, with a public memberwise `init` whose every field has a default (`type` `"none"`, `unit` `""`, `indeterminate` false, the rest nil) and `shape(type:indeterminate:)`; C-153's `stopped` joins it with 08's `ChallengeCountProblem` (K2.4a) or 06's `Challenge.progress` (K2.8); `GoalSeries { Day { date, value }, agg, days, targetScale: Int }`, `targetScale` clamped as `fromStored` reads it (`Scale.clamp`), with public `init(agg:days:targetScale:)` and `Day.init(date:value:)`, from `goalSeriesDays(_:entries:goal:)` and `goalSeriesDays(_:entries:)` (the tracker's own goal) (P9.2); `GoalEngine.init(cal:viewer:)` (C-138) |
| `GoalFigureFormatter` | 04, `Util/Goals/GoalPace.swift` | `public struct GoalFigureFormatter: Sendable { Options { places: Int?, bare: Bool, trim: Bool }; text: @Sendable (Double, Options) -> String; amount: @Sendable (Double) -> Double; init(text:amount:) (amount defaults to the real itself); callAsFunction(_:places:bare:trim:) }` (04 §3.12, the JS `fig(real, { places, bare, trim })` and `fig.amount`; `Options.init(places:bare:trim:)` defaulted; built, K2.2 wave 3). Made by 05's `TrackerPage.goalFigureWords` and 06's `Groups.challengeFigure`; read by `GoalPace`'s words and 06's `ChallengeReadings.paceLine`; `GoalPace` imports no page words |
| `CheckinDevice`, `CheckinWindow` | 04, `Util/Checkin/CheckinModel.swift` | 04 §3.11 (also the device store's value type) |
| `ReminderSchedule` | 04, `Util/Checkin/Reminders.swift` | 04 §3.11 (`kind: String` raw kept) |
| `CheckinPRNG.seed(id:date:)`, `CheckinPRNG.LCG` | 04, `Util/Checkin/CheckinModel.swift` | the only LCG |
| `FeedItem`, `FeedDay`, `FeedWords` | 06, `Util/Social/Feed/FeedItem.swift` | 06 §3.3 typed struct, hand-written `init(from:)` |
| `EngagementCounts` | 03, `Services/FeedService.swift` | `{ likeCount, likedByMe, comments: [ThreadComment] }` (was 03's `Engagement` struct) |
| `ReportSubject`, `ReportType` | 06, `Util/Social/Moderation.swift` | 06 §3.9; `ReportService.submitReport` takes it |
| `PersonRef` | 06, `Util/Social/Moderation.swift` | `{ did: String?, handle: String?, name: String?, avatar: String? }` (13 needs did/avatar) |
| `AppViewState` | 06, `Util/Social/AppViewState.swift` | `case dark, unknown, live, offline` (offline: profile screens only) |
| `SharePayload` | 06, `Util/Social/Share/ShareText.swift` | the composer payload; `ComposeRequests.open(_: SharePayload)` (02's `ComposePayload`) |
| `ImageService`, `PreparedImage`, `EntryImageDraft` | 05, `Services/ImageService.swift` | `actor ImageService { init(agent: any RepoAgent, identity: IdentityResolver) }` |
| `PreparedJPEG`, `ImagePrep` | 05, app `Platform/ImagePrep.swift` | `PreparedJPEG: PreparedImage`; strips ALL metadata (C-56) |
| `StoreRefusal`, `OkResult` | 02, `Store/Core/StoreTypes.swift` | `OkResult { ok, rkey?, refusal: StoreRefusal? }`; `public enum StoreRefusal: Sendable, Hashable { case archived, connected, guardrail(String), linkedMilestone, clockOrphaned, clockNotLoaded, clockArchived, leak(LeakRefusal), notLoaded(NotLoadedRefusal), checkinSpaceTracker, checkinCap, space(String), privateLeak, unsavedPrivate(String); public var message: String }`, `message` = the exact 02 §2.21 text (`guardrail` carries `checkGuardrail(...).message`, `space` the spaceStore text incl. `e.message ‖ fallback`, `privateLeak` `A change that would have made private space data public wasn’t saved.`, `unsavedPrivate` the words `unsavedPrivateWords` composes; C-121); `LeakRefusal: String` raw `folder widget milestone challenge like comment` (`folder`'s `message` now `A tracker in a group’s space can’t be in an area.`), `NotLoadedRefusal: String` raw `preferences profile checkins`, each with `message` = 02's `LEAK_REFUSED`/`NOT_LOADED` text (a raw-value enum cannot hold a dynamic message) |
| `AutoEntryDiff` | 02, `Store/Pure/AutoEntryDiff.swift` | §7 C-9 |
| `HealthLink` | 20, `Model/Defs/HealthLink.swift` | §7 C-8 (+ `publishFrom`, 25 §9.3) |
| `HealthPolicy`, `HealthPresets`, `HealthTier`, `HealthFlags` | 25, `Util/Health/HealthPolicy.swift` | 25 §9.4; the allow-list of everyday metrics decides the tier (C-83) |
| `HealthGate` (+ `HealthLinkState`, `HoldReason`, the decisions) | 25, `Util/Health/HealthGate.swift` | 25 §9.4 with its hold order; runs before every read, save and publish (C-84) |
| `HealthLinkFlow` | 25, `Util/Health/HealthLinkFlow.swift` | 25 §9.4; the link sheet's state machine (value type, effects out) |
| `HealthHistory`, `HealthPastStep`, `HealthPastStanding`, `HealthPast` (+ `HealthPastChoice`, `HealthPastRange`, `HealthPastCard`, `HealthPastWorkout`, `HealthPastCopies`) | 26, `Util/Health/HealthPast.swift`, `HealthPast+Workouts.swift` | 26 §3; how far back a tracker is filled in, the step of the link sheet that asks, where a tracker's past stands, and the pure rules of its reading and copying (C-276 to C-278) |
| `HealthDeviceStore`, `HealthDeviceFile` | 25, `Store/HealthDeviceStore.swift` | `@MainActor @Observable public final class HealthDeviceStore { public init(file: (any HealthDeviceFile)?, log: LogSink) }` over 25 §9.4's `HealthDeviceState` (C-88; `hasLinks(did:)`, C-236) |
| `HealthWorkoutLedger`, `HealthWorkoutLedgerStore` | 20, `Util/Health/HealthWorkoutLedger.swift`, `Store/HealthWorkoutLedgerStore.swift` | the ledger of copied and paired workouts (rkeys only, `removeAll(did:)`); `@MainActor @Observable public final class HealthWorkoutLedgerStore` over an injected 25 `HealthDeviceFile` (20 §7.6) |
| `TrackerIntentService`, `TrackerSnapshot`, `CheckinSnapshot`, `RunningClockSnapshot`, … | 21, `Intents/IntentFacade.swift` | 21 §3.5 with `Checkin` spelling, typed `Substrate`/`TrackerLabel`; every snapshot struct `Codable` (they go in the widget file); members added in §3.17 |
| `WidgetSnapshot`, `WidgetSnapshotReader` | 21, `Intents/WidgetSnapshot.swift` | §3.17; the only file widgets read (§7 C-16) |
| `IntentInbox`, `InboxRequest`, `InboxFile` | 02 (21 for the Apple halves), `Store/IntentInbox.swift` | §3.17, §7 C-16 |
| `HealthSource`, `HealthOverlay` | 20 (behaviour), `Util/Health/HealthSource.swift`, `Store/HealthOverlay.swift` | §3.17, §7 C-81 |
| `SharedContainer` | 21, `Store/Persistence/SharedContainer.swift` | `groupID`, `url() -> URL?` (nil on Linux / missing group); no `defaults` member (Apple-only code builds `UserDefaults(suiteName: SharedContainer.groupID)`, §5) |
| `StoreSignOut`, `AccountChangeHandler` | 02, `Store/StoreSignOut.swift` | `@MainActor public final class StoreSignOut: SignOutCoordinator { public enum Leaving: Sendable, Hashable { case signedOut, switched, forgotten, erased(inUse: Bool) }; public init(store:spaces:groups:device:notifications:toasts:compose:celebrations:onboarding:libraries:); public var leaving: (@MainActor (_ did: String, _ why: Leaving) async -> Void)?; public var arrived: (@MainActor (_ did: String) async -> Void)? }`, the implementer of 03's protocol (C-47), with its members `settleLocalClock()`, `resetAfterSignOut(carryOn:)`, `spacesNeedRefresh()` and P9.1's `flushPending() async -> Int`, `switchStores(to:)`, `deviceClock(of:) -> Bool`, `forgetAccountOnDevice(_:)` (C-127, C-136); `leaving` runs first on every account change, `arrived` last in `switchStores(to:)`, both set by `AppContainer.live()` to the app's `AccountChangeHub` (C-129). `@MainActor public protocol AccountChangeHandler: AnyObject { func leaving(_ did: String, _ why: StoreSignOut.Leaving) async; func arrived(_ did: String) async }`, one per hub row (02 §3.10) |
| `LibraryStore`, `LibraryEntry`, `LibraryStatus`, `LibraryAccount`, `LibraryStoreEnvironment` | 14, `Store/LibraryStore.swift` | `@MainActor @Observable public final class LibraryStore { public private(set) var entries: [String: LibraryEntry]; public init(environment: LibraryStoreEnvironment); entry(_:); load(_:force:) async; save(_:ops:) async -> LibraryRunResult; reset() }`, entries keyed `"did::id"`, never persisted (14 §2.10, §3.9); `LibraryStatus` `idle loading ready error offline`. Built in `AppContainer.live()` with the leaf stores and handed to `StoreSignOut` (`libraries:`), whose sign-out and switch call `reset()` (C-47, C-127) |

### 3.17 Widget snapshot, intent inbox and Health overlay (owners 21, 02, 20; added by this file)

21 never defines the widget file and 13/11 each assumed their own "App Group
snapshot", so the shapes are fixed here. Bodies follow the named owners.

```swift
// Intents/IntentFacade.swift (TrackerKit, owner 21): 21 §3.5 plus these members and types. 21 §3.5 also gives
// TrackerSnapshot `dimension`, `scale`, `entryMode`, `sport`, `figuresInApp` (C-224), and `unit` as the reader's
// unit; FolderSnapshot `memberIDs`; ClockChange `accountDID`; `LoggedNumber`, `LoggedRow`;
// `logNumber(trackerID:value:unit:day:) -> LoggedNumber` and
// `logWorkout(trackerID:distance:distanceUnit:moving:elevation:elevationUnit:day:) -> LoggedRow` (21 §3.6)
public struct ChallengeSnapshot: Sendable, Hashable, Codable { public var id: String; public var name: String; public var ruleLine: String }
public struct ChallengeStandingSnapshot: Sendable, Hashable, Codable {   // owner 13 (§18 words)
    public var challenge: ChallengeSnapshot; public var rank: Int?; public var of: Int?
    public var figure: String; public var gapLine: String?; public var startsLine: String?; public var endsAt: Date? }
public protocol TrackerIntentService: Sendable {
    // … 21 §3.5's members (Checkin spelling) …
    func challenges() async throws -> [ChallengeSnapshot]                            // ChallengeEntity/Query (13 §18)
    func challengeStanding(id: String, now: Date) async throws -> ChallengeStandingSnapshot?   // ChallengeStandingIntent
    func inviteLink(challengeID: String) async throws -> URL?                        // ShareInviteLinkIntent
    func exportAll(now: Date) async throws -> Data                                   // ExportDataIntent (ExportData.exportAllFile)
    func logRow(trackerID: String, values: String, note: String?, day: Date) async throws -> LoggedRow   // LogRowIntent (21 §7.9)
}

// Intents/WidgetSnapshot.swift (TrackerKit, owner 21)
public struct WidgetSnapshot: Sendable, Hashable, Codable {
    public static let currentVersion = 1
    public var version: Int; public var did: String?; public var writtenAt: String        // ISO
    public var trackers: [TrackerSnapshot]; public var folders: [FolderSnapshot]; public var checkins: [CheckinSnapshot]
    public var day: String                               // the local day `today` and `doneToday` speak of; past it a widget says neither
    public var isRead: Bool; public var checkinsRead: Bool   // false: this account's load has not come back, so an empty list says nothing
    public var doneToday: [String]                       // tracker URIs done today (Today widget, MarkDone control)
    public var nextCheckin: NextCheckinSnapshot?         // NextCheckin.summary (11): name, line, time, how many to go
    public var checkinMoments: [CheckinMoment]           // when that line changes later today: a timeline entry each
    public var pausedUntil: Date?
    public var today: DayProgressSnapshot
    public var challenge: ChallengeStandingSnapshot?     // the one ending soonest (13 §18 widget)
    public var figures: [String: [GlanceFigureMoment]]?  // by tracker URI: its page's head now and at each day, month and year
                                                         // that turns in the coming week (21 §10.4, C-309); none for a tracker
                                                         // whose figures show only in the app (C-85); nil in a file from before
    public var loggedDays: [String: [String]]?           // by tracker URI: which of the seven days up to `day` have something
                                                         // logged (a yes or no: a yes), day keys, oldest first; none for a
                                                         // project or a C-85 tracker; nil in a file from before
    public func figure(of id: String, at: Date) -> GlanceFigure?
    public func week(of id: String, at: Date, cal: JSCalendar) -> [GlanceDay]?   // the week ending on `at`'s day, today last
    public init(…)
    public static func build(trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], folders: [FolderRef],
                             checkins: CheckinsRef?, device: [String: CheckinDevice],
                             challenge: ChallengeStandingSnapshot?, did: String?, now: Date, cal: JSCalendar) -> WidgetSnapshot
}
public struct NextCheckinSnapshot: Sendable, Hashable, Codable { public var id: String; public var name: String
    public var line: String; public var time: String?; public var toGo: Int; public var total: Int }  // owner 11
// Intents/GlanceFigure.swift (TrackerKit, owner 21 §10.4): 12's `HeroModel` as a widget draws it
public struct GlanceFigure: Sendable, Hashable, Codable { public var label: String; public var value: String?
    public var unit: String; public var note: String; public var progress: Double?; public var mark: Double? }   // 0 to 1
public struct GlanceFigureMoment: Sendable, Hashable, Codable { public var from: Date; public var figure: GlanceFigure }
public struct WidgetSnapshotReader: Sendable {          // a plain reader; NOT a TrackerIntentService
    public init(url: URL?)                              // StoreFiles.widgetSnapshot (§2 "Store files")
    public func read() -> WidgetSnapshot?               // nil: missing, undecodable, or version ≠ currentVersion
}

// Store/IntentInbox.swift (TrackerKit, owner 02): Linux-safe half
public struct InboxRequest: Sendable, Hashable, Codable {
    public enum Kind: Sendable, Hashable, Codable {     // every mutating TrackerIntentService member but logWorkout,
                                                        // which a non-app process refuses (C-219)
        case logNumber(trackerID: String, stored: Int)  // the stored integer, resolved at intent time (C-219)
        case setDone(trackerID: String, done: Bool), clearDay(trackerID: String)
        case startClock(trackerID: String, category: String?), stopClock
        case addListEntry(trackerID: String, text: String, title: String?, choice: String?)
    }
    public var id: String; public var at: String; public var day: String; public var kind: Kind   // at = ISO, day = local day key
    public var did: String                              // the account it was queued as, stamped then (C-223)
}
public protocol InboxFile: Sendable {                  // implemented by TrackerIntents' CoordinatedInboxFile
    func append(_ line: Data) throws
    func take(where isTaken: (Data) -> Bool) throws -> [Data]   // read and rewrite as one coordinated operation;
                                                         // the lines not taken stay, in order (C-223)
}
@MainActor public final class IntentInbox {
    public init(file: any InboxFile, store: TrackerStore, log: LogSink)
    public func drain()                                  // replays each request through the store action, in order, with its `at`/`day`;
                                                         // run first at the hub's `leaving` (`.switched`, `.signedOut`); a request
                                                         // for another DID than the bound one waits in the file for that account (C-223)
}
// Store actions the replay needs (02 adds the time parameter; nil = clock.now(), so screens are unchanged):
//   startClock(_:category:note:at:), stopClock(at:), tapToggle(_:entries:note:date:at:), untapToggle(_:entries:date:),
//   logNumber(…, date:) and clearDay(_:date:) (exist), addListEntry(…, date:, at:)

// Util/Health/HealthSource.swift (TrackerKit, owner 20): the TrackerKit ↔ HealthKit seam (20 §11 asks for it)
public protocol HealthSource: Sendable {
    func dailyValues(_ link: HealthLink, of tracker: TrackerRef, days: [String], cal: JSCalendar) async throws -> [HealthDayValue]
    func events(_ link: HealthLink, of tracker: TrackerRef, since: Date, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived]   // per-sample links
    // 26 §3.5: the same with an end, and the local day of the first figure another app or device gave (nil: none);
    // both have a default here (no end; no first day)
    func events(_ link: HealthLink, of tracker: TrackerRef, since: Date, until: Date?, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived]
    func firstDay(metric: String, sport: SportID?, cal: JSCalendar) async throws -> String?
    func save(_ entry: EntryRef, of tracker: TrackerRef, link: HealthLink, editedAt: Date) async throws    // write links
    func delete(_ entry: EntryRef, of tracker: TrackerRef, link: HealthLink) async throws
    // P8.5, P8.6 (20 §7.6): workouts of one sport that started in [since, until), oldest first, without routes;
    // one workout's route as the .raw of 09's WorkoutRoute.storedRoute, nil for none (the points live only in the call)
    func workouts(sport: SportID, since: Date, until: Date, cal: JSCalendar) async throws -> [HealthWorkout]
    func route(of uuid: String, visibility: RouteVisibility) async throws -> JSONObject?
}
// app Platform/Health/HealthSync.swift implements it; TrackerStore takes `health: (any HealthSource)?` (nil on Linux,
// in tests without Health, and on a device without Health access) and `healthDevice: HealthDeviceStore` (25)

// Util/Health/HealthAccess.swift (TrackerKit, owner 25): the seam to HealthKit's status calls. Metric ids in,
// never HealthKit types; the app's `nonisolated struct HealthAccessProbe` implements it (25 §9.7)
public protocol HealthAccess: Sendable {
    func isAvailable() -> Bool
    func requestStatus(read: Set<String>, save: Set<String>, workouts: [HealthWorkoutReads]) async -> HealthRequestStatus
                                                                                            // a throw → .unknown; workouts: C-235
    func saveStatus(_ metrics: Set<String>) -> HealthSaveStatus
    func limitedFrom(_ metrics: Set<String>, cal: JSCalendar) async -> [String: String]     // metric id → first whole known day
}

// Store/HealthOverlay.swift (TrackerKit; owner 02 file, 20 behaviour, 25 merge rule)
@MainActor @Observable public final class HealthOverlay {
    public init(cacheURL: URL?)                          // app sandbox Application Support/health-overlay.json (§2)
    public private(set) var entriesByTracker: [String: [EntryRef]]   // synthesized `auto` entries, deterministic rkeys
    public private(set) var knownFrom: [String: String]  // tracker URI → the first whole day Apple Health shares (25 §9.7)
    private(set) var readFrom: [String: String]          // every day from it on has been read; none before its past is (26 §3.5)
    private(set) var readFor: [String: HealthReadFor]    // what the tracker was when its rows were read (C-279)
    public func replace(trackerURI: String, entries: [EntryRef], knownFrom: String?)
    public func forget(trackerURI: String); public func removeAll()   // unlink; removeAll() never on an account change
    public func removeAll(did: String)                   // P9.1: each tracker URI's record DID through SpaceURI; Health's hub
                                                         // row at `leaving` `.signedOut` and `.forgotten` (C-216)
}
// TrackerStore+Selectors (owner 02)
public extension TrackerStore {
    var effectiveEntriesByTracker: [String: [EntryRef]] { get }   // 25 §9.5 step 3 (below), each list byEntryTime
    var glanceEntriesByTracker: [String: [EntryRef]] { get }      // effective minus the overlay entries of links where
                                                                  // HealthGate.onGlanceSurfaces is false (C-85)
    func readEntries(for trackerURI: String) -> [EntryRef]
}
```

Overlay rules: overlay entries are never enqueued, never written to
`StoreSnapshot` or the outbox, and never reach the PDS. **The merge (25 §9.5
step 3, replacing the old "overlay only while `health.publish != true`"):**
for a tracker this device reads (`HealthGate.read` says `.read`), its stored
entries with each stored `auto` entry replaced by the overlay entry of the
same rkey, plus the overlay entries that match no stored entry; an overlay
entry whose rkey matches a stored **manual** entry is dropped. Every other
tracker: stored entries only. So copied days are never counted twice, held
days still show, and a hand-logged day wins. A copied session stands as stored
(it may carry a note or its owner's times), and hides one of the same start. The
view is made per tracker, and an overlay's rows count only for the tracker they were
read for (C-279). **A workout tracker** (C-209)
replaces step 3: a stored row is never replaced; on this device it gains
only the `hr` and `hrMax` cells it lacks, display only (C-231: every path
that writes or sends a row starts from the stored row, and
`glanceEntriesByTracker` drops those cells and overlay routes), and the
overlay rows that match no stored rkey, aren't in the ledger's `copied` and
have no `sameAs` pair are added. Every display and derivation
reader on the app's own screens (Home, the tracker page, goal-engine call
sites, the check-in queue, insights, 22's on-device features) reads
`effectiveEntriesByTracker` / `readEntries(for:)`; the glance surfaces
(`WidgetSnapshot.build`, every intent, Spotlight, the Live Activity) read
`glanceEntriesByTracker` (C-85); leveling (XP keeps SQL parity),
persistence, the drain, the outbox and export read the stored
`entriesByTracker` (C-87).

### 3.18 Load states, refusals and the signed-out app (added 2026-11-22: web 71efad6)

The web's P6.18 and P6.19 added state that several specs read. One owner
each; every other spec uses these names.

```swift
// TrackerStore (02 §1.18, §1.19, §2.5, §3.4)
public private(set) var retrying: Bool              // a load that started from .error is running
public private(set) var refused: [String]           // tracker at:// URIs the server refused for good this session
public func wasRefused(_ uri: String?) -> Bool
@discardableResult public func claimRefused(_ uri: String?) -> Bool   // a screen that says "wasn’t saved" takes it out of the toast
public var loadFacts: LoadFacts { get }             // status, loadedAt, settledAt (05's LoadFacts)
public var ownRecords: OwnRecordsState { get }      // OwnRecords.ownRecordsState(loadFacts, online:)
public func ownBlockRead() -> (blockedDids: [String], localOutgoing: Bool)
// noAccount: with no signed-in DID every mutation returns its failure value before any optimistic
// change; createTracker, copyTracker, createFolder, createChallenge, createDashboard return RepoRecord?

// TrackerKit, 05 (Util/Trackers/TrackerPage.swift, OwnRecords.swift)
public struct LoadFacts: Sendable, Hashable { /* status, loadedAt, settledAt */ }
public enum MissingState { case wait, gone, offline, failed }          // TrackerPage.missingState(_:online:)
public enum RemoteReadFailure { case missing, failed }                 // TrackerPage.remoteReadFailure(_:)
public enum OwnRecordsState { case known, wait, offline, failed }      // OwnRecords.ownRecordsState(_:online:)

// App, 11
@MainActor @Observable final class LoadErrorCenter { cardShown; register(); unregister() }   // App/LoadErrorCenter.swift
@MainActor @Observable final class LoadRetry { … }                     // App/LoadRetry.swift: Try again on 11's and 13's cards
extension EnvironmentValues { var isSignedOut: Bool }                  // App/SignedOut.swift
// SyncStatus (02): waited, waitInterval. CelebrationCenter (02): retracted, celebrate(_:) -> Int, retract(_:),
// and reset() (P9.1, no JS: drops the pending payload, a deferred one and `retracted`, keeps the holds; C-127).
// ToastCenter: §3.12 (clear() on an account change). AppInfo (01): §4.1, I-2.
```

`LoadRetry` keeps its name: it is a shared helper several screens hold, like
`ChallengeBoardModel`, not one screen's view model (§5's first row). The
rulings that use these are C-97 to C-100.

---

## 4. Module ownership: every Swift file any spec proposes (and the files outside `ios/`, §4.7)

"Proposed as" lists other specs' paths or names for the same file; a file
listed there under another path does not exist. Owner = the spec whose
behaviour the file ports; it also owns that file's tests. Paths are relative
to `ios/Packages/TrackerKit/Sources/TrackerKit/` in §4.1, to the package
`Sources/` in §4.2, to `ios/` in §4.3–§4.6, and to the repo root in §4.7
(the backend, SQL and web files the port needs).

**As built (2026-12-25).** The tables below were the plan, and every file in
their first column is where they say unless its row says otherwise. The build
split many of them: 1,734 Swift files in all, a little under half of them
named here (1,897 on 28 December 2026).
A split keeps its owner and its folder and puts the planned name first
(`TrackerStore+HealthApply.swift` beside `TrackerStore+Health.swift`,
`DraftTotals.swift` beside the draft it came out of), and a suite sits in
`Tests/` where its file sits in `Sources/`. Where a table and the tree
disagree, the tree is right: find a type by its name, not by this list. New
since the plan: `ios/TrackerGlance/`, the widgets' faces, compiled into the
extension and into the Debug app, whose `-glance` page draws them.

### 4.1 `TrackerKit`

**Model/** (owner 01 unless noted)

| Canonical path | Contents | Owner | Proposed as |
|---|---|---|---|
| `Model/JSON/JSONValue.swift` | `JSONValue`, `JSONObject`, literals, accessors | 01 | 02 `Model/JSONValue.swift` |
| `Model/JSON/JSONCoding.swift` | `TrackerJSON` | 01 | 03 `Net/JSONBody.swift` |
| `Model/JSON/OrderedJSON.swift` | `OrderedJSON` | 01 (§3.1b) | — |
| `Model/JSON/JSONByteWriter.swift` | `JSONByteWriter`, what writes `TrackerJSON.encode`'s bytes | 01 (§4.2) | — |
| `Model/Lens/JSONConvertible.swift` | `JSONConvertible`, `LexEnum` (+ `Codable`) | 01 | |
| `Model/Lens/LexiconObject.swift` | `LexiconObject`, `LexiconRecord` | 01 | |
| `Model/Lens/RecordPatch.swift` | `RecordPatch`, `PatchValue` | 01 | 02 `Store/Core/StoreTypes.swift` (`PatchValue`, typealias) |
| `Model/RepoRecord.swift` | `RepoRecord` (+ `part: JoinedPart?`, C-111), lenses, `*Ref` aliases (`EntryPartRef`, `FolderPartRef` included), `JoinedPart`, `CodingUserInfoKey.trackerDid` | 01 | 01 `Model/Lens/RecordRef.swift`; 02 `Model/RepoRecord.swift` |
| `Model/Collections.swift` | `trackerNS`, `TrackerCollection` (26 cases, `isSpaceOnly`, `appCollections`; C-112), `Substrate` extensions, `singletonRkey` | 01 | 03 `Services/TrackerCollections.swift` |
| `Model/Enums.swift` | every lexicon enum incl. `Substrate`, `Engagement`, `GoalScope`, and Phase 8's `MeasureDimension`, `UnitSystem`, `MeasureUnit` (extended by 07), `FieldVisibility`, `RouteVisibility`, `FormEntryMode`, `SportID`, `MetricBasis`, `MetricAggregation`, `MetricPeriod` (C-109) | 01 | 02 `Substrate` |
| `Model/Defs/Goal.swift`, `TrackerDefs.swift`, `Connection.swift`, `SchemaDefs.swift`, `Milestone.swift`, `EntryDefs.swift` | shared def lenses (`TrackerDefs` + `RouteSettings`, `EntryDefs` + `RouteValue`) | 01 | |
| `Model/Defs/Metric.swift` | `MetricDef` (`#metric`: number, time, dataset) | 01 | — |
| `Model/Defs/HealthLink.swift` | `HealthLink` (+ `publishFrom`, 25 §9.3; `categoryMap: [HealthCategoryMap]?`), `HealthLinkDirection`, `HealthAggregation` (seven cases, `count` and `any` included), `HealthCategoryMap` (20 §10's `#healthCategory`) | 20 | 20 §10 proposal |
| `Model/Records/TrackerValue.swift` | `TrackerValue` (+ `health: HealthLink?`) | 01 | |
| `Model/Records/EntryValue.swift`, `SocialRecords.swift`, `ReportRecords.swift`, `Singletons.swift`, `Checkins.swift` | record lenses | 01 | |
| `Model/Records/PartRecords.swift` | `EntryPartValue`, `FolderPartValue` (the private parts, P8.3, P8.4) | 01 | — |
| `Model/Kinds.swift` | `kinds.js`: `SubstrateMeta`, `PresetTile`, `Kinds` | 01 | 05 lists it too (reader only) |
| `Model/Spaces.swift` | `SpaceType` (its `collections`: the personal space's ten, `entryPart` and `folderPart` among them, P8.3, P8.4; C-112), `SpacePolicy` (`personal`, `member`, `managed`), `SpacePublished`, `SpaceCopy` (its `beta`), `policyLabel` (C-290) | 01 | |
| `Model/Features.swift` | `FeatureFlags` (+ `healthCopying = true`, the App Review fallback of 25 §10.2) | 01 | |
| `Model/AppInfo.swift` | `AppInfo` (`name`, `shortName`, `tagline`, `description`: `src/constants/app.js`, I-2) | 01 | added 2026-11-22 |
| `Model/RecordOrder.swift` | `byEntryTime`, `byOccurrence`, `byNewest`, `Array.stableSorted(by:)` | 01 | 03 `TrackerSort` in `TrackerService.swift` |
| `Model/RecordBuilders.swift` | `RecordBuilders` (record shapes, `stripLinkedDone`, `toggledMilestones`, `projectPercent`) | 01 | 03 free `stripLinkedDone`/`projectPercent` |
| `Model/Schemes.swift` | `ColorSchemeDef`, `ColorSchemes` | 04 | |
| `Model/GamePresets.swift` | `GameTemplate`, `GamePresets` | 04 | |
| `Model/OnboardingPresets.swift` | `OnboardingPreset`, `Persona`, `OnboardingPresets` | 05 | |
| `Model/AreaTemplates.swift` | `AreaTemplate`, `AreaTemplates` (`constants/areaTemplates.js`) | 08 | — |

**Util/Core/** (A6)

| Canonical path | Contents | Owner | Proposed as |
|---|---|---|---|
| `Util/Core/JSCalendar.swift` | `JSCalendar`, `JSDateParts` | 04 | |
| `Util/Core/JSDate.swift` | `LocalDay`, `ISOTime` (+ `string(ms:)`, C-115), `JSDate` (+ `Forms { model, gpx }`, `parseMs(_:cal:forms:)`; C-115, C-116) | 01 | 01 `Util/LocalDay.swift`; 02 `Util/ISOTime.swift`; 20 `LocalDay` |
| `Util/Core/JSNumber.swift` | `jsRound`, `jsNumberString`, `jsToFixed` | 01 | 01 `Util/JSNumber.swift` |
| `Util/Core/JSCoercion.swift` | `jsTruthy`, `jsNumber`, `jsNumber(string:)` (C-182), `jsString` | 01 | 01 `Model/JSON/JSONCoercion.swift`; 06 `JSText.string` |
| `Util/Core/TypedNumber.swift` | `typedNumber(_:locale:places:)`, `TypedNumber` (§3.10; C-266, C-272) | 04 | 01 `JSCoercion.swift`'s `typedNumber` |
| `Util/Core/JSText.swift` | `JSText` | 06 | 01 `Util/JSString.swift`; 02/03 `jsTrim`; 05 `Drafts.clampText` |
| `Util/Core/JSCollation.swift` | `jsLocaleCompare` | 01 | 01 `Util/JSCollation.swift`; 03 `compare(_:locale:)` |
| `Util/Core/FormURLEncoding.swift` | `URIComponent`, `FormURLEncoding` | 06 | 03 `Net/JSEncoding.swift`; 11 `jsURIComponent` |
| `Util/Core/JSFormat.swift` | `JSFormat` | 04 | 05 "Format" |
| `Util/Core/JSLocaleNumber.swift` | `JSLocaleNumber` | 06 | |
| `Util/Core/DateWords.swift` | `DateTemplate`, `DateWords` | 04 | |
| `Util/Core/DayValue.swift` | `DayValue`, `EntryRef.dayValue` | 04 | 20 `DayValue` (→ `HealthDayValue`) |
| `Util/Core/LogSink.swift` | `LogSink`, `LogLevel` | 00 | — |

**Util/** (pure models)

| Canonical path | Contents | Owner | Proposed as |
|---|---|---|---|
| `Util/Scale.swift` | `Scale`, `toStored`, `fromStored` | 01 | |
| `Util/SHA256.swift`, `Util/Base32.swift`, `Util/TID.swift` | hashing, base32, `TID` (+ `TID.from(micros:clockId:)`, C-114), `TIDGenerator`, `generateTid`, `tidFrom` | 01 | |
| `Util/RecordKeys.swift` | `deterministicEntryRkey`, `deterministicRkey`, follow/like/block/participant rkeys, `occurrenceRkey(checkinId:date:n:)`, `isValidCheckinId` | 01 | 04 `CheckinModel.occurrenceRkey/isValidCheckinId`; 03 `ReminderMath.occurrenceRkey` |
| `Util/AtURI.swift` | `buildAtUri`, `collectionOfPublicUri` | 01 | 03 `TrackerCollections.swift` |
| `Util/SpaceURI.swift` | `SpaceURI`, `ParsedSpaceURI` (URI functions only) | 01 | |
| `Util/Labels.swift` | `TrackerLabel` (a struct since C-285: a named id or a hex), `TrackerLabels` | 04 | 10 `TrackerKit/Labels/TrackerLabel.swift` |
| `DesignTokens/CustomColor.swift` | `CustomColor` (`normalizeHex`, `isCustomColor`, `roles(_:)`, `contrast`, `tintShows`), `CustomColorRoles`: web `customColor.js`, a hex's label roles (D-37) | 04 §2.13.1, 10 §3.3.1 | |
| `Util/Trackers/TrackerPickers.swift` | `EmojiPickerWords`, `EmojiPick`, `ColourPickerWords`, `ColourPick`, `DetailsMark`: the two pickers' words and state, web `utils/pickers.js` and the sheets' own rules (D-37, C-289) | 12 §10.4 | |
| `Util/Dates.swift` | `Dates`, `WeekWindow`, `WeekColumn`, `DayBlock` | 04 | |
| `Util/Duration.swift` | `DurationText` | 04 | 05 "Duration" |
| `Util/NumMath.swift` | `NumMath` | 04 | |
| `Util/Metrics.swift` | `Metrics` (`init(cal:)`; `metrics.js`), `PeriodTally`, `PeriodState`, `PeriodProgress`, `ForgivingStreak` (built, K2.2 wave 1; a streak target under 1, C-238) | 04 | |
| `Util/Readings.swift` | `Readings`, `ProjectContext`, … | 04 | |
| `Util/Pace.swift` | `Pace` (`init(cal:)`; `pace.js`: `daysBetween(_:_:)`, `projectPace(startDate:targetDate:actualPct:today:)` over `Date?`s the caller parsed), `ProjectPaceResult` (built, K2.2 wave 3) | 04 | 12 `Pace.swift` |
| `Util/Completions.swift` | `Completions`, `CompletionSnapshot` | 04 | |
| `Util/Dataset.swift` | `DatasetSchema`, draft rows | 04 | 12 `Datasets/Dataset.swift` |
| `Util/Journal.swift` | `Journal`, `JournalItem`, `JournalDay`, `JournalPage` | 04 | 12 `Lists/Journal.swift` |
| `Util/Measure/Units.swift` | `extension UnitSystem`, `extension MeasureDimension`, `extension MeasureUnit` (01 declares the three, C-157), `SportUnits`, `RecognisedUnit`, `UnitsViewer`, `Units` (`units.js`) | 07 | — |
| `Util/Measure/Measure.swift` | `Measure`, `FigureHolder`, `FieldRef`, `FigureOpts`, `extension Units` (`units.js`' measure and display half) | 07 | — |
| `Util/Measure/Figures.swift`, `FigureHelpers.swift`, `MeasureRecord.swift` | `Figures`; `FigureHelpers`, `MeasuredChange`, `FigureSeed`, `FigureItemFields`; `MeasureRecord` (`figures.js`, `figureHelpers.js`, `measureRecord.js`) | 07 | — |
| `Util/Measure/TrackerMetrics.swift` | `TrackerMetrics`, `MetricKind`, `MetricProblemCode`, `MetricProblem`, `MetricWindow`, `LiveSession`, `MetricBar`, `DerivedMetric`, `MetricBasisOption`, `MetricTargetSpec`, `MetricGoal`, `MetricChoice` (`trackerMetrics.js`; a metric is 01's `MetricDef`) | 07 | — |
| `Util/Measure/MetricForm.swift` | `MetricForm`, `MetricTargetDirection`, `MetricTargetRow`, `AddedMetric`, `RemovedMetric`, `MetricRemoval`, `MetricChange` (`metricForm.js`) | 07 | — |
| `Util/Privacy/FieldPrivacy.swift` | `FieldPrivacy`, `ColumnRef`, `RollupRef`, `VisibilityChoice` (a column's), `RowSplit`, `RouteDropped`, `Resplit`, `PartAction`, `PartRouteChoice`, `UnjoinedRow`, `Reading`, `ReadingInput`, `ChallengeCountProblem` (`fieldPrivacy.js`) | 08 | — |
| `Util/Privacy/RowLocks.swift` | `RowLocks` (`rowLocks.js`) | 08 | — |
| `Util/Privacy/PrivateInputs.swift` | `PartsState`, `PartsHold`, `InputLock`, `InputLocks`, `PrivateInputs` (`usePrivateInputLocks.js`' pure half; the observing half is 02's selectors, C-170) | 08 | 02 `PartsState`, `PartsHold` in StoreTypes |
| `Util/Workouts/Workout.swift` | `WorkoutKey`, `WorkoutFigureKind`, `WorkoutSubject`, `Workout` (with `Sport`, `PaceDistance`, `PerSystem`, `KnownField`, `RowReading`, `ReadingOther`, `Bests`, `Longest`, `Fastest`) (`workout.js`) | 09 | 05 `Util/Workout/Workout.swift` |
| `Util/Workouts/WorkoutRoute.swift` | `GeoPoint`, `RouteTimed`, `RouteBounds`, `RouteProjection`, `ImportTimes`, `WorkoutRoute` (`route.js`; a stored route is 01's `RouteValue`) | 09 | 02, 12 `Route.*` |
| `Util/Workouts/GpxReader.swift`, `FitDecoder.swift` | `GpxReader`; `FitDecoder`, `FitFileId`, `FitActivity`, `FitLap` (`routeParse.js`' GPX and FIT halves) | 09 | — |
| `Util/Workouts/WorkoutFile.swift` | `FileProblem`, `WorkoutFileFormat`, `SourceValue`, `TrackPoint`, `WorkoutTotals`, `ParsedWorkout`, `ParsedWorkoutFile`, `CadenceUnit`, `WorkoutSummary`, `ImportProblem`, `WorkoutPreview`, `WorkoutFileInput`, `WorkoutFile` (the rest of `routeParse.js`; the worker's `previewFile`) | 09 | — |
| `Util/Workouts/WorkoutImport.swift`, `WorkoutImportState.swift` | `ImportAlready`, `ImportCandidate`, `ImportCandidates`, `ImportPrivacyNote`, `ImportRowShape`, `WorkoutImport` (`workoutImport.js`; `rowShape` and `rowIsWorkout` public, C-185); `WorkoutImportState` (`useWorkoutImport.js`' state and rules) | 09 | 12 `WorkoutImportModel` (the app half is `WorkoutImportViewModel`, §4.3) |
| `Util/AppVersion.swift` | `AppVersion` | 03 | |
| `Util/Analytics/Analytics.swift` | `Analytics` (`init(cal:words:)`; `analytics.js` but the rollup engine), `SeriesPoint`, `Bucket`, `BucketPeriod`, `BucketAggregation`, `CalendarCell`, `ChoiceShare`, `CategoryTime`, `DaySession`, `SessionConflict` (+ `Stop`) (built, K2.2 wave 1) | 04 | 02 `SessionConflict` |
| `Util/Analytics/Rollup.swift` | public `RollupAST`, `RollupParseError`, `Rollup` (`maxDepth`, `tooDeepMessage`, `parse`, `eval`, `vars`; pitfall 80); internal `RollupParser`, `RollupToken` (built, K2.2 wave 1) | 04 | 12 `Datasets/Rollup.swift` |
| `Util/Analytics/GameAnalytics.swift` | `GameAnalytics`, `MatchSide`, `HeadToHeadRow`, `ResultShare` (built, K2.2 wave 1) | 04 | |
| `Util/Goals/GoalEngine.swift` | `GoalStatus`, `GoalSeries` (+ `Day`), `GoalEngine` (`init(cal:viewer:)`; `goals.js`: `deriveGoalStatus(_:entries:now:)`, `countFromDay(_:agg:tracker:)`, `goalSeriesDays(_:entries:)` and `goalSeriesDays(_:entries:goal:)`, P9.2) (§3.16; built, K2.2 wave 3) | 04 | 05 "Goals" |
| `Util/Goals/GoalText.swift` | `GoalText` (`init(cal:locale:words:viewer:)`; `goalText.js`: `goalSpan`, `goalLine`, `goalClause`, `specLine`, `goalWords`; static `inputWords`, `countNouns`, `countText(_:_:locale:)`, `runOut(_:now:cal:)`, `readTarget`, `goalScaleOf` (an `Int`), `goalUnit(_:_:viewer:)`; internal `jsLowerCase`, pitfall 81) (built, K2.2 wave 3) | 04 | |
| `Util/Goals/GoalForm.swift` | `GoalFormModel` (`init(cal:locale:viewer:)`; `goalForm.js`, with `goalUnit(_:_:)`, a stepper's unit beside its number: `checkpointIssues` returns `[GoalPace.CheckpointIssue]`, and `nextCheckpoint` steps by V8's `10 ** -p`, pitfall 60), `GoalContext`, `GoalBinding`, `GoalBindingOption`, `RatingBounds`, `GoalFormDraft`, `CheckpointRow`, `ReachKept`, `GoalKindWords`, each with a public memberwise `init` (built, K2.2 wave 3) | 04 | 12 `Forms/GoalForm.swift` |
| `Util/Goals/GoalPace.swift` | `GoalPace` (pace toward a goal: `maxCheckpoints`, `goalFigureKeys`; the structs `Plan`, `PlanEnd`, `PlanPoint`, `PaceAlong`, `PlanCheckpoint`, `CheckpointProbe`, `CheckpointIssue`, `PaceRow` and `CheckpointWords`, each with a public memberwise `init`, and the enums `PlanPace`, `PaceState` and `CheckpointState`; `goalPace.js`, P9.2, P9.3, D-30; a day key it can't read, C-237), `GoalFigureFormatter` (§3.16) (built, K2.2 wave 3) | 04 | added 2026-12-17 (web `7ad3c23`) |
| `Util/Goals/GoalFormState.swift` | `GoalFormState` (useGoalForm reducer; + the plan's helpers `timeHours`, `planLook`, `currentFigure`, `checkpointNameExample`, 12 §10.6; + the Goal section's stepper helpers that 04 §2.9 leaves to 12, `fmt(_:)`, `nudges(step:unit:)`, `measuredStepper(_:)` (the three also read by the Metrics editor), `startGoal(_:_:)`, `startOn`, `readsAs` and `movingHours` (`MOVING_HOURS`), 12 §13) | 12 | 12 §13 |
| `Util/Leveling/Leveling.swift`, `LevelText.swift` | leveling, `LevelWords` | 04 | |
| `Util/Reached.swift` | `Reached` (`reached.js`, web P21.3) | 04 §2.22 | |
| `Util/Time/ClockMemory.swift` | `ClockMemory`, `Clocks` (incl. `armedClockTracker`) | 04 | 12 `Time/Clock.swift`, `LastClockStore`, `ArmedClock` |
| `Util/Time/TimeTracking.swift`, `TimeEntry.swift` | time tracking, time entry form | 04 | 12 `Time/TimeTracking.swift` |
| `Util/Time/ClockWords.swift` | `ClockWords.stopped/startedOver` (clock toast words) | 12 | 12 §13 |
| `Util/Time/CategoryListEditor.swift` | `CategoryListEditor` | 12 | |
| `Util/Project/Project.swift`, `ProjectSteps.swift` | projects, steps | 04 | 12 `Projects/*` |
| `Util/Project/ProjectStepsEditor.swift` | `ProjectStepsEditor` | 12 | |
| `Util/Games/Cricket.swift`, `Game.swift`, `GameScorecard.swift` | games | 04 | 12 `Games/*` |
| `Util/Games/CricketTurn.swift`, `GameMatchState.swift` | `CricketTurn`, `GameMatchState` | 12 | 12 `Games/CricketTurn.swift` |
| `Util/Checkin/CheckinModel.swift`, `CheckinQueue.swift`, `CheckinStreak.swift`, `CheckinFlow.swift`, `CheckinFlowMerge.swift`, `CheckinSetup.swift`, `Reminders.swift` | the check-in model | 04 | 11 §16 (usage map) |
| `Util/Checkin/LocalReminderPlanner.swift` | `LocalReminderPlanner`, `PlannedReminder` (built on `CheckinModel`) | 03 | 03 `Util/Reminders/LocalReminderPlanner.swift` |
| `Util/Checkin/NextCheckin.swift` | `NextCheckin.summary` | 11 | |
| `Util/Checkin/CheckinFlowEngine.swift` | `CheckinFlowEngine`, `CheckinFlowEffects`, `UndoPlan` (§3.14) | 11 | |
| `Util/Checkin/CheckinSetupState.swift` | useCheckinSetup status logic | 11 | 11 `CheckinSetupDraft` |
| `Util/Trackers/BoardGroups.swift`, `BoardTiles.swift`, `TrackerPage.swift`, `TrackerPageLog.swift`, `TrackerGlyph.swift`, `OneTap.swift`, `Kept.swift`, `EntryActions.swift`, `EntryGuardrails.swift`, `QuickLog.swift`, `FolderMembers.swift`, `PresetShape.swift` | trackers' pure models | 05 | 12 `Trackers/*` |
| `Util/Trackers/OwnRecords.swift` | `OwnRecordsState`, `OwnRecords.ownRecordsState(_:online:)` (`utils/ownRecords.js`); `TrackerPage.swift` also gains `LoadFacts`, `MissingState`, `RemoteReadFailure`, `missingState(_:online:)`, `remoteReadFailure(_:)` | 05 | added 2026-11-22 |
| `Util/Trackers/LoadNotice.swift` | `LoadNotice.make(_ facts: LoadFacts, total:online:stale:)`, the Trackers list's load line | 12 | added 2026-11-22 |
| `Util/Trackers/TrackersViewState.swift`, `PhotoViewerState.swift` | value-type screen state | 12 | 12 `Screens/Trackers/TrackersViewState.swift` (@Observable) |
| `Util/Trackers/NewAreaDraft.swift`, `AreaEdit.swift` | New area's state and make plan; `useArea`'s pure half (the order, add, remove with Undo's index, move, the names, the delete words) | 12 | 12 `FolderSheetDraft.swift` (removed) |
| `Util/Trackers/LineBreaks.swift`, `SettingsWords.swift` | `keepUnit`, `keepParts` (C-201); the settings and New tracker copy helpers the web keeps in screen files (C-204) (both proposed by 12) | 12 | — |
| `Util/Trackers/Areas.swift` | `Areas`, `AreaWords`, `AreaMember`, `AreaMemberKind`, `AreaMembers`, `MembersSplit`, `AreaPartGate`, `AreaTemplateRow`, `TemplateSeedItem`, `FirstRunArea` (`utils/areas.js`) | 08 | — |
| `Util/Trackers/Library.swift`, `LibraryBooks.swift`, `LibraryFilms.swift` | one `enum Library` split by books and films (`utils/library.js`, P10, D-31): `LibraryID`, `LibraryWords`, `LibraryInfo`, `LibraryRecord`, `LibraryOp`, `LibraryHero`, `LibraryTile` and the five foreign NSIDs (Bookhive's and Popfeed's, never `TrackerCollection`'s); `BookStatus`, `CatalogBook`, `BookForm`, `ReadingProgress`, `BookRow`, `BookShelf`; `FilmWork`, `WorkIDs`, `FilmListKind`, `FilmStatus`, `FilmForm`, `FilmDiaryRow`, `FilmMonth`, `FilmDiary`, `WatchlistRow`, `FilmState` (14 §3.1 to §3.6) | 14 | added 2026-12-17 (web `7ad3c23`) |
| `Util/Trackers/CatalogSearchState.swift`, `LibrarySheetState.swift` | `CatalogSearchStatus`, `CatalogSearchState<Hit>` (`useCatalogSearch`); `LibrarySheetState`, `LibrarySheetRoute`, `BookSave`, `LibraryPartsWords` (`useLibrarySheet`'s pure half; a film's day choice is 05's `DayChoice`) (14 §3.7, §3.10) | 14 | — |
| `Util/Forms/TrackerDraft.swift`, `TrackerForm.swift`, `TrackerSettings.swift`, `Spec.swift` | forms | 05 | 12 `Forms/*` |
| `Util/Forms/TrackerSettingsDraft.swift`, `CreateTrackerState.swift` | settings and create reducers | 12 | |
| `Util/Home/HomeModel.swift`, `HomeLetGo.swift` | Home | 05 | |
| `Util/Boards/ChartModels.swift` | `ChartModels` namespace, `WidgetModel`, chart enums | 05 | 05/12 `Boards/Charts.swift` (`Charts`) |
| `Util/Boards/Dashboard.swift` | `Dashboard` namespace, `ChartDraft`, `WidgetTile` | 05 | 12 `Boards/Dashboard.swift` |
| `Util/Boards/ChartSheetState.swift` | `ChartSheetState` | 12 | 12 `ChartDraft` state machine |
| `Util/Connections/Connections.swift` | `Connections` (+ `logsItself(_:device:)`, C-8, C-214), `KnownSource`, `SamplePath`, `SyntheticEntry` | 05 | 05 `Util/Connections/Connection.swift` (renamed: `Model/Defs/Connection.swift` exists in this target); 12 `Connections/*` |
| `Util/Connections/ConnectionForm.swift` | `ConnectionForm` | 05 | |
| `Util/Connections/ConnectionEditorState.swift`, `ConnectionFormState.swift` | editor and form state | 12 | |
| `Util/Export/ExportData.swift` | `ExportData`, `ExportFile` | 05 | 12 `Export/ExportData.swift` |
| `Util/Emoji/EmojiSearch.swift`, `EmojiCatalog.swift` | emoji | 05 | 12 `Emoji/EmojiSearch.swift` |
| `Util/FirstRun/FirstRun.swift`, `FirstRunIdeas.swift`, `FirstRunProfile.swift`, `Onboarding.swift` | first run | 05 | |
| `Util/Landing/Landing.swift` | `LandingSample`, `LandingModel` | 05 | |
| `Util/You/YouSettings.swift`, `YouNotifications.swift` | You | 05 | |
| `Util/You/SettingsRows.swift` | `SettingsRows.rows(...)` (+ the `appleHealth` row, which takes the Health link count, 25 §3.4; the `support` row's visibility is `SupportSheetModel.rowShown`, 24 §8.1) | 13 | 13 TrackerKit `SettingsRowsModel` |
| `Util/Agent/AgentInstructions.swift` | `AgentInstructions` | 05 | |
| `Util/Platform/HapticIntent.swift` | `HapticIntent`, `HapticsGate` | 05 | 02 `HapticKind` |
| `Util/Social/Feed/FeedItem.swift`, `FriendsFeed.swift`, `FriendsOccurrences.swift` | feed | 06 | 03 `FeedItem` placeholder in `FeedService.swift` |
| `Util/Social/Friends/FriendsProfile.swift`, `FriendsGroups.swift`, `FriendsBluesky.swift` | friends | 06 | |
| `Util/Social/Challenges/Challenge.swift`, `ChallengeEdit.swift`, `ChallengeReadings.swift` | challenges | 06 | 13 `ChallengeView` |
| `Util/Social/Challenges/ChallengeBoards.swift` | `ChallengeStandings`, `ChallengePeople`, `ChallengeDiscovery`, `GroupBoard` | 13 | 13 §20 board readers |
| `Util/Social/Groups/Groups.swift`, `GroupsJoin.swift`, `GroupsDraft.swift`, `GroupsNotes.swift` | groups | 06 | |
| `Util/Social/AtGroups/`: `AtGroups.swift`, `AtGroupNames.swift`, `AtGroupRoster.swift`, `AtGroupRecords.swift`, `AtGroupPolicy.swift`, `AtGroupAbilities.swift`, `AtGroupRoles.swift`, `AtGroupJoining.swift`, `AtGroupNotices.swift`, `AtGroupWords.swift`, `AtGroupsList.swift`, `AtGroupPage.swift`, `AtGroupAdmin.swift`, `NewAtGroupState.swift` | Atmosphere Groups (`utils/atgroups.js`, `constants/groups.js`; C-292): `AtGroups`, `AtGrp`, `AtGroupCopy`; a group's `AtGroupProfile`, `AtGroupRoster`, `AtGroupPolicy`, `AtGroupAbilities`; its page's and sheets' words and drafts (13 §6.10); New group's `NewAtGroupState` (13 §6.7) | 06, 13 | |
| `Util/Social/BskyGraph.swift` | `BskyGraph` (`utils/bskyGraph.js`, D-36, C-284): what of Bluesky counts, whom that makes followed and blocked, the words | 27 | |
| `Util/Social/Spaces/SpacesView.swift`, `SpacesCreate.swift` | spaces | 06 | 12 `Spaces/SpacesView.swift` |
| `Util/Social/Engagement.swift` | `extension Engagement` (gate), `LikeCount` | 06 | 12 `Social/Engagement.swift`; 13 `Engagement` namespace |
| `Util/Social/Moderation.swift` | `Moderation`, `ReportType`, `ReportTarget`, `ReportSubject`, `ReportFailure`, `PersonRef` | 06 | 12 `Moderation/Moderation.swift`; 13 `PersonWords` |
| `Util/Social/Notifications.swift` | `Notifications` | 06 | |
| `Util/Social/EffectiveProfile.swift` | `EffectiveProfile` | 06 | 13 `Profile.effective` |
| `Util/Social/Referrals.swift` | `Referrals`, `InvitesModel` | 06 | |
| `Util/Social/AppViewState.swift` | `AppViewState` | 06 | 06 inside `Referrals.swift`; 13 `AppViewTrust.state` |
| `Util/Social/ThreadGate.swift`, `BlockSet.swift`, `ActorSearch.swift` | 13 §20 pure logic (13 §20's `SupportStatus` is `SupportModel`, 24 §6.7: no file of its own) | 13 | |
| `Util/Social/SupportPlans.swift`, `AppStoreSubscription.swift`, `SupportSheetModel.swift`, `SupportWords.swift` | `SupportPlan`, `SupportPlans`; `AppStoreSubscription`, `AppStoreReading`, `SupportOffer`, `SupportOffersReading`, `SupportActivity`, `SupportTokenReading`; `SupportServerReading`, `SupportInputs`, `SupportSheetState`, `SupportAction`, `SupportSheetContent`, `SupportSheetModel` (the pure merge, `isMine`); `SupportWords` (every iOS support string) | 24 | 24 §6.1–§6.5 |
| `Util/Social/Share/RichText.swift`, `ShareText.swift`, `ShareCompose.swift`, `ShareBoard.swift`, `ShareLog.swift`, `ShareTriggers.swift`, `OG.swift` | sharing, `AppLinks`, `OGKind` | 06 | 12 `Boards/ShareBoard.swift`, `Sharing/*`; 13 `AppLinks.buildAppLink` |
| `Util/Routing/Permalinks.swift` | `Permalinks`, `RecordRoute`, `SplitURI` | 06 | |
| `Util/Routing/Paths.swift` | `Place`, `TrackerSuffix`, `TrackerSettingsSection`, `NewTrackerStep`, `Paths`, `RouteParser`, `LegalPage` (+ `PublicPage.legal`, `areasPath`, the `.area` record target) | 11 | 12 `FlowRoute.newTracker(step: FormStep)` with `.all` |
| `Util/Routing/PageTransition.swift` | `PageTransitionKind`, `NavAction`, `kind`, `sameScreen` (`app/pageTransition.js`; C-101) | 11 | added 2026-11-22 |
| `Util/Shell/GatePhase.swift`, `LaunchAhead.swift` (C-332), `SyncWords.swift`, `OverlayQueue.swift`, `StateToastRule.swift`, `KeyboardRules.swift`, `Theme.swift`, `LevelClaim.swift` | shell logic (`OverlayQueue` + `.import`, `.accounts`, `.library`; `needsAccount` all six kinds, §3.14) | 11 | 11 §16 |
| `Util/Auth/AuthWords.swift`, `PDSHosts.swift` | auth copy, PDS hosts | 11 | |
| `Util/Auth/SignInIdentity.swift` | `SignInIdentity` and the sign-in lookup's rules and words (`utils/signInIdentity.js`, P9.1) | 11 | — |
| `Util/Auth/AccountList.swift` | `AccountEntry`, `DeviceAccount`, `AccountList` (`utils/accounts.js`, its words included; P9.1, C-196) | 03 | 11 §16 (usage) |
| `Util/Health/HealthMetric.swift` | `HealthMetric` ids, default aggregation and direction rules (no HealthKit), `isWritable` (non-empty share types, for `HealthPolicy.maySave`), `HealthMapping` (20 §9's table as data: substrate, input, aggregation, unit choices and scale per preset; new, 25 §11.2) | 20 | 20 §4 (split, C-8) |
| `Util/Health/HealthSyncID.swift`, `Intervals.swift`, `MoodMapping.swift`, `HealthDayValue.swift` | pure Health logic | 20 | 20 `DayValue` |
| `Util/Health/HealthWorkouts.swift`, `HealthWorkoutLedger.swift` | `HealthWorkout`, `HealthWorkoutSkip`, `HealthWorkoutCopy`, `HealthWorkoutPlan`, `HealthWorkouts` (`sourceID`, `rkey`, `copySummary`, `reader`, `needsRoute`, `plan`; C-208); `HealthWorkoutLedger` and its `Entry` | 20 | — |
| `Util/Health/HealthPast.swift`, `HealthPast+Workouts.swift` | `HealthHistory`, `HealthPastChoice`, `HealthPastRange`, `HealthPastCard`, `HealthPastWorkout`, `HealthPastStep`, `HealthPastStanding`, `HealthPastCopies`, `HealthPast` (26 §3: the window, the slices, the consent's past, what is copied next; the list's rows and ticks, `pairs`, `maybeGone`) | 26 | — |
| `Util/Health/HealthSource.swift` | `HealthSource` protocol (§3.17; + `workouts(sport:since:until:cal:)`, `route(of:visibility:)`, `events(…until:)`, `firstDay(metric:sport:cal:)`) | 20 | 20 §11 "put HealthSync behind a small protocol" |
| `Util/Health/HealthPolicy.swift` | `HealthTier`, `HealthFlags`, `HealthPresetGroup`, `HealthPreset`, `HealthPolicy`, `HealthPresets` | 25 | 25 §9.4 |
| `Util/Health/HealthConsent.swift` | `HealthWhere`, `HealthRepo`, `ConsentOrigin`, `HealthChoice`, `CopyConsent`, `HealthReceipt`, `HealthDeviceEntry`, `HealthDeviceState` (+ `hasLinks(did:)`) | 25 | 25 §9.4 |
| `Util/Health/HealthCopyScope.swift` | `HealthCopyRoute`, `HealthCopyScope`, `HealthWorkoutReads` (a workout copy's scope, C-230, C-235) | 25 | — |
| `Util/Health/HealthGate.swift` | `HealthLinkSource`, `DeviceWord`, `HealthRequestStatus`, `HealthSaveStatus`, `HealthTrackerFacts`, `HealthDeviceFacts`, `HoldReason`, `PublishMode`, `ReadDecision`, `SaveDecision`, `PublishDecision`, `FiguresWhere`, `SavingState`, `HealthLinkSummary`, `HealthActiveLink`, `HealthOffer` (`noOffer`, not `none`), `HealthLinkState`, `HealthGate` | 25 | 25 §9.4 |
| `Util/Health/HealthAccess.swift` | `HealthAccess` protocol (§3.17) | 25 | 25 §9.4 |
| `Util/Health/HealthLinkFlow.swift` | `HealthLinkFlow`, `HealthFlowEvent`, `HealthSystemResult`, `HealthOutcome`, `HealthApply`, `HealthFlowEffect` | 25 | 25 §9.4 |
| `Util/Health/HealthJoinConsent.swift`, `HealthReview.swift`, `HealthWords.swift` | `CheckboxWords`, `HealthJoinConsent`; `HealthReview`; `HealthWords` (every string of 25; 26's in `HealthWords+Past.swift`) | 25 | 25 §9.4 |

**DesignTokens/** (owner 10)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `DesignTokens/RGBA.swift`, `ThemedColor.swift` | `RGBA` (`init(_: UInt32, a:)`, `init?(hex:)`, `over(top:bottom:)`, `over(_:)`, `mix(_:_:fraction:)`, `rounded()`, `hexString`, `isOpaque`); `ThemedColor`, `ThemedColor.Theme` (built, K1.4) | 10 `ios/Packages/TrackerKit/Sources/TrackerKit/DesignTokens/*` |
| `DesignTokens/NeutralTokens.swift`, `LabelTokens.swift` | generated by `ios/Tools/export-tokens.mjs`: `NeutralTokens` (61 tokens, `byCSSName`, the four shadow colours); `LabelRole`, `LabelColors`, `LabelTokens.colors(_:)`, `color(_:_:)`, `ringWidth(_:)` (built, K1.4) | same |
| `DesignTokens/Contrast.swift` | `Contrast` (`ratio(_:_:)`, `color(_:theme:label:)`, `color(stack:theme:label:)`, `composite`), `LabelComposite`, `ContrastPair`, `ContrastCheck`, `ContrastPairs` (`all`, `iosOnly`, `decorative`, `evaluate`, `checks`) (built, K1.4) | same |
| `DesignTokens/DesignMetrics.swift` | radii, space, sizes, durations (+ `donePopScale`, `donePopPeak`, `stripRise`, `toastSink`; `fadeEdge` 24, `fadeFoot` 32, the scroll edges) | same |
| `DesignTokens/ChartGeometry.swift` | MiniBars/MiniLine/TrendLine/Ring geometry, `MonthGridModel`, `HBarModel`, `ProgressSegments`, `BoardColumns`, `DayBoxesCounts`, `RouteLineLayout`, `AmountFit`, `ProgressBarGeometry` (a bar's fill and the pace's mark) | same |
| `DesignTokens/A11yText.swift` | composed text (`initials(of:)` = Avatar's `initialsOf`, `formatElapsed`, `spokenDuration`, badge, MonthGrid words …); `TrackerRowDetails` (05's `metricLines` returns it, C-193), `detailLineText`, `trackerRowSpokenName`, `starText(_:)` (`Double?` and `Int?`, P10) | same |
| `DesignTokens/StepValue.swift` | `StepValue` (decimals, JS rounding, `typed(_:locale:places:)`, `round(_:toStep:decimals:min:max:)`, `stepText`); `StarSteps`, `StarKey`, `StarChange`, `StarFill` (`StarRating`'s half stars, P10) | 10 §13 (no file named) |
| `DesignTokens/ScrollEdgeState.swift` | `ScrollEdgeState` (`box`, `footHidden`, `footOver`, `slack`, `none`: the scroll edges' rules over measured geometry, `ui/scrollEdges.js`, 10 §6.5) | 10, added 2026-12-17 (web `7ad3c23`) |

**Store/** (owner 02 unless noted)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `Store/Core/StoreTypes.swift` | `LoadStatus`, `SingletonSlice`, `RunningClock`, `PendingReferrer`, result structs, `OkResult`, `StoreRefusal` (+ `privateLeak`, `unsavedPrivate`, C-121), `SpaceBundle` (+ `parts`, `folderParts`, C-131), `ReferralReason`, `CounterOp`, `MilestoneStatus`, `ProjectPercent`, `AreaPartsState`, `AreaWriteResult`, `AreaDeletion`, `AreaSeedResult`, `RouteWriteState`, `ImportWorkout` (+ `backfill`, C-211), `ImportSkip`, `ImportSkipReason`, `ImportRoutes`, `ImportResult` (no `PartsState` or `PartsHold`: 08's `PrivateInputs.swift`) | 01 `RunningClock`; 02 `RecordPatch`, `PatchValue`, `SessionConflict`, `ToastKind`, `HapticKind` (moved out) |
| `Store/Core/StoreEnvironment.swift` | `StoreClock`, `SystemStoreClock`, `FixedStoreClock`, `IDSource`, `ConnectivityProvider`, `StoreServices`, `StoreFiles` | |
| `Store/Core/StoreCollections.swift` | slice maps keyed by `TrackerCollection` | |
| `Store/Core/Resyncs.swift` | `Resyncs`: which resync is out, and what changed meanwhile (C-330) | |
| `Store/Core/SourceCounts.swift` | `SourceCounts`: which connected trackers are being counted, and what was asked of one meanwhile (02 §2.11) | |
| `Store/Outbox/OutboxOp.swift`, `Outbox.swift`, `OutboxLog.swift` | outbox; `OutboxOp.key(did:collection:rkey:space:)`, `OutboxOp.since`, `versions: [PartVersion]?`, `origin` (C-210), `isPastCopy` (C-278: `Outbox.pending(for:)` counts all but those and their parts); `Outbox.removeQueued(where:) throws` beside `delete(key:)` (one `{"del": key}` log line per op; the Health purge on stop, 25 §9.5 step 5); `OutboxLog`'s `{"puts": [...]}` line, one per `add(_ ops:)` | 01 `opKey` |
| `Store/Outbox/WriteLedger.swift` | `WriteLedger` (the session's write bookkeeping: `tagStatus`, `mayHaveLanded`, `ownSince`, `sinceFor`, `stamp`, `refusedPartOp`, `resetForSignOut`) | — |
| `Store/Persistence/StoreSnapshot.swift`, `SnapshotCache.swift`, `KeyValueStore.swift` | persistence (`SnapshotCache` + `json(did:)`, `remove(did:)`) | |
| `Store/Persistence/SharedContainer.swift` | App Group id and URL | 21 §3.3 (owner 21) |
| `Store/Pure/LeakRule.swift` | `LeakRule.canReference/namesSpace/inferSpace/spaceOf/parentURIFields`, refusal strings | 01 `Util/SpaceURI.swift` helpers |
| `Store/Pure/LoadJournal.swift`, `LocalOverlay.swift`, `ClockResolution.swift`, `Retryable.swift`, `MilestoneOps.swift`, `CheckinSetupNormalize.swift`, `GameScoring.swift`, `SpaceMerge.swift` | pure store logic | |
| `Store/Pure/AutoEntryDiff.swift` | `AutoEntryDiff` | 02 `ConnectionDiff.swift`; 20 `reconcile`, `DerivedEntry`, `EntryOp` |
| `Store/Pure/DrainOrder.swift`, `PartVersions.swift`, `PartBackstop.swift` | `DrainOrder.partFollows`, `.order`, `.split` (now, and past copies; C-278); `TagStatus`, `PartVersion`, `PartTarget`, `RefusedPartOutcome`, `PartStart`, `PartVersions`; `isFolderPartRecordFor`, `carriesPrivateValue`, `unsavedPrivateWords`, `unsavedPrivateKeys`, `joinNames` (over 08's `FieldPrivacy`) | — |
| `Store/TrackerStore.swift` and `TrackerStore+Lifecycle` (+ `did`, `changesLeft(limit:)` and `unkeptChanges()` (C-262), `deviceClock(of:)`, `forgetAccountOnDevice(_:)`), `+Load`, `+Drain` (+ `enqueueBatch`, `addStamped`, `decideRefused`), `+Connections` (+ `syncLibraryCount` and `syncConnectedTracker`'s `records:`/`capped:`: a Books or Films count synced from the records 14's store just read, P10), `+AutoShare`, `+Number`, `+Time`, `+List`, `+Dataset`, `+Game`, `+Entries`, `+Projects`, `+Trackers`, `+Folders` (the raw folder path), `+Challenges`, `+Social`, `+Dashboards`, `+Singletons` (+ `setUnits`, `unitsViewer`, `localeChanged`), `+Checkins`, `+Occurrences`, `+Identity`, `+Selectors` | the store | |
| `Store/TrackerStore+Parts.swift`, `+Areas.swift`, `+Import.swift` | the private parts' plumbing (02 §1.20); the area selectors and writers over 08's `Areas` (`setAreaMembers`, `createArea`, `seedArea`, `restoreArea`, `dropFromAreas`, …); `routeWriteState`, `heldEntryRkeys`, `importCell`, `importWorkouts` | — |
| `Store/TrackerStore+Health.swift` | Health-derived entries: always into `HealthOverlay`; to the outbox through `AutoEntryDiff` only for the days `HealthGate.publish` passes, stamped `auto: true`, `backfill` from the decision, `visibility: "unlisted"`; the drain re-check of `auto` puts at flush; the purge of queued puts on stop; the `both`-input save path; consent order (receipt first, then the record patch) (02 file, 20 engine, 25 §9.5 gate) | — |
| `Store/HealthOverlay.swift` | `HealthOverlay` (§3.17; + `removeAll(did:)`, C-216; owner 02 file, 20 behaviour, 25 merge rule) | — |
| `Store/TrackerStore+HealthPast.swift`, `+HealthPastAsked.swift`, `+HealthPicks.swift`, `+HealthRange.swift` | Apple Health's past: the job that reads, copies and sends it, the holds, the pause and *Stop copying earlier days*; what the sheet asks (`healthPast`, `healthPastWorkouts`) and what the section says; ticked workouts brought in and copied; a tracker's first day, and its rows read again when it changed (`healthFollows`) (02 file, 26 behaviour) | — |
| `Store/TrackerStore+HealthWorkouts.swift` | the Health workouts pass: window, routes, `HealthWorkouts.plan`, `HealthGate.publish`, the part space's wait, one `importWorkouts` call, the ledger; C-209's view (02 file, 20 behaviour) | — |
| `Store/HealthWorkoutLedgerStore.swift` | `@MainActor @Observable final class HealthWorkoutLedgerStore` over an injected 25 `HealthDeviceFile` (owner 20) | — |
| `Store/HealthDeviceStore.swift` | `HealthDeviceFile`, `HealthDeviceStore` (§3.16; 02's small-store pattern; reads throw for an unreadable file and hold writes until `reload()`) | 25 §9.2, §9.4 (owner 25) |
| `Store/StoreSignOut.swift` | `StoreSignOut: SignOutCoordinator` (C-47; `init(store:spaces:groups:device:notifications:toasts:compose:celebrations:onboarding:libraries:)`, `enum Leaving { signedOut, switched, forgotten, erased(inUse:) }`, `leaving`/`arrived`/`stillHolds`, `eraseAccountOnDevice(_:inUse:)` (C-258), the `AccountChangeHandler` protocol, `flushPending`, `switchStores(to:)`, `deviceClock(of:)`, `forgetAccountOnDevice(_:)`; C-127, C-129) | 03 names the protocol only |
| `Store/DeletionFlag.swift`, `AccountDeletionModel.swift`, `TrackerStore+Deletion.swift`, `Services/AccountDeletionRunner.swift`, `Util/You/AccountDeletion.swift`, `AccountDeletionWords.swift`, `Util/Auth/AskedAgain.swift` | Delete account (C-258): `DeletionFlags`, `DeletionMarks`, `DeletionFlag`; what the screens press; the store held still and emptied; the runner, an actor for one DID; the model and the shapes; every word; a press that answers only words that were read. Owner 02 the store's, 03 the runner, 13 the rest | `docs/design/account-deletion.md` §14 |
| `Store/IntentInbox.swift` | `IntentInbox`, `InboxRequest` (+ `did`, C-223; `.logNumber(trackerID:stored:)`, C-219), `InboxFile` (§3.17; no `NSFileCoordinator`, no Darwin notifications: both are Apple-only and live in `TrackerIntents/Shared/`) | 21 §3.4 "shared outbox + Darwin notification" |
| `Store/SyncStatus.swift`, `SpaceStore.swift`, `CheckinDeviceStore.swift`, `ShareLedger.swift`, `ToastCenter.swift`, `CelebrationCenter.swift`, `NotificationStore.swift`, `OnboardingState.swift`, `ComposeRequests.swift` | small stores | 10 `DesignSystem/Overlays/ToastCenter.swift`; 11 `SyncState`, `OnboardingStore` |
| `Store/AtGroupStore.swift`, `+Reads.swift`, `+Joining.swift`, `+Running.swift`, `AtGroupEntry.swift` | `AtGroupStore` (`@MainActor @Observable`; `groupStore.js`, C-292) and `AtGroupEntry`, a group as last read (02 §2.23a, §3.8) | |
| `Store/LibraryStore.swift` | `LibraryStatus`, `LibraryEntry`, `LibraryAccount`, `LibraryStoreEnvironment`, `LibraryStore` (`@MainActor @Observable`, §3.16; `libraryStore.js`, read each time, never persisted; owner 14, 14 §3.9) | — |
| `Store/LevelingModel.swift` | `LevelingModel` (port of `useLeveling`; read by 11's `LevelWatcher`, the You and Achievements screens) | 13 §10.2 (owner 13); 11 §2.11 "TrackerKit `LevelingModel`" |
| `Store/ReachedRecorder.swift` | `ReachedRecorder` (`@MainActor`; what a tracker reached, written down for as long as the app runs, C-305) | 02 §2.24 |
| `Store/Social/AppViewTrust.swift`, `SocialCaches.swift` | `@MainActor @Observable` social state | 13 §1.3 (owner 13) |
| `Store/Social/AtGroupsListModel.swift`, `AtGroupPageModel.swift`, `GroupNames.swift` | `AtGroupsListModel`, `AtGroupPageModel` (`@MainActor @Observable`, owner 13); `SpaceStore.groupName`, `AtGroupStore.group(ofSpace:)` | 13 §6.10, §6.2 |
| `Store/TrackerStore+BskyGraph.swift`, `Store/Social/BskyGraphModel.swift` | the lists read from Bluesky and kept (`tracker-bsky-graph-<did>`), the setting's writes; `BskyGraphModel` (`@MainActor @Observable`), the settings sheet's and first run's | 27 |
| `Store/Social/AtGroupDesk.swift`, `AtGroupSheetModels.swift`, `AtGroupRolesModel.swift`, `AtGroupRulesModel.swift`, `AtGroupInvitesModel.swift`, `NewAtGroupModel.swift` | `AtGroupSheetModel`, `AtGroupDesk` and one model for each sheet that runs a group (`AtGroupDetailsModel`, `AtGroupJoinPolicyModel`, `AtGroupVisibilityModel`, `AtGroupListingModel`, `AtGroupTrackingModel`, `AtGroupMemberRolesModel`, `AtGroupRolesModel`, `AtGroupRulesModel`, `AtGroupInvitesModel`, `AtGroupInvitesOutModel`); `NewAtGroupModel` (all `@MainActor @Observable`, owner 13) | 13 §6.10, §6.7 |
| `Store/Social/ChallengeListModel.swift`, `ChallengeBoardModel.swift`, `GroupRowsModel.swift` (+ `GroupBoardModel`), `SupportModel.swift` | `ChallengeListModel`; `ChallengeBoardModel` (shared by Groups rows, Friends cards, the Home rail, `ChallengeStandingIntent` and the widget writer); `GroupRowsModel`, `GroupBoardModel`; `SupportModel` (all `@MainActor @Observable`, owner 13; `SupportModel` keeps 13 §12.7's server rules and gains 24 §6.7's App Store inputs, token and verify calls, `SupportVerifyOutcome`, `accountChanged(to:)` and `forgetToken(of:)`, C-229) | 13 §6.2, §7.3, §12.7 (app view models there) |
| `Store/Preview/PreviewStoreServices.swift`, `PreviewWorld.swift` and its `PreviewAppView`, `PreviewGroupHost`, `PreviewGroups`, `PreviewMembership`, `PreviewGroupSheet`, `PreviewPeople`, `PreviewPostgREST`, `PreviewRecords`, `PreviewRoutes`, `PreviewTransport`, …; `Util/Health/Preview/` for Apple Health's | DEBUG-only fakes of the PDS, the AppView, other people's repos and Apple Health over the fixture (§3.15); tests build on them | 02 `Tests/Support/FakeStoreServices`; 20 §11 |

**Net/** (owner 03)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `Net/AppConfig.swift` | `AppConfig` (`webAppURL`, `oauthCallbackURL` default `app.ethogram://oauth/callback`, `nativeCallback: NativeCallback?` and `NativeCallback` (C-135), `termsURL: URL` default `standardEULA`, Apple's standard EULA, `privacyPolicyURL: URL?`; `bookhiveURL: URL` default `defaultBookhive` (`https://bookhive.buzz`, trailing `/`s stripped) and `wikidataSparqlURL: URL` default `defaultWikidataSparql` (`https://query.wikidata.org/sparql`, as given), P10, §1.4; no `patreonURL`, 24 §6.6) | 06 `AppConfig.webAppOrigin` |
| `Net/HTTPTransport.swift` | transport, `QueryValue`, `QueryItems`, `URLSessionTransport` (built so far: `QueryValue` and `QueryItems` only, K1.1, which `FormURLEncoding.query(items:)` needs; the rest joins in K3) | 03 `Net/JSEncoding.swift` (QueryItems) |
| `Net/XRPCError.swift` | §3.5; `ReadErrorHandler` (`@Sendable (any Error) -> Void`, the `onError:` of social reads, 03 §2.8) | 01 `XRPCErrorInfo` |
| `Net/BFF/BFFClient.swift`, `BFFModels.swift` (+ `BFFGrants`, `StepUpAnswer`, `AccountSwitch`), `SessionTokenStore.swift`, `WebAuthenticator.swift`, `AuthSession.swift`, `RepoAgent.swift`, `XRPCAgent.swift` (+ `did`), `OwnRepoReader.swift` and `BFFClient+OwnReads.swift` (03 §3.5a, C-330), `AtprotoOutputs.swift`, `CallbackQuery.swift` (`CallbackTrip`, `CallbackQuery.read`/`read(url:)`/`stripped`, added 2026-11-22: 03 §3.4) | BFF and auth (the accounts on this device, P9.1: C-136, C-196) | 01 `RepoClient`, `FetchedRecord`, `PutRecordResult`, `ListRecordsPage`; 11 `AuthModel` |
| `Net/BFF/BFFClient+Groups.swift`, `BFFGroupModels.swift` | `/groups/*` (03 §2.4.15): the calls, `GroupActMethod`, `GroupRPCMethod`, `AtGroupHost`, `AtGroupIdentity`, `AtGroupSession`, `AtGroupPicture`, `AtGroupSignIn` (C-291) | |
| `Net/BFF/WriteAccess.swift` | `grantAllowsWrite(_:_:)`, `allowedFor(_ collections: [String], _ has: (String) -> Bool?) -> Bool?` (the list form, P10), `RequestAccessOutcome`, `AccessWords` (write access to another app's records, C-132); `AuthSession.hasWriteAccess(_ collections: [String]) async -> Bool?` reads it (03 §3.4; `BFFClient.hasWriteAccess(_:)` stays per NSID) | |
| `Net/AppView/PostgRESTQuery.swift`, `AppViewClient.swift` | PostgREST | |
| `Net/Public/HostSettings.swift`, `PublicAppView.swift`, `IdentityResolver.swift` | public hosts, identity | 05 `DidResolver` |
| (removed) `Net/JSEncoding.swift`, `Net/JSONBody.swift`, `Net/MockTransport.swift` | → `Util/Core/FormURLEncoding.swift` + `Net/HTTPTransport.swift`; `Model/JSON/JSONCoding.swift`; `Tests/TrackerKitTests/Support/MockTransport.swift` | |

**Services/** (owner 03 unless noted)

| Canonical path | Proposed as |
|---|---|
| `Services/TrackerService.swift` | 01 `Services/TrackerService.swift` (merged here) |
| `Services/OwnReadCuts.swift` | where a long list of an own repo is cut into ranges (03 §2.8.1, §3.5a) |
| `Services/ProjectWriteChain.swift` | 01 `Services/ProjectWriteQueue.swift` |
| `Services/SpaceService.swift`, `ConnectionService.swift`, `PostService.swift`, `BskyService.swift`, `FriendsService.swift`, `FeedService.swift` (no `FeedItem`), `UserLevelCache.swift`, `ChallengeService.swift`, `DiscoveryService.swift`, `LevelingService.swift`, `NotificationService.swift`, `ReferralService.swift`, `ReportService.swift`, `LiveStoreServices.swift` | |
| `Services/SupporterService.swift` (owner 03, behaviour 24 §6.6: `SupporterInfo.sources` decoded leniently, `appAccountToken(token:)`, `verifyAppStore(token:signedTransaction:signedRenewalInfo:)`, `SupportVerifyAnswer`) | 03 §3.8's `checkoutURL`, `portalURL`, `patreonURL`, `stripeEnabled` (removed, C-93) |
| `Services/AtGroupService.swift` (`AtGroupService`, `AtGroupWaiting`, `AtGroupSentInvite`, `AtGroupDetail`, `AtGroupDeclared`), `AtGroupPictures.swift` (C-293): Atmosphere Groups (03 §2.8.17) | |
| `Services/BskyGraphService.swift` (owner 27: `BskyGraphService`: an account's Bluesky follows and blocks, and who of them is here) | |
| `Services/IdentityService.swift` (`IdentityService`, `AccountProfile`: the sign-in lookup and the accounts' faces, P9.1, C-196) | |
| `Services/WorkoutFileReader.swift` (owner 09: `WorkoutFileBytes`, `WorkoutFileResult`, `WorkoutFileReader`, `@concurrent`, C-199) | 23's `PickedFile` type (→ `WorkoutFileBytes`, §5) |
| `Services/ImageService.swift` (owner 05) | 12 `ImageService.resolveImageUrl`; 13 `Images.uploadBlobImage` |
| `Services/ProfileProbe.swift` (owner 05) | |
| `Services/CatalogService.swift` (owner 14: `public struct CatalogService`, `init(transport:config:)`: Bookhive's `buzz.bookhive.searchBooks` and Wikidata's SPARQL at `AppConfig`'s two hosts), `Services/LibraryService.swift` (owner 14: `LibraryList`, `LibraryWritten`, `LibraryRunFailure`, `LibraryRunResult`, `LibraryWriteWords`, `enum LibraryService` with `listAll`, `listCollections`, `run` (the web's `runOps`) and `uploadCover`, network only, never the outbox; 14 §3.7, §3.8) | added 2026-12-17 (web `7ad3c23`) |
| (removed) `Services/TrackerCollections.swift`; `Util/Reminders/ReminderMath.swift` | → `Model/Collections.swift`; → `CheckinModel`, `CheckinPRNG`, `Reminders`, `JSCalendar` (C-11) |

**Intents/** (owner 21), **Intelligence/** (owner 22)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `Intents/IntentFacade.swift` | `TrackerIntentService` (+ §3.17 members, `logWorkout`), `TrackerSnapshot`, `CheckinSnapshot`, `FolderSnapshot`, `RunningClockSnapshot`, `SessionSnapshot`, `ClockChange` (+ `accountDID`), `LoggedNumber`, `LoggedRow`, `DayProgressSnapshot`, `ChallengeSnapshot`, `ChallengeStandingSnapshot` (13) | 21 `TrackerKit/IntentFacade.swift` |
| `Intents/IntentLogging.swift` | `IntentLogging` (`resolveNumber`, `resolveWorkout`), `IntentLogRefusal` and its words (21 §3.6) | — |
| `Intents/WidgetSnapshot.swift` | `WidgetSnapshot`, `WidgetSnapshot.build(...)`, `NextCheckinSnapshot` (11), `WidgetSnapshotReader` (a reader only) | 21 `SharedStoreReader` (its service half is `InboxIntentService`, §4.2); 11/13 "App Group snapshot" |
| `Intelligence/IdeaSpec.swift` (`IdeaShape`), `CopyStyle.swift`, `IntelligenceWords.swift`, `QuestionFacts.swift`, `StatedGoal.swift` | Linux-safe halves of Shape it and Suggest a question (I-17). `ChartFacts` belongs to the features left for later and is not written | 22 `TrackerKit/Intelligence/*` |
| `Intelligence/IntelligenceState.swift` | `IntelligenceState`, moved out of `ModelGate.swift` so that what is drawn without the framework can read it | 22 |
| `Intelligence/Logging/LogCatalog.swift`, `LogPlan.swift` (`ProposedLog`), `LogWords.swift` (`LogLine`, `LogWordsState`), `QuickParse.swift` | Log in your own words (C-316): what can be logged to, what is proposed, each line read as the log sheet reads typing, and the rules used without the model | 22 `LogValidation` is `LogWordsState`'s |
| `Intelligence/Week/WeekFacts.swift`, `WeekReflection.swift` (`KeptReflection`) | Your week (C-316): last week's figures, and what of a reflection may be shown | 22 `WeekFacts` |
| `Intents/IntentRow.swift` | a form's row said in one sentence (21 §7.9) | 21 |

**Resources/** (owner 05): `Resources/emojis.json`, `Resources/onboarding-presets.json`,
read through `TrackerKit.swift`'s internal `TrackerKitResources` (`bundle`,
`url(named:)`; the package's stub file, S0.2, owner 00).

### 4.2 `TrackerIntents` and `TrackerIntelligence` (package `Sources/`)

Every file's whole content, imports included, sits inside `#if
canImport(AppIntents)` (TrackerIntents) or `#if canImport(FoundationModels)`
(TrackerIntelligence), plus `#if os(iOS)` around iOS-only symbols (§6.3).

| Canonical path | Contents | Owner | Proposed as |
|---|---|---|---|
| `TrackerIntents/TrackerIntents.swift`, `TrackerIntelligence/TrackerIntelligence.swift` | (gone) the package skeleton's stubs (S0.2): SwiftPM rejects a target with no sources, so each holds only its guarded `import` (`#if canImport(AppIntents)`, `#if canImport(FoundationModels)`) until the target's real files land (21, 22) | 00 | |
| `TrackerIntents/TrackerIntentsPackage.swift` | `public struct TrackerIntentsPackage: AppIntentsPackage` | 21 | |
| `TrackerIntents/TrackerBackend.swift` | `TrackerBackend` (the `@Dependency`) | 21 | |
| `TrackerIntents/Shared/SharedClockMirror.swift` | running-clock mirror + control/widget reloads | 21 | |
| `TrackerIntents/Shared/WidgetKinds.swift` | widget and control kind constants (§2) | 21 | 21 `TimerControl.kind` |
| `TrackerIntents/Shared/CoordinatedInboxFile.swift` | `CoordinatedInboxFile: InboxFile` over `inbox/intents.jsonl` with `NSFileCoordinator` | 21 | C-16 |
| `TrackerIntents/Shared/InboxSignal.swift` | Darwin post/observe of `app.ethogram.intent-inbox` (the C callback built in a `nonisolated` context, §6.4 pitfall 16) | 21 | C-16 |
| `TrackerIntents/Shared/InboxIntentService.swift` | `InboxIntentService: TrackerIntentService` for a non-app process: reads `WidgetSnapshotReader`, appends `InboxRequest`s, writes `SharedClockMirror` optimistically, posts `InboxSignal` | 21 | 21 `SharedStoreReader.service` |
| `TrackerIntents/Entities/TrackerEntity.swift`, `NumberTrackerEntity.swift`, `HabitEntity.swift`, `TimeTrackerEntity.swift`, `ListTrackerEntity.swift`, `FolderEntity.swift`, `CheckinEntity.swift`, `DayProgressEntity.swift`, `ChallengeEntity.swift`, `WorkoutTrackerEntity.swift`, `AppEnums.swift` (`SubstrateKind`, `MoodLevel`, `IntentUnit`: 19 cases, 07's ids; not `MeasureUnit`) | entities, enums (21 §6.1, §6.3); `DatasetTrackerEntity.swift` (21 §7.9) | 21 (`ChallengeEntity` from 13 §18) | 21 `CheckInEntity` |
| `TrackerIntents/Queries/TrackerEntityQuery.swift`, `NumberTrackerQuery.swift`, `HabitQuery.swift`, `TimeTrackerQuery.swift`, `ListTrackerQuery.swift`, `FolderQuery.swift`, `CheckinQuery.swift`, `ChallengeQuery.swift`, `WorkoutTrackerQuery.swift`, `TimeCategoryOptions.swift`, `ListChoiceOptions.swift` | queries, option providers | 21 | 21 `CheckInQuery` |
| `TrackerIntents/Intents/LogValueIntent.swift`, `MarkHabitDoneIntent.swift`, `StartTimerIntent.swift`, `StopTimerIntent.swift`, `ToggleTimerIntent.swift`, `AddNoteIntent.swift`, `RateMoodIntent.swift`, `GetStreakIntent.swift`, `GetTodayProgressIntent.swift`, `StartCheckinIntent.swift`, `OpenTrackerIntent.swift`, `SearchTrackersIntent.swift`, `ExportDataIntent.swift`, `SelectTimerControlIntent.swift` (`TimeTrackerEntity?`), `SelectHabitControlIntent.swift` (MarkDoneControl's `HabitEntity?`), `TodayWidgetConfigIntent.swift` (`@Parameter var folder: FolderEntity?`), `SeedFixtureIntent.swift` (DEBUG), `LogWorkoutIntent.swift` (21 §7.12), `IntentFailure.swift` (+ `otherAccount`, C-222) | the intent set | 21 | 11 `StartCheckinIntent`, `LogTrackerIntent`, `StopClockIntent`, `OpenHomeIntent` (both dropped, §5); 21 `StartCheckInIntent`, "config intents" (#16) |
| `TrackerIntents/Intents/LogRowIntent.swift` | a form's row (21 §7.9); with `DatasetTrackerEntity` and `DatasetTrackerQuery` | 21 | |
| `TrackerIntents/Intents/ChallengeStandingIntent.swift`, `OpenChallengeIntent.swift`, `OpenFriendsIntent.swift`, `OpenNotificationsIntent.swift`, `ShareInviteLinkIntent.swift` | 13 §18 proposals, adopted by 21 | 21 | 13 §18 |
| `TrackerIntents/Snippets/TodaySnippetIntent.swift`, `TodaySnippetView.swift`, `ElapsedText.swift` | snippets | 21 | |
| `TrackerIntents/LiveActivity/TimerActivityAttributes.swift`, `TimerActivityController.swift` | Live Activity attributes and its `@MainActor` controller: `show(_ clock: RunningClockSnapshot, accountDID: String)`, `end(accountDID: String? = nil)`, `reconcile(with:accountDID: String?)` (the caller passes the DID; this package cannot see the app's `AppContainer`, C-73) | 21 | 21 `AccountState.currentDID` |
| `TrackerIntents/Focus/TrackerFocusFilter.swift`, `FocusMirror.swift` | Focus filter; `FocusMirror` (App Group key `focus-filter`, §3.9) | 21 | |
| `TrackerIntents/Spotlight/TrackerSpotlight.swift` | indexing | 21 | |
| `TrackerIntelligence/ModelGate.swift`, `IntelligenceService.swift`, `Failure.swift`, `Prompts.swift` | gate, façade, failures, prompts | 22 | 22 `Prompts.xcstrings` (dropped) |
| `TrackerIntelligence/Generable/TrackerIdea.swift`, `IdeaExamples.swift`, `CheckinQuestion.swift`, `WeeklyReflection.swift` | `@Generable` types (`NoteStarters`, `ChartReading` and `AltText`: later, not written) | 22 | 11 `IdeaShape` (@Generable) |
| `TrackerIntelligence/Logging/LogSchema.swift` (`LogSchema`, `LogDecoder`) | Log in your own words: the catalogue as a schema, and the answer read back (C-316) | 22 | 22 `LogDecoder.swift`; `FindTrackersTool.swift` and `LogInWords.swift` are not needed |

`LogInWordsIntent` (22 §11.9) is not built (C-316). If it ships it lives in the app target as
`Tracker/App/Intents/LogInWordsIntent.swift` (the only module that sees both
AppIntents and FoundationModels; neither package target may import the
other's framework), with `allowedExecutionTargets = .main`, and it does not
take the 10th App Shortcut.

### 4.3 App target `ios/Tracker/`

**App/** (owner 11 unless noted)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `Tracker/App/TrackerApp.swift` | `@main`: `@UIApplicationDelegateAdaptor`, `AppDependencyManager` registration, `updateAppShortcutParameters`, `onOpenURL`, `onContinueUserActivity`, `scenePhase`, `.backgroundTask` | 11 `TrackerApp.swift`; 20, 21, 23 sketches |
| `Tracker/App/AppDelegate.swift` | starts Health observers at launch (owner 20) | 20 §5.4 |
| `Tracker/App/AppContainer.swift` | composition root (owner 02/23) | 02 `App/StoreBootstrap.swift`; 23 `AppStore`; 21 `AppStore.shared` |
| `Tracker/App/AccountChangeHub.swift` | the account-change hub: `StoreSignOut.leaving`/`arrived` over each module's `AccountChangeHandler`, in 02 §3.10's order (owner 02; each row's cases its owner's) | 02 C-129 |
| `Tracker/App/AppRootView.swift` | the gate + always-mounted hosts | 10 `App/RootView.swift`; 20/21/23 `RootView` |
| `Tracker/App/AppRouter.swift`, `AppRoute.swift`, `RouteHints.swift` (13) | navigation | 02 `App/Router.swift`; 23 `Router`, `Route`, `SheetRoute` |
| `Tracker/App/AppShell.swift`, `PlaceTabs.swift`, `AppSidebar.swift`, `KeptPlaces.swift`, `LargeTextWindow.swift` | the one shell: the sidebar beside the places (C-14), the place kept between launches (11 §2.8) and a window told it is narrow while its text is at an accessibility size | 11 `PhoneShell.swift`, `PadShell.swift`; 10 `App/RootView.swift`, `App/AppSidebar.swift` |
| `Tracker/App/ScreenScaffold.swift`, `FocusScreen.swift`, `SyncStatusView.swift`, `RunningClockStrip.swift`, `BootView.swift`, `ScreenErrorView.swift`, `ThemeController.swift` | shell views | 10 `App/ThemeController.swift` |
| `Tracker/App/AppConfig+InfoPlist.swift`, `AppVersion+Bundle.swift` | config readers (owner 03) | |
| `Tracker/App/MinuteClock.swift` (13), `ClockReader.swift`, `ClockActions.swift` (12), `ShareActions.swift` (13) | app-wide helpers | |
| `Tracker/App/SafariSheet.swift` | `SafariSheet` (`SFSafariViewController` in a sheet), presented by `openLegal` for the legal pages (C-194) | 11 §10.3 |
| `Tracker/App/PublicLayout.swift`, `PublicBar.swift`, `SignedOut.swift` (`\.isSignedOut`), `LoadErrorCenter.swift`, `LoadRetry.swift`, `RouteFocus.swift`, `BootPlaces.swift`, `RecordRoute.swift` (`RecordUriState`) | the signed-out pages, failed-load cards, focus back to the opener, each page's loading shape (added 2026-11-22: 11 §1.1, §2.1, §2.15–2.17; §3.18) | |
| `Tracker/App/Overlays/OverlayCenter.swift`, `OverlayHost.swift`, `ComposerSheet.swift`, `ComposerViewModel.swift` | overlays (`OverlayHost` presents `.import`, 12's import sheet, `.accounts`, 11's Accounts sheet, and `.library`, 14's `LibrarySheet`) | 11 `ComposerModel.swift` |
| `Tracker/App/Toasts/ToastHost.swift`, `StateToast.swift` | toasts | |
| `Tracker/App/Effects/AppEffects.swift`, `LevelWatcher.swift`, `GoalWatcher.swift`, `ReconcileTimerWatcher.swift`, `CelebrationEffect.swift`, `SignInPrompt.swift`, `LoadErrorPrompt.swift` | effects (`AppEffects` also observes `InboxSignal` → `IntentInbox.drain()`, and `store.runningTimer` → `TimerActivityController.reconcile`, C-73; `GoalWatcher` also toasts a checkpoint reached and retracts it, P9.3, 11) | |
| `Tracker/App/Effects/WidgetSnapshotWriter.swift` | writes `widgets/widget-snapshot.json` from `WidgetSnapshot.build` (debounced after store changes and after each `ChallengeBoardModel` read), then `WidgetCenter.shared.reloadTimelines(ofKind:)`; on an account change written with `did: nil` at the hub's `leaving` and for the next account at `arrived`, then every timeline and control reloaded (C-222) (owner 21) | 21 §10, 11 §3.9, 13 §18 |
| `Tracker/App/Keyboard/ShortcutLayer.swift` | hardware keyboard | |
| `Tracker/App/Intents/TrackerShortcuts.swift`, `TrackerAppIntentsPackage.swift`, `IntentServiceAdapter.swift` | the one `AppShortcutsProvider`, the app's `AppIntentsPackage`, the `TrackerIntentService` adapter (owner 21) | 21 §3 |
| `Tracker/App/Preview/PreviewDeletionRun.swift` (with TrackerKit's `Store/Preview/PreviewDeletion.swift`) | DEBUG: `-deleting`, `-deletes`, `-keep`, a deletion in each state (C-258; owner 13) | — |
| `Tracker/App/Preview/PreviewContainer.swift`, `PreviewFixture.swift`, `PreviewNetwork.swift` | DEBUG previews over `Resources/Preview/fixture-*.json` with TrackerKit's `PreviewStoreServices` and `PreviewWorld` (§3.15; owner 23) | 20 §11 harness |

**DesignSystem/** (owner 10; file names as 10 §2, `ToastCenter.swift` removed, `ConfirmSheet.swift` added)

| Folder | Files |
|---|---|
| `Tracker/DesignSystem/Tokens/` | `Color+Tokens.swift`, `Environment+Design.swift` (+ `hardwareKeyboard`, set by 11 at the scene root), `Typography.swift`, `Metrics.swift`, `Shapes.swift` |
| `Tracker/DesignSystem/Icons/` | `ConceptIcon.swift` (+ `EmojiView`, C-288), `LeadMark.swift` (`LeadMark`, `LeadMarkView`; 10 §7.1) |
| `Tracker/DesignSystem/Foundations/` | `ActionLink.swift`, `KbdHint.swift`, `VoiceOverLanding.swift` (C-300) |
| `Tracker/DesignSystem/Layout/` | `PageBody.swift`, `PageColumns.swift`, `Card.swift`, `Board.swift`, `Inspector.swift`, `ScrollEdges.swift` (`.scrollEdges(_ axis: Axis = .vertical)`, its modifier and `EdgeFade`: a drawn mask measured with `onScrollGeometryChange` over TrackerKit's `ScrollEdgeState`, never a wrapper of `scrollEdgeEffectStyle`, which stays the native chrome's at `.automatic`), `ScrollFoot.swift` (`ScrollFoot`, `.scrollFoot(background:endPadding:hint:_:)`) (10 §6.5) |
| `Tracker/DesignSystem/Actions/` | `ConceptButtonStyle.swift`, `IconButton.swift`, `Pick.swift`, `PickGroup.swift`, `JustDone.swift` (`.justDone(_:)`, the done pop and check, 10 §5.5) |
| `Tracker/DesignSystem/Choosing/` | `Segmented.swift`, `ChoiceCard.swift`, `ChoiceGroup.swift`, `CheckboxToggleStyle.swift`, `Swatches.swift`, `ChipToggle.swift`, `SelectMenu.swift`, `ChipRadio.swift`, `DayPicker.swift`, `Stepper.swift`, `StarRating.swift` (`StarRating`, `StarRating.Size`, `StarShape`, 10 §9.4) |
| `Tracker/DesignSystem/Fields/` | `Field.swift`, `TextArea.swift`, `CharCount.swift`, `SearchField.swift` |
| `Tracker/DesignSystem/Lists/` | `Avatar.swift`, `Chip.swift`, `ListRow.swift`, `RowIcon.swift`, `SectionBlock.swift`, `Disclosure.swift`, `PageHeader.swift`, `SolidHero.swift`, `BackLink.swift`, `EmptyState.swift`, `Skeleton.swift`, `PrivacyNote.swift` |
| `Tracker/DesignSystem/Overlays/` | `ToastView.swift`, `SheetScaffold.swift`, `MoreMenu.swift`, `ConfirmSheet.swift` (spec'd by 13 §1.4, used by 11/12/13) |
| `Tracker/DesignSystem/Charts/` | `MiniBars.swift`, `MiniLine.swift`, `DayBoxes.swift`, `Ring.swift`, `TrendLine.swift`, `MonthGrid.swift`, `HBar.swift`, `ProgressBar.swift`, `RouteLine.swift` (`RouteLine`, `Size`, `Tone`, `Align`; no basemap, C-188, C-198; 23 §6.19's `RoutePath` is its path), `ChartAX.swift` |
| `Tracker/DesignSystem/Data/` | `Tile.swift`, `TileSession.swift`, `TileQuote.swift`, `Ledger.swift`, `TrackerRow.swift` |
| `Tracker/DesignSystem/Social/` | `FeedCard.swift`, `FeedReplies.swift`, `Standings.swift`, `LevelCard.swift` |
| `Tracker/DesignSystem/Checkin/` | `SegmentedProgress.swift`, `CheckinHero.swift`, `CheckinCatchUp.swift`, `CheckinCard.swift`, `RatingInput.swift`, `AmountInput.swift`, `RepeatForm.swift`, `YesNoInput.swift`, `CountInput.swift`, `NoteInput.swift`, `ClockFace.swift`, `UndoStrip.swift`, `CheckinQueue.swift`, `CheckinPanel.swift` |
| `Tracker/DesignSystem/Shell/` | `Destinations.swift`, `SidebarColumn.swift` (presentational; `AppSidebar` fills it), `FocusBar.swift`, `StepList.swift` |
| `Tracker/DesignSystem/Gallery/` | `DesignGallery.swift` (DEBUG) |

**Screens/** (owner = the spec named; app `@Observable` view models end in `ViewModel`, C-25)

| Folder | Files | Owner |
|---|---|---|
| `Tracker/Screens/Home/` | `HomeView.swift`, `HomeHeader.swift`, `HomeEmptyStates.swift`, `HomeCheckinsSection.swift`, `CatchUpCard.swift`, `HomeTodaySections.swift`, `HomeFriends.swift`, `HomeChallengeCard.swift`, `WeekLedgerCard.swift`, `HomeViewModel.swift` | 11 |
| `Tracker/Screens/Checkin/` | `CheckinFlowView.swift`, `CheckinNotAskingView.swift`, `CheckinCardInput.swift`, one input per `CardKind` (`RatingCardInput.swift`, `AmountCardInput.swift`, `CountCardInput.swift`, `YesNoCardInput.swift`, `NoteCardInput.swift`, `ChoiceCardInput.swift`, `TimeCardInput.swift`, `GameCardInput.swift`, `ProjectCardInput.swift`), `WorkoutFormView.swift`, `CheckinContextColumn.swift`, `NoteSheet.swift`, `CheckinSummaryView.swift`, `CheckinSessionViewModel.swift` | 11 |
| `Tracker/Screens/Checkins/` | `CheckinsListView.swift`, `PauseAllSection.swift`, `CheckinSetupView.swift`, `CheckinSetupSections.swift`, `CheckinSetupViewModel.swift` (11 `CheckinSetupModel`), `RemindersSection.swift` | 11 |
| `Tracker/Screens/Log/` | `LogSheet.swift`, `LogTrackerPicker.swift`, `LogBodies.swift`, `JournalBody.swift`, `JournalPhotos.swift`, `WorkoutLogBody.swift` (`LogBodies.jsx#WorkoutBody`, 11 §8.4) | 11 |
| `Tracker/Screens/Onboarding/` | `FirstRunView.swift`, `IdeasStepView.swift`, `ProfileStepView.swift`, `SetupStepView.swift`, `FirstRunViewModel.swift`; `HealthStepView.swift` (the conditional first-run step, owner 25 §3.1) | 11 (Health step 25) |
| `Tracker/Screens/Landing/` | `LandingView.swift`, `LandingSampleTile.swift` (replaces `SampleMoodCard.swift`: the landing is a board since P7.5), `DataLevelsView.swift`, `LegalLinks.swift` (`Privacy policy` · `Terms of use` · `Contact`, also drawn by 13's About section, C-194) | 11 |
| `Tracker/Screens/Auth/` | `AuthFrame.swift`, `BrandMark.swift`, `SignInView.swift`, `CreateAccountView.swift`, `HandleField.swift` | 11 |
| `Tracker/Screens/Accounts/` | `AccountsSheet.swift` (11 §11.3, opened by `openAccounts`), `AccountFace.swift` (`AccountFace`, `AccountRow`), `IdentityLookup.swift` (`useIdentityLookup.js`) | 11 |
| `Tracker/Screens/Shared/` | `TrackerGlyphView.swift` (was 11 `TrackerGlyph`), `NotFoundView.swift` (11); `LoadNoticeView.swift`, `MissingRecordView.swift` (`MissingRecordView`, `TryAgainButton`, `.refusedCard(uri:active:)`) (12, added 2026-11-22); `EmojiSheet.swift` (12 §10.4.1), `ColourSheet.swift` (12 §10.4.2), `SolidPage.swift` (12, 10); `OrderList.swift` (`OrderList`, `MovableRow`, `OrderButton`; 12 §8.3); `BskyGraphChoices.swift` (27 §4); `RouteFigureView.swift` (a workout's route through 10's `RouteLine`, 12 §7.12) (12) | 11, 12, 27 |
| `Tracker/Screens/Trackers/` | `TrackersScreen.swift`, `TrackersHeader.swift`, `TrackersListView.swift`, `TrackerListRow.swift`, `TrackersStateViews.swift`, `GroupSelect.swift`, `NewAreaSheet.swift`, `NewAreaViewModel.swift` (New area, 12 §3.2; `FolderSheet.swift` and `FolderMenu.swift` removed), `BoardView.swift`, `BoardTileView.swift`, `BoardInspector.swift`, `TrackersListViewModel.swift`, `BoardViewModel.swift` (12's `TrackersViewState.swift` → TrackerKit) | 12 |
| `Tracker/Screens/Area/` | `AreaRouteView.swift`, `AreaView.swift`, `AreaViewModel.swift` (`useArea`), `AreaSheets.swift` (`AddToAreaSheet`, `AreaDetailsSheet`, `DeleteAreaSheet`) (an area's page, 12 §3.3 to §3.7) | 12 |
| `Tracker/Screens/Boards/` | `BoardControls.swift`, `BoardControlsViewModel.swift`, `BoardNameSheet.swift`, `DeleteBoardSheet.swift`, `DashboardView.swift`, `DashboardViewModel.swift`, `WidgetTileView.swift`, `ChartPicture.swift`, `ArrangeList.swift`, `ChartSheet.swift`, `ChartSheetViewModel.swift`, `BoardUndo.swift` | 12 |
| `Tracker/Screens/Tracker/` | `TrackerRouteView.swift`, `TrackerPageView.swift`, `TrackerPageViewModel.swift`, `TrackerBodyView.swift`, `TrackerFigure.swift`, `MonthSection.swift`, `AboutRows.swift`, `TrackerFootView.swift`, `HistorySection.swift`, `EntryImagesView.swift`, `RemoteTrackerView.swift`, `RemoteTrackerViewModel.swift`, `TrackerSkeleton.swift`, `RouteHeadView.swift`, `MetricTilesView.swift`, `WorkoutPartsView.swift`, `RemoteEntriesReader.swift` (`useRemoteEntries`, 12 §9.1), `GoalPlanView.swift` (Pace and Checkpoints, 12 §7.14) | 12 |
| `Tracker/Screens/Tracker/Time/` | `TimeTopView.swift`, `TimeConflicts.swift`, `ReconcileCard.swift`, `TimePartsView.swift`, `TimeFootView.swift`, `TimeTrackerViewModel.swift` | 12 |
| `Tracker/Screens/Tracker/Journal/` | `JournalView.swift`, `JournalEntryRow.swift`, `PhotoViewerSheet.swift`, `DeletePhotosSheet.swift`, `JournalViewModel.swift` | 12 |
| `Tracker/Screens/Tracker/Project/` | `ProjectStepsView.swift`, `StepEditRow.swift`, `AddStepField.swift`, `LinkStepSheet.swift`, `ProjectStepsViewModel.swift` | 12 |
| `Tracker/Screens/Tracker/Game/` | `GameTopView.swift`, `GamePartsView.swift`, `GameFootView.swift`, `ScorecardView.swift`, `CricketBoardView.swift`, `MatchSheet.swift`, `GameMatchViewModel.swift`, `CricketTurnViewModel.swift` | 12 |
| `Tracker/Screens/Tracker/Workout/` | `ImportSheet.swift` (12 §7.13; presents `.fileImporter` with `WorkoutFileTypes.allowed`), `WorkoutImportViewModel.swift` (09: the picked bytes, the reads, the store's reads and the commit over TrackerKit's `WorkoutImportState`; C-186) | 12, 09 |
| `Tracker/Screens/Tracker/Library/` | `LibrarySheetViewModel.swift` (over TrackerKit's `LibrarySheetState`; claims no overlay, C-186; 14 §3.10), `LibrarySheet.swift` (the presentation and the router: the book sheet, the film sheet or the gone sheet, 14 §9.1, §9.2), `BookSheet.swift` (14 §7), `FilmSheet.swift` (14 §8), `CatalogSearchView.swift` (with `CatalogRow`, 14 §9.3), `LibraryPartsView.swift` (the shelf, the diary and the watchlist, 14 §6.1 to §6.4), `LibrarySectionView.swift` (settings' From another app place, 14 §6.5), `CoverView.swift` (14 §6.6), `LibraryDraftFields.swift` (New tracker's Books and Films fields, 14 §9.7) | 14 |
| `Tracker/Screens/TrackerSettings/` | `TrackerSettingsView.swift`, `TrackerSettingsViewModel.swift`, `SettingsSections.swift`, `DetailsFields.swift`, `InputFields.swift`, `GoalFields.swift`, `GoalPlanFields.swift` (Counts, By when and Checkpoints, 12 §10.6), `GoalFormViewModel.swift`, `WhoFields.swift`, `SharingSection.swift`, `ConnectionSection.swift`, `ConnectionFields.swift`, `ConnectionEditorViewModel.swift`, `ConnectionFormViewModel.swift`, `MoreSection.swift`, `CategoryEditor.swift`, `WordsEditor.swift`, `PicksEditor.swift`, `StepsEditor.swift`, `FieldsEditor.swift`, `GameEditor.swift`, `MetricsSection.swift` (12 §10.6.1), `WorkoutEditor.swift` (a workout's columns, each column's Unit and Who can see it, and Routes, 12 §10.5.6), `SettingsPreviewViewModel.swift`, `HealthSection.swift` (the Apple Health section of 25 §5, owner 25; 20's `LinkHealthButton.swift` is removed) | 12 (`HealthSection` 25) |
| `Tracker/Screens/Create/` | `NewTrackerFlow.swift`, `NewTrackerViewModel.swift`, `NewTrackerSteps.swift` (the four steps and every setting on one page), `CreateColumns.swift`, `ShapeIt.swift`, `HealthDraftFields.swift`, `TrackerPreview.swift` (Details has 25's `HealthPresetPicker`, When and who its `HealthDraftDestination`) | 12 |
| `Tracker/Screens/Health/` | `HealthLinkSheet.swift`, `HealthLinkViewModel.swift`, `HealthChooseStep.swift`, `HealthStopStep.swift`, `HealthCopyStep.swift`, `HealthExplainerView.swift` (owns `.healthDataAccessRequest`, imports HealthKitUI), `HealthOutcomeView.swift`, `HealthPresetPicker.swift`, `HealthDestinationChoice.swift`, `AppleHealthView.swift`, `AppleHealthViewModel.swift`; `HealthHistoryStep.swift` (`How far back?` and the list of past workouts, 26 §1) | 25 |
| `Tracker/Screens/Friends/` | `FriendsView.swift`, `FriendsFeedViewModel.swift`, `FriendsFeedSection.swift`, `FeedEmptyState.swift`, `FriendCardView.swift`, `FeedThreadView.swift`, `ThreadViewModel.swift`, `ActivityView.swift`, `ActivityViewModel.swift`, `PeopleSearchRow.swift`, `FindPeopleSection.swift`, `DiscoverSection.swift`, `DiscoverViewModel.swift`, `ChallengeDiscoveryViewModel.swift` (13 `ChallengeDiscoveryModel`), `GroupsCarousel.swift`, `GroupsRailCard.swift`, `FeaturedChallengeCard.swift`, `FriendsGroupsViewModel.swift`, `BlueskySuggestionsCard.swift`, `InviteMenu.swift`, `TrackThisToo.swift`, `ReadFailed.swift`, `FeedSkeleton.swift`, `UnresolvedLink.swift`, `OlderPager.swift` | 13 |
| `Tracker/Screens/Profile/` | `ProfileView.swift`, `ProfileViewModel.swift`, `ProfileHeader.swift`, `ProfileTrackersTab.swift`, `ProfileCheckinsTab.swift`, `ProfileBadgesTab.swift`, `PeopleListView.swift`, `FollowButton.swift`, `PublicTilesGrid.swift`, `ModerationController.swift` | 13 |
| `Tracker/Screens/Groups/` | `GroupsView.swift`, `GroupPageView.swift`, `GroupPageViewModel.swift` (13 `GroupPageModel`), `NewGroupFlow.swift`, `NewGroupViewModel.swift`, `NewChallengeFlow.swift`, `NewChallengeViewModel.swift`, `NewChallengeSteps.swift` (WhatStep, RulesStep, WhoStep, ChallengePreview), `PeoplePicker.swift`, `ChallengeIcon.swift`, `ChallengeLine.swift`, `ChallengeRow.swift` (`ChallengeRow`, `UnreadRow`, each with `compact:`; 12's area page draws them), `OwnUnknown.swift` (+ `StoreRetry`); an Atmosphere Group's: `AtGroupPageView.swift` (+ `GroupDestination`), `AtGroupParts.swift`, `AtGroupManage.swift`, `AtGroupSheets.swift`, `AtGroupRoleSheets.swift`, `AtGroupRuleSheets.swift`, `AtGroupAudienceSheets.swift`, `AtGroupSheetParts.swift`, `AtGroupsSection.swift` (the lists on Groups and challenges), `NewAtGroupForm.swift`, `OpenGroupSheet.swift`; both kinds': `GroupChallengeList.swift`, `GroupFace.swift` | 13 |
| `Tracker/Screens/Challenge/` | `ChallengeView.swift`, `ChallengePageViewModel.swift`, `ChallengeStandingsSection.swift`, `ChallengeFoot.swift`, `JoinChallengeSheet.swift`, `InviteChallengeSheet.swift`, `EditChallengeSheet.swift`, `ChallengeNotesSection.swift`, `ChallengeNotesViewModel.swift`, `ChallengeUnavailableView.swift`; `HealthJoinConsentView.swift` (the card part of 25 §3.5, used by `JoinChallengeSheet`, owner 25) | 13 (`HealthJoinConsentView` 25) |
| `Tracker/Screens/Leaderboard/` | `LeaderboardView.swift`, `LeaderboardViewModel.swift` | 13 |
| `Tracker/Screens/Notifications/` | `NotificationsView.swift` | 13 |
| `Tracker/Screens/Moderation/` | `ReportSheet.swift`, `ReportItems.swift`, `BlockWithUndo.swift` | 13 |
| `Tracker/Screens/Achievements/` | `AchievementsView.swift` | 13 |
| `Tracker/Screens/You/` | `YouView.swift`, `EditProfileView.swift`, `ProfileDraftViewModel.swift`, `BadgeIcon.swift`, `SupporterBadge.swift`, `YouFollowsViewModel.swift` (13 `YouFollowsModel`), `LoadFailed.swift` | 13 |
| `Tracker/Screens/Settings/` | `SettingsView.swift`, `SettingsRowsView.swift` (was `SettingsRows.swift`), `SettingsRowsViewModel.swift`, `ChoiceSheet.swift`, `BskyGraphSheet.swift` (27 §4), `PauseCheckinsSheet.swift`, `SupportSheet.swift` (rewritten per 24 §8: plan buttons, `manageSubscriptionsSheet`, Terms · Privacy · Restore), `YourDataSheet.swift`, `SignOutSection.swift`, `BlockedAccountsView.swift`, `PrivateSpacesView.swift`, `SpaceSettingsViewModel.swift`, `InvitesView.swift`, `ReferralStatsViewModel.swift`, `ReferralSheet.swift` (+ `ReferralPromptCard`), `ReferralInviteViewModel.swift`, `AcknowledgementsView.swift` (C-79), `AgentSheet.swift` (+ `AgentSheetViewModel`, 13 `AgentSheetModel`; I-39), `NotLoadedNote.swift`, `UnitsSheet.swift` (the Units row's sheet) | 13 |

**Platform/**

| Canonical path | Contents | Owner | Proposed as |
|---|---|---|---|
| `Tracker/Platform/Haptics.swift` | §3.13 | 05 (mapping 10 §5.7) | 02 same path |
| `Tracker/Platform/ImagePrep.swift` | `ImagePrep`, `PreparedJPEG` | 05 | 23 §6.10 sketch; 11 lists it as TrackerKit |
| `Tracker/Platform/DeviceTraits.swift` | reduce motion, idiom-free traits | 05 | |
| `Tracker/Platform/NetworkMonitor.swift` | `NWPathMonitor` → `store.connectivityChanged` | 02 | |
| `Tracker/Platform/Store/AppStoreSupport.swift`, `StoreKitMapping.swift` | `@MainActor @Observable final class AppStoreSupport` (the one StoreKit owner: `Transaction.updates` from launch, products, purchase through `PurchaseAction`, verify, finish, restore); `nonisolated enum StoreKitMapping` | 24 §7 | 03 `Platform/SupportLinks.swift` (deleted: no Stripe link-out, C-91) |
| `Tracker/Platform/Auth/ASWebAuthenticator.swift`, `KeychainTokenStore.swift` | auth glue | 03 | 23 `SwiftUIWebAuthenticator` (not used, C-15) |
| `Tracker/Platform/Notifications/ReminderCenter.swift` | `@MainActor final class ReminderCenter` (scheduler) + `nonisolated final class ReminderDelegate: NSObject, UNUserNotificationCenterDelegate`, held strongly by `ReminderCenter` and assigned in its `init` (C-41) | 03 (UI states and copy 11 §7.4) | 02/03 `Platform/ReminderCenter.swift`; 11 `ReminderScheduler` |
| `Tracker/Platform/WorkoutFileTypes.swift` | `WorkoutFileTypes` (`gpx`, `allowed`: the imported GPX type, then the types the system resolves for `gpx` and `fit`) | 23 | 23 §6.18; 12 I-76 |
| `Tracker/Platform/PickedFiles.swift` | `PickedFiles.read(_:) -> [WorkoutFileBytes]` (`@concurrent`; each URL read under its security scope; no `PickedFile`) | 23 (12's import sheet and 09's view model call it) | 23 §6.18 |
| `Tracker/Platform/ImageSession.swift` | `enum ImageSession { static let shared: URLSession }` (URLCache 32 MB / 256 MB), applied once in `AppRootView` with `.asyncImageURLSession(ImageSession.shared)` for avatars and `getBlob` images | 23 | 23 §6.14 |
| `Tracker/Platform/Notifications/AppBadge.swift` | `setBadgeCount(unread)` | 13 | 13 §18 |
| `Tracker/Platform/Background/BackgroundTasks.swift` | `nonisolated enum BackgroundTasks { static let refreshID = "app.ethogram.refresh"; static let healthRefreshID = "app.ethogram.health-refresh"; static func scheduleRefresh(); static func scheduleHealthRefresh() }` (each submits a `BGAppRefreshTaskRequest`) plus the two async handler bodies; it never registers (C-41) | 00 (duties: 02, 03, 13, 20) | 20 `HealthRefresh` scheduling |
| `Tracker/Platform/Health/HealthSync.swift`, `HealthMetric+HealthKit.swift`, `HealthReads.swift`, `HealthWrites.swift`, `HealthMetadata.swift`, `AnchorStore.swift`, `HealthLinkRegistry.swift`, `ObserverAck.swift` (its scheduling with the other refresh in `Platform/Background/`) | HealthKit glue (`nonisolated` types); every read, save and publish passes `HealthGate` (C-84); `HealthLinkRegistry` reads `HealthDeviceState.linkedMetrics()` from the device file synchronously, no `UserDefaults` (25 §9.7) | 20 | 20 §4–§6 |
| `Tracker/Platform/Health/HealthSync+Workouts.swift`, `HealthDeviceFileStore.swift` | `HealthSync`'s `workouts(sport:since:until:cal:)` and `route(of:visibility:)` (the activity type ↔ sport map, a route turned into 09's `WorkoutRoute.storedRoute` inside the call); `HealthDeviceFileStore`, given the name `health-workouts.json`, keeps the workout ledger too (no `HealthWorkoutLedgerFileStore`) | 20 | 20 §7.6 |
| `Tracker/Platform/Health/HealthAccessProbe.swift`, `HealthDeviceFileStore.swift` | `nonisolated struct HealthAccessProbe: HealthAccess`; `nonisolated struct HealthDeviceFileStore: HealthDeviceFile` over `Application Support/health-device.json` (atomic, protected, excluded from backup after each write) | 25 | 25 §9.7 |

**Resources/**: `Tracker/Resources/Assets.xcassets/` (AppIcon, AccentColor,
LaunchBackground, Icons/ = the 21 tracker glyphs from `ios/Tools/export-icons.mjs`),
`Tracker/Resources/Fonts/` (the seven TTFs),
`Tracker/Resources/Licenses/OFL-Gabarito.txt`, `OFL-RethinkSans.txt` (shown by
`AcknowledgementsView`, C-79), `Tracker/Resources/Localizable.xcstrings`,
`Tracker/Resources/PrivacyInfo.xcprivacy` (owner 00, §2, C-80),
`Tracker/Resources/Preview/fixture-*.json` (DEBUG only, generated,
excluded from Release, §3.15). No `AppShortcuts.xcstrings` in v1 (C-82).

**23 §6's views are idiom examples, not files.** `CheckinControls`,
`DailyBars`, `TrendLine`, `ChoiceDistribution`, `ComposerImages`,
`SignInButton`, `StickerPageView`, `TrackerMoreMenu`, `TrackerNameField`,
`RootView` and `SheetHost` show an API's shape; the real views are the files
above (charts are 10's primitives and 12's `ChartPicture`, never a second
Swift Charts set). Only `ImageSession` (§6.14) is real infrastructure and has
its own file.

### 4.4 Widget extension `ios/TrackerWidgets/` (owner 21 unless noted)

| Canonical path | Contents | Proposed as |
|---|---|---|
| `TrackerWidgets/TrackerWidgetsBundle.swift` | `@main struct TrackerWidgets: WidgetBundle` + dependency registration | 21 §3.5 |
| `TrackerWidgets/TrackerWidgetsIntentsPackage.swift` | `nonisolated struct TrackerWidgetsIntentsPackage: AppIntentsPackage` | |
| `TrackerWidgets/Widgets/TodayHabitsWidget.swift` | Today widget + `TodayProvider` | |
| `TrackerWidgets/Widgets/NextCheckinWidget.swift` | owner 11 | 11 §3.9 |
| `TrackerWidgets/Widgets/ChallengeStandingWidget.swift` | owner 13 | 13 §18 |
| `TrackerWidgets/Controls/TimerControl.swift`, `MarkDoneControl.swift` | controls + `nonisolated` providers/state | |
| `TrackerWidgets/Controls/StartCheckinControl.swift` | owner 11 | 11 §14 |
| `TrackerWidgets/LiveActivity/TimerLiveActivity.swift` | `ActivityConfiguration` UI | |
| `TrackerWidgets/Assets.xcassets/` | `WidgetBackground`, `Paper`, `AccentColor` colour sets (`AccentColor` = ink, light `#17161D`, dark `#F2F1F6`, as the app's; the generated widget target sets `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor`, 23 §4.3) | 21 §10.1 |
| `TrackerWidgets/PrivacyInfo.xcprivacy` | the widget's privacy manifest (§2; owner 00) | C-80 |

### 4.5 Xcode test targets

| Canonical path | Owner |
|---|---|
| `TrackerTests/IntentsTests/TrackerIntentsTests.swift` (App Intents Testing) | 21 |
| `TrackerTests/IntelligenceEvals/*.swift` (on-device evals) | 22 |
| `TrackerTests/ViewModels/*Tests.swift` (view-model smoke tests; 12's `RemoteEntriesReaderTests` over a fake PDS: paging, `partial`, offline) | the screen's spec |
| `TrackerTests/Store/AppStoreSupportTests.swift` (StoreKit Testing with `SKTestSession` over `Config/Tracker.storekit`, `.serialized`) | 24 §10.3 |
| `TrackerUITests/ScreenAudit.swift` (the audit each screen's own tests run), `GalleryAuditTests.swift` | 10 |
| `TrackerTests/TrackerMarkTests.swift` (an emoji and any colour, drawn) | 10, 12 |
| `TrackerUITests/AtGroupsUITests.swift` | 13 §6.10 |
| `TrackerUITests/BskyGraphUITests.swift` | 27 §5 |

### 4.6 `TrackerKitTests` (Swift Testing; folders mirror `Sources/`)

| Folder | Suites | Owner |
|---|---|---|
| `Tests/TrackerKitTests/Model/` | `JSONValueTests`, `OrderedJSONTests` (with `negativeZeroReadsAsZero`, 01 §4.2, a pin added at K2.2 wave 3's fold), `JSONByteWriterTests`, `LensRoundTripTests`, `CollectionsTests`, `KindsTests`, `SpacesTests`, `RecordOrderTests`, `RecordBuilderTests`, `LexiconFixtureTests` (C-51: from `URL(fileURLWithPath: #filePath).deletingLastPathComponent()` walk up until a directory holds both `lexicons/` and `ios/`, i.e. six levels, `<repo>/lexicons`; skips only when no ancestor contains `ios/` (outside a repo checkout); records an `Issue` when one contains `ios/` but no ancestor holds `lexicons/`), `AppInfoTests` (`AppInfo` equals `src/constants/app.js`, 01 §6.16), `SourceLintTests` (C-117: the `.none` grep over `Sources/`, found through C-51's walk-up and gated as `LexiconFixtureTests`); 08: `AreaTemplatesTests` | 01, 08 |
| `Tests/TrackerKitTests/Util/Core/` | `JSCalendarTests`, `JSFormatTests` (04); `JSNumberTests`, `JSDateTests` (was `LocalDayTests`), `JSCoercionTests`, `JSCollationTests` (01); `JSTextTests`, `JSLocaleNumberTests`, `FormURLEncodingTests` (06; absorbs 03 `JSEncodingTests`); `TypedNumberTests` (04); `LogSinkTests` (00) | 04, 01, 06, 00 |
| `Tests/TrackerKitTests/Util/` | 01: `ScaleTests`, `SHA256Tests`, `Base32Tests`, `TIDTests`, `RecordKeyTests`, `SpaceURITests`; 04: `DatesTests`, `DurationTests`, `NumMathTests`, `LabelsTests`, `MetricsTests`, `AnalyticsTests`, `RollupTests`, `GameAnalyticsTests` (built, K2.2 wave 1: 39, 42, 21 and 14 tests; the last three in `Util/Analytics/`), `GoalEngineTests`, `GoalFormTests`, `GoalTextTests`, `GoalPaceTests` (built, K2.2 wave 3: 25, 38, 31 and 32 tests, in `Util/Goals/`; `GoalPaceTests` holds 04 §5.20, `check-goal-pace`'s pace rows, and C-237's, `aTodayThatDoesNotParse` pinning `canStartAgain` false as well, a pin added at the fold), `ReadingsTests`, `LevelingTests`, `ReachedTests`, `LevelTextTests`, `SchemesTests` (in `Util/`, though its source is `Model/Schemes.swift`), `PaceTests` (built, K2.2 wave 3: 7 tests), `TimeTrackingTests`, `TimeEntryTests`, `DatasetTests`, `ProjectTests`, `ProjectStepsTests`, `CompletionsTests`, `CricketTests`, `GameTests`, `GameScorecardTests`, `JournalTests`, `CheckinModelTests`, `CheckinStreakTests`, `CheckinFlowTests`, `CheckinFlowMergeTests`, `CheckinSetupTests`, `RemindersTests`, `PushScheduleParityTests`; 05: every suite of 05 §3.1 with `ChartsTests` → `ChartModelsTests` (including `OwnRecordsTests`, and `missingState`/`remoteReadFailure` in `TrackerPageTests`); 06: every suite of 06 §5; 11: `GatePhaseTests`, `SyncWordsTests`, `PathsTests`, `OverlayQueueTests`, `StateToastRuleTests`, `KeyboardRulesTests`, `ThemeTests`, `LevelClaimTests`, `NextCheckinTests`, `CheckinFlowEngineTests`, `CheckinSetupStateTests`, `AuthWordsTests`, `SignInIdentityTests`, `PageTransitionTests` (check-shell's `transitionFor` cases; `publicPageOf`, `signedOutView`, `bootChrome` and `bootShape` join `PathsTests` and `GatePhaseTests`); 03: `AccountListTests`; 07 (in `Util/Measure/`): `UnitsTests`, `UnitsParityTests`, `FiguresTests`, `FigureHelpersTests` (with `statusOptsOverGoalStatus`, K2.2 wave 3), `MeasureRecordTests`, `TrackerMetricsTests`, `MetricFormTests`; 08: `FieldPrivacyTests`, `RowLocksTests`, `PrivateInputsTests` (in `Util/Privacy/`), `AreasTests` (in `Util/Trackers/`); 09 (in `Util/Workouts/`): `WorkoutRouteTests`, `GpxReaderTests`, `FitDecoderTests`, `WorkoutFileTests`, `WorkoutTests`, `WorkoutImportTests`, `WorkoutImportStateTests`; 12: `TrackersViewStateTests`, `NewAreaDraftTests`, `AreaEditTests` (were `FolderSheetDraftTests`), `LineBreaksTests`, `SettingsWordsTests`, `ChartSheetStateTests`, `TrackerSettingsDraftTests`, `CreateTrackerStateTests`, `GoalFormStateTests`, `ConnectionEditorStateTests`, `ConnectionFormStateTests`, `ProjectStepsEditorTests`, `CategoryListEditorTests`, `GameMatchStateTests`, `CricketTurnTests`, `PhotoViewerStateTests`, `ClockWordsTests`, `LoadNoticeTests` (12 §1.5); 14 (in `Util/Trackers/`): `LibraryTests`, `CatalogSearchStateTests`, `LibrarySheetStateTests`; 13: `SettingsRowsTests`, `ThreadGateTests`, `BlockSetTests`, `ActorSearchTests`, `SupportStatusTests`, `ChallengeBoardsTests`; 24: `SupportSheetModelTests` (in `Util/Social/`, 24 §6.8); Atmosphere Groups' (in `Util/Social/AtGroups/`, 06 and 13): `AtGroupsTests`, `AtGroupRosterTests`, `AtGroupRecordsTests`, `AtGroupPolicyTests`, `AtGroupAbilitiesTests`, `AtGroupRolesTests`, `AtGroupJoiningTests`, `AtGroupNoticesTests`, `AtGroupWordsTests`, `AtGroupPageTests`, `AtGroupAdminTests`, `NewAtGroupStateTests`, over `AtGroupsBench.swift`; 27: `BskyGraphTests`; D-37's: `TrackerMarksTests`, `TrackerPickersTests` (05, 12) (each in the subfolder of its source file) | per owner |
| `Tests/TrackerKitTests/Store/` | `OutboxTests`, `OutboxLogTests`, `RetryableTests` (absorbs 03 §5.3), `LoadJournalTests`, `LocalOverlayTests`, `ClockResolutionTests`, `LeakRuleTests`, `MilestoneOpsTests`, `CheckinSetupNormalizeTests`, `AutoEntryDiffTests`, `SnapshotTests`, `EntryWriterTests`, `RunningClockStoreTests`, `DrainLoadTests`, `ResyncTests` and `OwnReadsOnADeviceTests` (C-330), `SingletonTests`, `CheckinDeviceStoreTests`, `ComposeRequestsTests`, `SpaceStoreTests`, `NotificationStoreTests`, `AtGroupStoreTests`, `AtGroupActionsTests`, `AtGroupLeavingTests`, `AtGroupAccountsTests`, `AtGroupMeanwhileTests` (02 §5.13a; `AtGroupDeed.swift` lists what a group can be asked to do), `AtGroupMembersTests` (C-331), `PreviewGroupHostTests`, `PreviewGroupClientTests`, `ReferralStoreTests`, `ReachedRecorderTests`, `SharingStoreTests`, `SmallStoresTests`, `IntentInboxTests`, `HealthOverlayTests` (overlay entries never enqueued or persisted; 25 §9.5 step 3's merge: copied days never counted twice, a manual day wins, held days still show), `HealthPastPassTests`, `HealthPastPicksTests`, `HealthPastDrainTests`, `HealthPastKeptTests` (26 §6.2), `HealthWakeTests` (C-333), `StoreSignOutTests`, `DrainOrderTests`, `PartVersionsTests`, `WriteLedgerTests`, `PartsStoreTests`, `PartsRefusalTests`, `AreasStoreTests`, `ImportStoreTests`, `TrackerWritesTests`, `UnitsViewerTests`, `AccountsStoreTests`, `LaunchAheadOnADeviceTests` (C-332), `ConnectedSyncTests` (02 §5.20: `syncConnectedTracker` over the store, and P10's `syncLibraryCount` rows; `AutoEntryDiffTests` keeps the pure diff), `SharedSourceTests` (02 §2.11: a source read once for several trackers, and counts asked for meanwhile); `EntryWriterTests` includes the case "an edit keeps `createdAt` and never writes `updatedAt`" (01 correction 10); 13: `AppViewTrustTests`, `SocialCachesTests`, `ChallengeListModelTests`, `ChallengeBoardModelTests`, `GroupRowsModelTests`, `AtGroupsListModelTests`, `AtGroupPageModelTests`, `AtGroupSpacesTests`, `AtGroupSheetModelsTests`, `AtGroupRolesModelTests`, `AtGroupRulesModelTests`, `AtGroupInvitesModelTests`, `NewAtGroupModelTests`, `LevelingModelTests`; 24: `SupportModelTests` (new, 24 §10.1); 25: `HealthDeviceStoreTests` (25 §9.6 D6: a failed read holds writes until `reload()`); 14: `LibraryStoreTests` (14 §5.4); 27: `BskyGraphStoreTests`, `BskyGraphModelTests`, `BskyBlocksInGroupsTests` | 02, 13, 14, 24, 25, 27 |
| `Tests/TrackerKitTests/Net/` | `BFFClientTests`, `LaunchAheadClientTests` (C-332), `PostgRESTQueryTests`, `AppViewClientTests`, `IdentityTests`, `CallbackQueryTests` (03 §5.16), `WriteAccessTests` (03 §5.17), `BFFGroupsTests` (03 §5.6a), `OwnRepoReaderTests` and `OwnReadsTests` (03 §3.5a) | 03 |
| `Tests/TrackerKitTests/Services/` | `TrackerServiceTests` (absorbs 01 §6.15), `SpaceServiceTests`, `ConnectionServiceTests`, `PostServiceTests`, `BskyFriendsServiceTests`, `FeedServiceTests`, `ChallengeServiceTests`, `SocialServicesTests` (+ 24 §10.1's `SupporterService` cases: `appAccountToken`, `verifyAppStore`, `sources`), `ReminderPlannerTests` (was `ReminderMathTests`), `IdentityServiceTests` (03 §5.13a), `ImageServiceTests` (05), `WorkoutFileReaderTests` (09), `CatalogServiceTests`, `LibraryServiceTests` (14 §5.2, §5.3), `AtGroupServiceTests`, `AtGroupPicturesTests` (03 §5.6a), `BskyGraphServiceTests` (27) | 03, 05, 09, 14, 27 |
| `Tests/TrackerKitTests/Design/` | `ContrastTests` (+ the iOS-only `l.mark` on `sunken`, C-191), `ChartGeometryTests`, `A11yTextTests`, `StepValueTests`, `ScrollEdgeStateTests` (10 §13), `CustomColorTests` (10 §3.3.1); `TokenOracle.swift` (generated by `ios/Tools/export-tokens.mjs`; not a suite) | 10 |
| `Tests/TrackerKitTests/Health/` | `HealthLogicTests` (20); `HealthConsentTests.swift` with the suites `HealthPolicyTests`, `HealthGateTests`, `HealthLinkFlowTests`, `HealthWordsTests`, `HealthDeviceStateTests`, `HealthReviewTests`, `HealthJoinConsentTests` (25 §9.6's vectors); `HealthPastTests`, `HealthPastWorkoutTests` (26 §3's tables); `HealthWorkoutTests.swift` with the suites `HealthWorkoutKeyTests`, `HealthWorkoutPlanTests`, `HealthWorkoutLedgerTests`, `HealthWorkoutViewTests` (20 §11) | 20, 25 |
| `Tests/TrackerKitTests/Intents/` | `IntentFacadeTests`, `WidgetSnapshotTests`, `IntentLoggingTests` (21 §7.1, §7.12) | 21 |
| `Tests/TrackerKitTests/Intelligence/` | `LogValidationTests`, `QuickParseTests`, `IdeaSpecTests`, `WeekFactsTests`, `ChartFactsTests`, `CopyStyleTests` | 22 |
| `Tests/TrackerKitTests/Support/` | `MockTransport.swift`, `FakeRepoAgent.swift`, `FakeStoreServices.swift` (built on TrackerKit's `PreviewStoreServices`), `GroupBackend.swift` (03: `/groups/*` and the hosts behind it in memory, and `GroupRig`), `GroupStoreRig.swift` (02: an `AtGroupStore` over it), `AtGroupPageRig.swift`, `AtGroupSheetRig.swift` (13: that store in a `SocialWorld`), `PreviewGroupAnswers.swift`, `SpaceLeak.swift` (`namesASpace`, C-290), `MemoryOutboxLog.swift`, `MemoryInboxFile.swift`, `SequenceIDSource.swift`, `Fixtures.swift` (`Fixtures.folder`, `url(_:)`, `data(_:)`, `fileNames()`), `Lexicons.swift` (01: C-51's reader, the maximal example of every record and def, the lens property tables; shared by `LensRoundTripTests` and `LexiconFixtureTests`) (helpers; not suites) | 03, 02, 01 |
| `Tests/TrackerKitTests/Fixtures/` | JSON fixtures written by `ios/Tools/export-trackerkit-data.mjs` from `scripts/preview/fixture.mjs` and the check-script fixtures (05 §4.2 step 0, OQ17; committed JSON, never hand-typed) plus `README.md` (§1.2). Built: `models-fixture.json`, `preset-fields-london-2026-10-18T2020.json`, `preview-utc-2026-10-18T2020.json`, `preview-london-2026-10-18T{0900,1400,2020,2040,2114}.json`, `preview-space-london-2026-10-18T2020.json`, `landing-weeks-london.json`, `custom-colours.json` and `tracker-marks.json` (D-37), and the routes part's (S0.8): `WorkoutFiles/samples/` (4 files), `WorkoutFiles/encoded/` (61), `WorkoutFiles/import/` (4), `workout-files.json`, `route-tracks.json` and `workout-import.json` (C-149, C-178; 09 §5) | 02, 05, 09 |
| `Tests/TrackerKitTests/` (top level) | `PackageTests` (S0.2, S0.4, S0.8: both resource folders are bundled and hold the generated JSON; the workout files are bundled as `workout-files.json` and `workout-import.json` describe them, with 09 §5's sample and 5.2.3 layout bytes; the route fixtures decode exactly) | 00 |

Test environment (04 §3.1, 05 §3.1): every suite pins
`JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)` and
`Locale(identifier: "en_US")` unless a vector names another zone or locale;
date-word assertions keep the benches' tolerant patterns (Linux and Darwin ICU
differ in punctuation). 14's six suites pin `America/Los_Angeles` and
`NOW = cal.make(2026, 11, 17, 18, 30)`, `check-library`'s own zone (under
London two of its rows read another day; 14 §5.0).

Zone data differs by platform: Foundation on Linux carries tzdata 2025b
(`TimeZone.timeZoneDataVersion` under Swift 6.4.1), behind Node 22's 2026e,
the vectors' source. An hourly sweep of the 443 zone ids Foundation names,
1900 to 2030, finds these offsets differ: `Africa/Casablanca` and
`Africa/El_Aaiun` from 2026-09-20 (UTC+0 in 2026e; UTC+1 in Linux
Foundation outside Ramadan); `America/Vancouver`, `Edmonton`, `Inuvik`
and `Winnipeg` each winter from 2026-11-01 (2026e keeps their summer
offsets all year; 04 §2.12.1); `Europe/Chisinau` for an hour at each clock
change from 2022; `Europe/Dublin` from 1925-09-20 to 1925-10-04;
`Asia/Tehran` on 26 and 27 May 1979; `America/Bogota` on 2 and 3 May
1992; `America/Tijuana` in 1953 and 1961 to 1975 (daylight time in 2026e
only); and the links to them Foundation also names (`America/Yellowknife`,
`Rainy_River`, `Santa_Isabel`). A suite pins a vector whose answer turns
on one of those offsets only by `TimeZone.timeZoneDataVersion`, as
`DatesTests.stampDayRows` pins Casablanca's 23:30Z on 1 October 2026
(04 §5.12): Node and Linux read it differently, and Darwin carries zone
data of its own. No other suite through K2.2 wave 3 pins one: wave 3's
zones (London, Santiago, Havana, Lord Howe, New York, Auckland) are not
among them.

### 4.7 Outside `ios/`: backend, SQL, web and docs (paths from the repo root)

The port changes the server in two places only: the native redirect (S0.5)
and App Store supporters (S0.7). A third change since is the web's and iOS's
alike: Delete account (C-258), `sql/028_account_deletion.sql`,
`backend/api/account/delete.js` with its libraries, and the consumer's
accounts that leave (`docs/design/account-deletion.md`). The lexicons, the AppView tables other than
the supporters', the consumer and every other endpoint are reused unchanged.
Health needs no server change (25 has no SQL: copied figures are ordinary
`auto` entries). Books and Films (P10, 14) need none from the port either:
#176 added Bookhive's and Popfeed's collections to the web's
`backend/lib/scopes.js#INTEGRATIONS` (declared in the client metadata,
never registered), so the app's step-up to them goes through the same
`/oauth/step-up` as the web's (03 §2.4); their records are read and written
on the account's own server, and the catalogue searches go to Bookhive and
Wikidata, not the backend.

| Path | New or changed | Contents | Owner | Item |
|---|---|---|---|---|
| `backend/lib/config.js` | changed | `NATIVE_HTTPS_REDIRECTS` (the claimed https callback, the one to use) and `NATIVE_REDIRECT_URIS` (the scheme, the fallback), read by `parseNativeHttpsRedirects` and `parseNativeRedirects`; `nativeRedirectKind`, `allowedNativeRedirects`, `isAllowedNativeRedirect`, `isAllowedRedirect`, the opaque-origin guard in `isAllowedFrontend` (C-135) | 03 §2.5 | S0.5 |
| `backend/api/oauth/login.js`, `callback.js`, `step-up.js`, `backend/lib/oauth-client.js` | changed | `isAllowedRedirect` in all three; a scheme sign-in asks for the consent page (`prompt=consent`) and is refused with 400 `NATIVE_CONSENT_UNSUPPORTED` when the account's server doesn't list it (`promptValuesFor`); the native error redirect from the library's `appState` (`stateOfDenial`, `nativeRedirectIn`); replay; redirects are 307 | 03 §2.5 | S0.5 |
| `backend/scripts/check-native-auth.mjs` | new | 03 §5.15's checks: 262 | 03 | S0.5 |
| `backend/api/groups/[action].js`, `backend/lib/group-oauth.js`, `backend/scripts/check-groups.mjs` | changed | a sign-in as a group may come back to a listed native address; `login` answers the address the trip will end at (C-291) | 03 §2.5 | 2026-12-28 |
| `backend/env.example` | changed | `NATIVE_HTTPS_REDIRECTS` first, then `NATIVE_REDIRECT_URIS=app.ethogram://oauth/callback` (S0.5, C-15, C-135); the `APPSTORE_*` block of 24 §5.2 (S0.7) | 03, 24 | S0.5, S0.7 |
| `sql/027_supporters_apple.sql` | new | private `trackerapp_supporter_entitlements` (Stripe, App Store and Patreon rows), `trackerapp_appstore_accounts`, `trackerapp_appstore_notifications`; `trackerapp_supporters` becomes a public view of current supporters only (`did`, `status` always `'active'`; anyone else absent) and 016's table is kept as `trackerapp_supporters_016` (a record of its rows, not a rollback path); the ordered write path `trackerapp_apply_entitlement(...)` and the only other write, `trackerapp_claim_entitlement(...)`, which fills an unclaimed App Store purchase's DID and nothing else (a verify's claim; both service role only) | 24 §5.3 | S0.7 |
| `backend/lib/supporters.js`, `appstore.js`, `appstore-db.js`, `apple-roots.js` | new | the union rule, the ordered merge and the claim (`isActiveNow`, `supporterUnion`, `mergeEntitlement`, `claimEntitlement`, `stripeCustomerOf`, `readSupport`); Apple config, verifiers (Production falls back to Sandbox on `INVALID_ENVIRONMENT`, and for a notification also on `INVALID_APP_IDENTIFIER`), claim and owner rules (`entitlementFromApple`, `claimFor`, `ownerFor`); the two App Store tables (`liveAppleDb`); Apple Root CA - G3 embedded | 24 §5.4–§5.6 | S0.7 |
| `backend/api/appstore/account-token.js`, `verify.js`, `notifications.js` | new | the three endpoints (BFF session for the first two; App Store Server Notifications V2, de-duplicated by `notificationUUID`) | 24 §5.7 | S0.7 |
| `backend/lib/stripe.js`, `backend/api/stripe/webhooks.js`, `status.js`, `create-portal-session.js`, `create-checkout-session.js` | changed | Stripe onto entitlements; the webhook applies nothing without `STRIPE_WEBHOOK_SECRET` (503); `status` gains `sources` and `appStoreConfigured`; checkout is session-bound and takes `plan` only | 24 §5.8 | S0.7 |
| `backend/scripts/check-appstore.mjs`, `backend/package.json` | new, changed | 219 checks (184 as first built; PR #174's review added the claim and 027's text checks); `@apple/app-store-server-library` `^3.1.0`, `"check:appstore"`, and `"check"` runs check-push, check-native-auth and check-appstore | 24 §5.10, §5.1 | S0.7 |
| `src/hooks/useSupportInfo.js`, `src/screens/settings/SettingsRows.jsx`, `src/services/supporterService.js`, `scripts/check-referrals.mjs` | changed | the web's App Store supporter line (no `Manage your support` for an App Store-only supporter, `appStoreOnly`), `startCheckout` posting `{ plan, session_token }`, and their check cases (check-referrals: 22); since PR #174's review the sheet's choice is `supportSheetChoice` (`Manage your support` while a Stripe plan counts and Stripe is offered, else `Manage on Patreon` for a Patreon supporter with a link) | 24 §5.9 | S0.7 |
| `scripts/preview/flags.mjs`, `shoot.mjs`, `socialFixture.mjs`, `scripts/preview/README.md`, `scripts/check-preview-social.mjs` | changed | the harness's `--stripe appstore` | 24 §5.9 | S0.7 |
| `docs/SUPPORTERS.md`, `backend/README.md`, `docs/design/data-map.md` §3.11, `docs/SETUP.md`, `CLAUDE.md`, `src/constants/legal.js` | changed | the App Store section; "what supporters get" is the badge only; `fetchSupportInfo`'s `sources`; 027 in the deploy steps; the App Store lines of the privacy page, `POLICY_DATE` December 17, 2026 (main had December 16 without them) | 24 §11.3 | S0.7 |

Deploy order for S0.7 (24 §5.11): deploy the backend first (ahead of the
web's merge where an older backend is live with Stripe on: both Vercel
projects build from `main`), then right after it is live (minutes, not
hours) run 027's BEFORE APPLYING query and apply `sql/027`; once it has
run, 016 can't be run again, and the backend from before 027 never runs
again (no rollback past it: fix forward). The other order, or the old
backend after 027, loses Stripe events (the old webhook answers 200 on a
failed upsert into the view). `APPSTORE_SANDBOX_BADGES=true` only on a
backend with its own Supabase project (24 §5.2). S0.5 and S0.7 are built
and deployed (#174's merge, 2026-12-17), and 027 was applied minutes
after the backend went live (24 §5.11's state); neither has its settings
yet (S0.5's native redirects, S0.7's `APPSTORE_*`), so both are dormant.

The committed Node generators in `ios/Tools/` (§1.1) are listed here too,
since no Swift target holds them (paths from the repo root):

| Path | New or changed | Contents | Owner | Item |
|---|---|---|---|---|
| `ios/Tools/README.md` | new | what each tool writes and what to re-run it after | the tools' owners | S0.4 |
| `ios/Tools/export-trackerkit-data.mjs` | new | `Resources/{emojis,onboarding-presets}.json`, `Tests/TrackerKitTests/Fixtures/*.json` and its `README.md`, `Tracker/Resources/Preview/fixture-*.json` (C-57); its routes part (C-178), the `WorkoutFiles/` files and three JSONs. Rerun at `7ad3c23` (committed with K2.2 wave 1, `cbf4c1d`): #176's `film` glyph rewrote two rows of `preset-fields-london-2026-10-18T2020.json` (`film-log` and `film-count` wear `film`), and a second run writes nothing; at `d56a583` (#179's GPX scanner) it writes nothing either (86 files, 0 written) | 05 | S0.4; S0.8 (09 R0) |
| `ios/Tools/models-fixture.mjs` | new | the verbatim copy of `check-tracker-models.mjs`' module-local fixture, imported by the export (C-57) | 05 | S0.4 |
| `ios/Tools/export-collation.mjs` | new | the `GENERATED` block at the end of `Util/Core/JSCollation.swift`, read from Node's `Intl.Collator('en')` (01 §4.14, C-19) | 01 | K1.1 |
| `ios/Tools/export-tokens.mjs` | new | `DesignTokens/NeutralTokens.swift`, `LabelTokens.swift` and `Tests/TrackerKitTests/Design/TokenOracle.swift`, from `tokens.css`, `check-tokens.mjs` (its code, pairs and `--verbose` output) and `theme.js`' `PAGE_COLORS` (10 §3.2–3.3, §3.7) | 10 | K1.4 |
| `ios/Tools/export-icons.mjs` | new | `icons.jsx` → `Assets.xcassets/Icons/` (10 §7; `film` with the rest) | 10 | S0.4 |
| `ios/Tools/routes-fixture.mjs`, `workout-import-fixture.mjs`, `route-walks.mjs` | new | verbatim copies of the builders inside `check-routes.mjs` and `check-workout-import.mjs`, and 09 §5.1.12's seeded walks, for the export's routes part (C-149) | 05 | S0.8 (09 R0) |

---

## 5. Rename table (spec-local name → canonical)

Apply mechanically; a name not listed keeps its spec's spelling. A local
name marked JS is the web's, mapped to the Swift name its spec settles, for
readers of the JS; specs may keep citing the JS name ("09 `workout.rowFigure`").

| Spec | Local name | Canonical |
|---|---|---|
| all | `XModel` app-target `@Observable` view model (12, 13, 11, 22) | `XViewModel` (C-25); TrackerKit `…Model` value types and the shared TrackerKit observables of §4.1 `Store/` (`LevelingModel`, `ChallengeListModel`, `ChallengeBoardModel`, `GroupRowsModel`, `GroupBoardModel`, `SupportModel`) keep their names |
| all | `CheckIn…` in type and member names (21: `CheckInEntity`, `CheckInQuery`, `CheckInSnapshot`, `StartCheckInIntent`, `checkIns()`, `nextCheckIn(now:)`) | `Checkin…` (`CheckinEntity`, `CheckinQuery`, `CheckinSnapshot`, `StartCheckinIntent`, `checkins()`, `nextCheckin(now:)`) |
| all | `now: Date = Date()`, `cal: JSCalendar = .current`, `calendar: JSCalendar = .current`, `locale: Locale = .current` defaults in TrackerKit | parameters without defaults, labels `now:`, `cal:`, `locale:` (C-31) |
| all | `timeZone:` parameter beside a calendar | `cal:` (the `JSCalendar` carries the zone) |
| all | `Int64` record numbers (`logNumber(value:)`, `editDay(value:)`, `stepCounter(delta:)`, `CounterResult.value`, `ReminderMoment.at`) | `Int` |
| all | `visibility: String`, `mode: String?`, `result: String?`, `substrate: String` on write APIs | the 01 enum (`TrackerVisibility`, `Engagement?`, `GameResult?`, `Substrate`) (C-7) |
| all | `JSONObject` parameters/results where a 01 lens exists (goal, share config, connection, schedule, check-in def, milestone, field values, round, images) | the lens (`Goal`, `ShareConfig`, `ConnectionConfig`, `CheckinSchedule`, `CheckinDef`, `Milestone`, `[FieldValue]`, `GameRound`, `[EntryImage]`) (C-7) |
| 01 | `RecordRef<V>`, `TrackerRef` struct, `.value` lens | `RepoRecord` (aliases kept), `.tracker` / `.entry` / `.lens(V.self)` |
| 01 | `HasRecordValue` | removed (comparators take `RepoRecord`) |
| 01 | `Visibility` (lexicon enum `public`/`unlisted`) | `TrackerVisibility` (SwiftUI exports `Visibility`; C-25) |
| 01, 05, 06 | `TrackerDestination` (01), `KindID` (05), `ProfileTab` (06) without `Codable` | declare `Codable` in the declaring file (route payloads, §3.14) |
| 01 | `RepoClient` | `RepoAgent` |
| 01 | `FetchedRecord`, `PutRecordResult`, `ListRecordsPage` | `GetRecordOutput`, `WriteOutput`, `ListRecordsOutput` (+ `ListedRecord`) |
| 01 | `XRPCErrorInfo`, `errorName` | `XRPCError`, `code` |
| 01 | `TrackerServiceError.unknownSubstrate` | removed (unreachable with a closed `Substrate`) |
| 01 | `TrackerService(client:clock:)`, `fields: RecordPatch` on create | 03's `TrackerService(agent:ids:clock:)`; create takes `fields: JSONObject`, update takes `patch: RecordPatch` |
| 01 | `ProjectWriteQueue` | `ProjectWriteChain` |
| 01 | `opKey(did:collection:rkey:space:)` | `OutboxOp.key(did:collection:rkey:space:)` |
| 01 | `canReference`, `namesSpace`, `inferSpace`, `parentURIFields` (in `SpaceURI.swift`) | `LeakRule.canReference`, `.namesSpace`, `.inferSpace`, `.parentURIFields` |
| 01 | `TrackerRef.spaceURI` | `RepoRecord.spaceURI` |
| 01 | `LocalDay.string(from:timeZone:)`, `JSDate.parse(_:timeZone:)` | `LocalDay.string(from:cal:)`, `JSDate.parse(_:cal:)` |
| 01 | `clampCodePoints`, `jsSlice`, `utf8Equal` (`JSString.swift`) | `JSText.scalarPrefix`, `JSText.utf16Prefix`, `JSText.utf8Equal` |
| 02 | `JSONValue.int(Int64)` | `.int(Int)` |
| 02 | `RepoRecord.uri: String?`, stored `substrate` | `uri: String` (always set), `collection` stored, `substrate` computed |
| 02 | `typealias RecordPatch = [String: PatchValue]` | `struct RecordPatch` (dictionary-literal compatible) |
| 02 | `SessionConflict.Session` | `SessionConflict.Stop` (04) |
| 02 | `HapticKind` | `HapticIntent` |
| 02 | `StoreClock.calendar: Calendar` | `StoreClock.cal: JSCalendar` (+ `locale`) |
| 02 | `CheckinDeviceStore.Settings`, `.Window` | `CheckinDevice`, `CheckinWindow` (04) |
| 02 | `ComposePayload` | `SharePayload` (06) |
| 02 | `ConnectionDiff` (`Store/Pure/ConnectionDiff.swift`) | `AutoEntryDiff` (`Store/Pure/AutoEntryDiff.swift`) |
| 02 | `quickLog() -> QuickLogLayout`, `saveQuickLog(_: QuickLogLayout)` | `-> QuickLogState`, `(_: QuickLogState)` (05) |
| 02 | `seedOnboarding(items:groups: [SeedGroup])` | `seedOnboarding(items: [SeedItem], groups: [FolderDef])` (05) |
| 02 | `StoreBootstrap` | `AppContainer` |
| 02 | `ios/Tracker/App/Router.swift` | `App/AppRouter.swift` |
| 02, 03 | `jsTrim`, `jsTrimEnd`, `collapseWS` | `JSText.trim`, `JSText.trimEnd`, `JSText.collapseWS` |
| 03 | `TrackerNS.ns`, `TrackerCollections.<name>`, `TrackerCollections.collection(for:)`, `TrackerCollections.substrates` | `trackerNS`, `TrackerCollection.<case>.nsid`, `substrate.collection.nsid`, `Substrate.order` |
| 03 | `todayLocalDate(_:calendar:)` | `cal.dayKey(_:)` |
| 03 | `TrackerSort.byNewest/byEntryTime/byOccurrence/stableSorted` | free `byNewest`, `byEntryTime`, `byOccurrence`, `Array.stableSorted(by:)` (01) |
| 03 | free `stripLinkedDone`, `projectPercent` | `RecordBuilders.stripLinkedDone`, `RecordBuilders.projectPercent` |
| 03 | `mutateProject(… (JSONObject) -> JSONObject?)` | `mutateProject(… @escaping @Sendable (inout TrackerValue) -> Void)` |
| 03 | `Engagement` (struct, `loadEngagement`) | `EngagementCounts` |
| 03 | `FeedItem` placeholder | 06's `FeedItem` |
| 03 | `SampleFields.fields: [FieldPath]`, `sample: JSONValue?` | `[SamplePath]` (05), `OrderedJSON?` |
| 03 | `ReportSubject`, `ReportSubjectType` | 06's `ReportSubject`, `ReportType` |
| 03 | `ReminderMath.*`, `ReminderMath.LCG`, `ReminderKind`, `ClockWindow`, 03's `ReminderSchedule`, `ReminderMoment`, `ReminderInputError` | `CheckinModel`, `CheckinPRNG.LCG`, `String` kind, `CheckinWindow`, 04's `ReminderSchedule`, `CheckinSlot.at`, dropped (C-11) |
| 03 | `reminderText(_:)` | `Reminders.notificationTitle(_:)` (04) |
| 03 | `JSEncoding.encodeURIComponent`, `.formComponent`, `.formQuery(_:)`, `.formQuery(pairs:)` | `URIComponent.encode`, `FormURLEncoding.encode`, `FormURLEncoding.query(items:)`, `FormURLEncoding.query(items:)` with `.string` values |
| 03 | `AppConfig.oauthCallbackURL` default `tracker://oauth/callback` | `app.ethogram://oauth/callback` |
| 03 | `Platform/ReminderCenter.swift` | `Platform/Notifications/ReminderCenter.swift` |
| 03 | `ReminderMathTests`, `JSEncodingTests` | `ReminderPlannerTests`, `FormURLEncodingTests` |
| 03 | `SupporterService.checkoutURL`, `.portalURL`, `.patreonURL`, `.stripeEnabled`; `AppConfig.patreonURL`; `Platform/SupportLinks.swift`; `TrackerPatreonURL` / `TRACKER_PATREON_URL` | removed (24 §6.6; C-91, C-93) |
| 04 | `LabelID` | `TrackerLabel` |
| 04 | `CheckinLCG` (04 §3.11 body) | `CheckinPRNG.LCG` (the one LCG, §3.16) |
| 04 | `FeedItem` (the `Readings` placeholder struct) | 06's `FeedItem` |
| 04 | `TrackerLabels.colorIdOf(_:) -> String` | `TrackerLabels.colorIdOf(_:) -> TrackerLabel` |
| 04 | `CheckinModel.occurrenceRkey`, `CheckinModel.isValidCheckinId` | free `occurrenceRkey(checkinId:date:n:)`, `isValidCheckinId(_:)` (01) |
| 04 | `JSFormat.relativeTime(_:now:locale:timeZone:)`, `timeLabel(_:locale:timeZone:)`, `DateWords(locale:timeZone:)` | `…cal:` forms |
| 04 | `JSCalendar.init(timeZone: TimeZone = .current)` | no default |
| 05 | `CatalogPreset` | `PresetTile` (01) |
| 05 | `Util/Connections/Connection.swift` | `Util/Connections/Connections.swift` (file name taken by `Model/Defs/Connection.swift`) |
| 05 | `CatchUpCard` (HomeModel) | `CatchUpCardModel` (the app's `Screens/Home/CatchUpCard` is the view) |
| 05 | `TrackerContext` | `ProjectContext` (04) |
| 05 | `FilterOp` | `ConnectionFilterOp` (01) |
| 05 | `TrackerGlyph.colorId(of:)`, `ColorSource` | `TrackerLabels.colorIdOf(_:)` (removed from `TrackerGlyph`) |
| 05 | `Drafts.clampText(_:graphemes:bytes:)` | `JSText.clampText(_:graphemes:bytes:)` |
| 05 | `GoalScope` (TrackerPage `day week month`) | `PageGoalScope` (01 owns `GoalScope` `current overall`) |
| 05 | `LevelCard` (YouSettings model) | `LevelCardModel` (10's `LevelCard` is the view) |
| 05 | `Charts` namespace, `Util/Boards/Charts.swift` | `ChartModels`, `Util/Boards/ChartModels.swift` (`Charts` is Apple's module name) |
| 05 | `TrackerIdea` (firstRunIdeas row) | `FirstRunIdea` (22's `@Generable TrackerIdea` keeps the name) |
| 05 | `Format`, `Duration`, `Goals` (dependency names) | `JSFormat`, `DurationText`, `GoalEngine` |
| 05 | `ImageService.init(repo:resolver:)`, `DidResolver` | `init(agent:identity:)`, `IdentityResolver` |
| 05 | `ExportData.trackerJson`, `filename(for:)` | `ExportData.trackerJsonFile(_:_:now:)` (names built inside the `*File` functions) |
| 05 | `ConnectionPreviewResult` | `ConnectionPreview` (03) |
| 05 | `PrivacySentence` (TrackerPageLog) | `PrivacySentence` (04, one type) |
| 05 | EntryActions toast closure `(String, ToastKind, Double?, ToastAction?)` | `(String, ToastKind, Duration?, ToastAction?)`; `EntryDeleteActions` is `@MainActor` |
| 05 | `TrackerDraftModel` (OQ14) | `NewTrackerViewModel` and `TrackerSettingsViewModel` (app), each holding a `TrackerDraft` value |
| 06 | `FeedCard` (FriendsFeed model) | `FeedCardModel` (10's `FeedCard` is the view) |
| 06 | `NoteInput` (GroupsNotes) | `ChallengeNoteInput` (10's `NoteInput` is the view) |
| 06 | `TileQuote` (FriendsProfile model) | `TileQuoteModel` (10's `TileQuote` is the view) |
| 06 | `Rollup.rollupAstsFor`, `Rollup.astVars`, static `DatasetSchema.fieldDisplay` | `DatasetSchema.rollupAsts`, `Rollup.vars`, instance `fieldDisplay` (04) |
| 06 | `TrackerDraft.clampText`, `TrackerDraft.buildFields` (`-> JSONObject?`) | `JSText.clampText`, `Drafts.buildFields(_:now:system:) -> JSONObject` (05) |
| 06 | `SpaceGateInput.init(_ store: SpaceStoreSnapshot)` | `SpaceStore.gateInput: SpaceGateInput` (02 adds it; `SpaceGateInput` gets a public memberwise-style init) |
| 06 | `ShareBoard(dashboard: Dashboard …)` instances | `ShareBoard` static functions taking `board: DashboardRef`, `widgets: [WidgetRef]`, `now:`, `cal:`, `locale:` (05's `Dashboard` is a namespace) |
| 06 | `JSLocaleNumber.plain` | `JSFormat.formatNum` |
| 06 | `JSText.string` | `jsString` |
| 06 | `AppViewState { dark, unknown, live }` | `+ offline` |
| 06 | `PersonRef { handle, name }` | `+ did, avatar` |
| 10 | `ios/TrackerKit/…` | `ios/Packages/TrackerKit/Sources/TrackerKit/…` |
| 10 | `QueueItem(id:name:color:state:reading:onSelect:selectLabel:)` (the `CheckinQueue` row) | `CheckinQueue.Row` (04's TrackerKit `QueueItem` keeps the name) |
| 10 | `labelOf(_:) -> TrackerLabel` (grey fallback), `TrackerKit/Labels/TrackerLabel.swift` | `TrackerLabels.colorIdOf(_:)`, `Util/Labels.swift` |
| 10 | `glyphNameFor(tracker:kind:) -> ConceptIconName`, `ConceptIconName`, `colorIdOf(tracker:)` | `TrackerGlyph.name(for:kind:) -> GlyphName`, `GlyphName`, `TrackerLabels.colorIdOf(_:)` |
| 10 | `DesignSystem/Overlays/ToastCenter.swift` (app-side) | TrackerKit `Store/ToastCenter.swift` |
| 10 | `App/RootView.swift` | `App/AppRootView.swift` + `AppShell` and `PlaceTabs` (C-14) |
| 10 | `.navigationSplitViewColumnWidth(232)` | `(min: 220, ideal: 232, max: 260)` (11) |
| 11 | `AuthModel` | `AuthSession` (03) |
| 11 | `SyncState` | `SyncStatus` (02) |
| 11 | `CheckinDevice` used as the store | `CheckinDeviceStore` (02) |
| 11 | `OnboardingStore.open()` | `OnboardingState.show()` (02) |
| 11 | `TrackerStore.setBskyComposeHandler` | `ComposeRequests.setHandler` |
| 11 | `ToastCenter.push(message, type:, ttl:, action: (label, handler)?, dismissible:)` | `push(_:_:ttl:action:dismissible:)` (§3.12) |
| 11 | `ReminderScheduler` | `ReminderCenter` + `LocalReminderPlanner` |
| 11 | `userInfo["path"]` | `userInfo["url"]` |
| 11 | `IdeaShape` (`@Generable`, app target) | 22's `TrackerIdea` (TrackerIntelligence); TrackerKit `IdeaShape` is 22's plain mirror |
| 11 | `AppRoute.activity(did:rkey:)` | `.activity(uri:)` |
| 11 | `FlowRoute.newTracker(step:)`, `.checkin(id:start:)`, `.checkinDone(id:rkey:last:)`, `.newChallenge(hint:)` | `.newTracker(step:kind:startIn:)`, `.checkin(id:)`, `.checkinDone(id:rkey:)`, `.newChallenge` (seeds in `RouteHints`) |
| 11 | `paths: [Place: NavigationPath]` | `homePath`, `trackersPath`, `friendsPath`, `youPath: [AppRoute]` |
| 11 | `store.initTrackers(agent:did:handle:)` | `store.initialize(did:handle:)` |
| 11 | `Screens/Shared/TrackerGlyph` (view) | `TrackerGlyphView` |
| 11 | `TrackersView` (route table) | `TrackersScreen` (12) |
| 11 | `ClockWords` (elapsed and duration formatters) | `Clocks.elapsedSeconds`, `A11yText.formatElapsed`, `DurationText.formatDuration`, `.formatDurationPadded` (`ClockWords` is 12's toast words) |
| 11 | `Labels.colorId(of:)` | `TrackerLabels.colorIdOf(_:)` |
| 11 | `ImagePrep` (TrackerKit) | app `Platform/ImagePrep.swift` |
| 11 | `Haptics.tap()` | `Haptics.fire(.light)` |
| 11 | `ComposerModel`, `FirstRunModel`, `CheckinSession` | `ComposerViewModel`, `FirstRunViewModel`, `CheckinSessionViewModel` |
| 11 | `StartCheckinIntent`, `LogTrackerIntent`, `StopClockIntent`, `OpenHomeIntent` | `StartCheckinIntent`; `LogTrackerIntent` dropped (spoken values go through the typed `LogValueIntent`, `MarkHabitDoneIntent`, `AddNoteIntent`, `StartTimerIntent`; `OpenTrackerIntent` opens the page, `.tracker(uri:, suffix: nil)`; no intent opens the log sheet); `StopTimerIntent`; `OpenHomeIntent` dropped (launching the app opens Home) |
| 11 | `CheckinSetupModel` | `CheckinSetupViewModel` (`Screens/Checkins/`) |
| 11 | `Progress` (primitive name) | `SegmentedProgress` (10) |
| 12 | TrackerKit `Trackers/`, `Forms/`, `Boards/`, `Lists/`, `Datasets/`, `Projects/`, `Games/`, `Time/`, `Sharing/`, `Social/`, `Spaces/`, `Moderation/`, `Export/`, `Emoji/`, `Connections/` paths | `Util/…` paths of §4.1 |
| 12 | `Time/Clock.swift`, `LastClockStore`, `ArmedClock`, `armedClockTracker` | `Util/Time/ClockMemory.swift`: `ClockMemory`, `Clocks.armedClockTracker` |
| 12 | `OneTap.oneTapFor(tracker, entries, running)` | `OneTap.action(for:entries:running:now:cal:)` |
| 12 | `ToastCenter.push(message, tone:, ttl: seconds, action:)` | §3.12 |
| 12 | `OnboardingCenter.open()` | `OnboardingState.show()` |
| 12 | app `TrackersViewState.swift` (`@Observable`) | TrackerKit `TrackersViewState` (value) held by `TrackersListViewModel` |
| 12 | `ChartDraft` (sheet state machine) | `ChartSheetState` (05 owns `ChartDraft`, the draft value) |
| 12 | `ChartDraftModel` | `ChartSheetViewModel` (not `ChartDraftViewModel`) |
| 12 | `FlowRoute.newTracker(step: FormStep)` with `step: .all` | `.newTracker(step: NewTrackerStep, kind:, startIn:)` (§3.14) |
| 12 | `PreviewModel` (useTrackerSettingsPreview) | `SettingsPreviewViewModel` |
| 12 | `GoalFormModel` (useGoalForm, app) | `GoalFormViewModel` (04 owns TrackerKit `GoalFormModel`) |
| 12 | `PublicRecordService.getRecordFromPds`, `SpaceService.readMemberRecord` | `IdentityResolver.getRecordFromPds`, `SpaceService.readAcrossMembers` |
| 12 | §12.2's proposed `Read from Health` / `Save to Health` | `Fill it in from Apple Health` / `Save what you log here to Apple Health` (25 §2.1, `HealthWords`) |
| 13 | `ChallengeView` (TrackerKit) | `ChallengeReadings` (the app screen keeps `ChallengeView`) |
| 13 | `Profile.effective` | `EffectiveProfile.resolve` |
| 13 | `PersonWords.person(_:)` | `Moderation.personWords(_:)` |
| 13 | `Engagement` namespace | `extension Engagement` (06) |
| 13 | `FeedItem` namespace | 06's `FeedItem` statics |
| 13 | `SyncState` | `SyncStatus` |
| 13 | `store.getDefaultVisibility()` | `store.defaultVisibility` |
| 13 | `OG.shareUrl(kind:title:handle:ref:to:)`, `ogImageUrl` | `AppLinks.buildAppLink(ref:path:)` (web P19.5: no `/s` link is made), `AppLinks.ogImageURL(_:)` (+ `ShareText` builders) |
| 13 | `Images.uploadBlobImage` | `ImageService.uploadBlobImage` |
| 13 | `ExportData.allJson(store)` | `ExportData.exportAllFile(_:now:)` |
| 13 | `EntryActions.delete` | `EntryActions.deleteEntry` |
| 13 | `AppViewTrust.state` cases | `AppViewState` |
| 13 | `SettingsRowsModel.rows(...)` (TrackerKit), `Settings/SettingsRows.swift` (view) | `SettingsRows.rows(...)`, `Settings/SettingsRowsView.swift` |
| 13 | `.group(uri:handoff:)`, `openNewChallenge(group:invite:)` hint payloads | `.group(uri:)`, `.newChallenge`; seeds in `RouteHints` |
| 13 | every app-screen `…Model` view model (`GroupPageModel`, `ChallengeDiscoveryModel`, …) | `…ViewModel`; the shared observables `ChallengeListModel`, `ChallengeBoardModel`, `GroupRowsModel`, `GroupBoardModel`, `LevelingModel`, `SupportModel` are TrackerKit (§4.1 `Store/`) and keep their names |
| 13 | `ChallengeReads` (`.read(uri)`) | `SocialCaches.remoteChallenges` (`readChallenge`, `readState`, `cachedChallenge`) |
| 13 | `GroupChallenges.load(space)` | `SocialCaches.groupChallenges.load(space)` |
| 13 | `recheckAfterCheckout` (`SupportModel`, 3/8/15 s) | `recheckAfterPurchase` (24 §6.7) |
| 13 | §7.9's proposed `Publish my daily {km} from Apple Health to my public record so it counts.` | 25 §3.5's consent box (`Copy my {steps} into {Steps}` and its description, `HealthJoinConsent`) |
| 20 | `LocalDay.key(_:calendar:)` | `cal.dayKey(_:)`; HealthKit queries use `cal.gregorian` |
| 20 | `DayValue { day, value }` | `HealthDayValue` |
| 20 | `reconcile(derived:existingAuto:deletableDays:)`, `DerivedEntry`, `EntryOp` | `AutoEntryDiff.diff`, `AutoEntryDiff.Derived`, `AutoEntryDiff.Op` |
| 20 | `HealthSync.Direction` | `HealthLinkDirection` |
| 20 | `DailyAggregation` | `HealthAggregation` (TrackerKit) + app `.statisticsOptions` |
| 20 | `TrackerApp`, `RootView` | `App/TrackerApp.swift`, `AppRootView` |
| 20 | `LinkHealthButton` (§4 sketch) | `HealthLinkSheet` + `HealthExplainerView` (25 §4; `Screens/Health/`) |
| 20 | `HealthLinkRegistry`'s `UserDefaults.standard` keys `health.linkedMetrics`, `health.syncHere` | `HealthDeviceState.linkedMetrics()`, `HealthDeviceEntry.syncHere` in `health-device.json` (C-88) |
| 21 | package `TrackerPackages`, tools 6.2, `.iOS("27.0")`, manifest `#if !os(Linux)` | `TrackerKit`, 6.4, `.iOS(.v27)`, per-file guards |
| 21 | `AppStore.shared.intentService` | `AppContainer.shared.intentService` |
| 21 | `TimerActivityController.show(_:)` reading `AccountState.currentDID` | `show(_:accountDID:)`, `end(accountDID:)`, `reconcile(with:accountDID:)`; callers pass the signed-in DID (C-73) |
| 21 | `SharedStoreReader.service` (widget-process service) | `InboxIntentService` (TrackerIntents/Shared) reading `WidgetSnapshotReader` (TrackerKit) |
| 21 | `SharedContainer.url` (non-optional, `preconditionFailure`), `SharedContainer.defaults` | `SharedContainer.url()` (`URL?`, nil on Linux or a missing group); `UserDefaults(suiteName: SharedContainer.groupID)` in Apple-only code (`SharedClockMirror`, `FocusMirror`) |
| 21 | snapshot structs without `Codable` (`TrackerSnapshot`, `CheckInSnapshot`, `FolderSnapshot`, `SessionSnapshot`, `DayProgressSnapshot`) | `Codable` added (§3.17) |
| 21 | `keychain-access-groups $(AppIdentifierPrefix)app.ethogram.shared` | App Group access group (C-17) |
| 21 | `TrackerSnapshot.substrate: String`, `.labelID: String?` | `Substrate`, `TrackerLabel?` |
| 21 | user activity `app.ethogram.checkIn` | `app.ethogram.checkin` |
| 22 | `TrackerIntelligenceEvals` (package test target) | `TrackerTests/IntelligenceEvals/` |
| 22 | `Prompts.xcstrings` | `Prompts.swift` constants |
| 22 | `WeeklyReflectionModel` | `WeeklyReflectionViewModel` |
| 23 | `AppStore.live()`, `Router`, `Route`, `SheetRoute`, `place` | `AppContainer.live()`, `AppRouter`, `AppRoute`, `FlowRoute`, `selectedTab` |
| 23 | `SheetHost`, `router.sheet`, `.sheet(item: $router.sheet)` | `OverlayHost` (`App/Overlays/`) + `FlowRoute` covers |
| 23 | `TrackerSummary` | `TrackerRef` (`RepoRecord`) |
| 23 | `StoreFailure` (`await store.delete(uri) -> StoreFailure?`) | 02's `deleteTracker(_:) async` (no result; the store toasts failures) |
| 23 | `TrackerDraft` (`@Observable` class) | `NewTrackerViewModel` and `TrackerSettingsViewModel`, each with a `TrackerDraft` value |
| 23 | synchronized `UI/` folder | `DesignSystem/` |
| 23 | `.defaultIsolation(MainActor.self)` on `TrackerIntents` | removed (§6.1) |
| 23 | `SwiftUIWebAuthenticator` | not used (C-15) |
| 02 | `holdToast(id, held)`, `toastShowing(id)` (toastStore.js) | `ToastCenter.hold(_:_:)`, `isShowing(_:)` (§3.12) |
| 06 | `Groups.rowSubtitle` | `Groups.rowLine(…)` (`RowLine { rule, when, words }`; draw `.words`) |
| 06, 13 | `Engagement.FOLLOWS_UNKNOWN`, `FOLLOW_WAITS` | `Engagement.followsUnknown`, `followWaits` (`[OwnRecordsState: String]`) |
| 10 | `BackLink(_:plain:link:action:)` | `BackLink(_:plain:link:target:)` with `BackTarget` |
| 13 | `SocialCaches.blockedBy` | `SocialCaches.blockEdges` |
| 13 | `YouFollowsModel`, `AgentSheetModel` | `YouFollowsViewModel`, `AgentSheetViewModel` |
| 03 | `ReadFailed` (the `onError:` closure type) | `ReadErrorHandler` (`ReadFailed` is 13's view) |
| 01 | `Model/JSON/JSONCoercion.swift` | `Util/Core/JSCoercion.swift` (built) |
| 01 | `LocalDayTests` | `JSDateTests` (built) |
| 02 | `Route.importTimes`, `Route.isRouteShape` (02's provisional names) | `WorkoutRoute.importTimes(startedAt:endedAt:nowMs:cal:)` (`now` in epoch milliseconds, C-181), `WorkoutRoute.isRouteShape` (09) |
| 02 | `defaultMetrics(record.sport ?? null)` | `Workout.defaultMetrics(Workout.sportEntry(record.sport))` (it takes a resolved sport; C-183) |
| 02 | `PartsState`, `PartsHold` in `Store/Core/StoreTypes.swift` | 08's `Util/Privacy/PrivateInputs.swift` (C-169) |
| 03 | `RepoAgent.getProfileViaProxy(actor:)` | removed (no caller; it would need an `rpc:` grant sign-in never asks for) |
| 03 | `AppConfig.callbackScheme` | `AppConfig.nativeCallback: NativeCallback?` (`.https(host:path:)` or `.customScheme(_:)`; C-135) |
| 03, 23 | `WebAuthenticator.authenticate(url:callbackScheme:)` (23 §6.9's too) | `authenticate(url:callback: NativeCallback)` |
| 03, 23 | `AuthSession.login(handle:)` | `login(_:redirectPath:)` (11, 13 and 23 call it so) |
| 03 | `BFFClient.signOut() async` | `@discardableResult signOut() async -> String?` (the DID carried on as, or nil) |
| 03 | `SignOutCoordinator.resetAfterSignOut()` | `resetAfterSignOut(carryOn:)` |
| 03 | `SignOutResult { ok, reason }` | `+ next: String?` |
| 03 | `TrackerService.updateTracker(…, fields: JSONObject)` | `updateTracker(…, patch: RecordPatch)` |
| 03 | `TrackerService.appendEntry(did:trackerUri:substrate:date:note:title:…)` | `appendEntry(did:_: RecordBuilders.AppendEntryInput)` (01's builder) |
| 03 | `PostService.sendComposedPost(did:message:mentions:embed:ogImageUrl:langs:)` | `sendComposedPost(did:post: ComposedPost)` (C-6, as `StoreServices`) |
| 03 | `ConnectionService.previewConnection(…, connection: JSONObject, …)` | `connection: ConnectionConfig` (the lens row above) |
| 04 | `CheckinFlow.isWorkout` | `CheckinFlow.isLiftForm` (the web's P8.5 name; 09's `Workout.isWorkout` is another predicate) |
| 04 | static `CheckinFlow.question`, `.step`; `GoalFormModel.resolveBinding`, `.bindingOptions`, `.context`; `DatasetSchema.rowToDraft`, `.draftToFields`, `.missingRequired`, `.fieldHead`, `.fieldKeyLine` | instance methods, since they read the units viewer (C-138); callers (05's `TrackerForm.questionFor`, 11, 12) hold the value or build it from the viewer |
| 04 | `LevelingInput.folders: Int` | `folders: [FolderRef]` (the records, never a part; P8.4) |
| 04 | `GoalFormModel.goalFrom(_:_:)` | `goalFrom(_:_:prev:)` |
| 04 | `Completions.snapshot(_:_:now:)` | `snapshot(_:_:now:partsState:prev:)` (P8.3) |
| 04, 07 | `DateTemplate.monthYearLong` (`"yMMMM"`, C-164's first name) | `DateTemplate.monthLongYear` (`"MMMMy"`, built K1.1) |
| 05 | `VisibilityChoice` (the tracker-level choice, `trackerForm.js`) | `TrackerVisibilityWords` (08's column choice keeps `VisibilityChoice`; C-143) |
| 05 | `MetricLines`, `MetricLine` (`key`) | 10's `TrackerRowDetails`, `TrackerRowDetails.Line` (`id`) (C-193) |
| 05 | `Util/Workout/Workout.swift` | 09's `Util/Workouts/Workout.swift` |
| 06 | JS: `groups.js#unitOf` (private) | `Groups.challengeUnit(_:viewer:)` (exported as `challengeUnit`) |
| 07 | JS: `DIMENSIONS`, `UNITS` (`in`, `L`, `fl oz`, `°C`, `°F`, `km/h`), `SYSTEMS`, `SYSTEM_WORDS`, `DIMENSION_ORDER`, the viewer registry, the `opts` bag, a figures `tracker` | `MeasureDimension`, `MeasureUnit` (`.inch`, `.litre`, `.flOz`, `.celsius`, `.fahrenheit`, `.kmh`), `UnitSystem.allCases`, `UnitSystem.words`, `MeasureDimension.pickerOrder`, `UnitsViewer` (passed as `viewer:`, C-156), `FigureOpts`, `FigureHolder` |
| 07 | JS: `MAX_METRICS`, `METRIC_BASES`, `METRIC_AGGREGATIONS`, `METRIC_PERIODS`, `METRIC_SUBSTRATES`, `BASES_FOR`, `PERIOD_WORDS`, `PERIOD_OPTIONS`, `AGGREGATION_OPTIONS`, `IMPLIED_AGGREGATION`, `SERIES_LENGTH`, `RATIO_SCALE` | `TrackerMetrics.maxMetrics`, `.bases`, `.aggregations`, `.periods`, `.substrates`, `.basesFor`, `.periodWords`, `.periodOptions`, `.aggregationOptions`, `.impliedAggregation`, `.seriesLength`, `.ratioScale` |
| 07 | JS: a metric object, `opts.live`, `metricOptions`' element, `metricTargetSpec`'s result, `targetOf`'s result, `METRIC_LABEL_MAX`, `METRIC_PRIVATE_NOTE`, `editMetric`'s patch | 01's `MetricDef`, `LiveSession`, `MetricBasisOption`, `MetricTargetSpec`, `MetricTargetRow`, `MetricForm.labelMax`, `MetricForm.privateNote`, `MetricChange` (C-162) |
| 08 | JS: `visibilityChoicesFor`, `partKeysOf`, `publicValueOf`, `isPersonalSpaceUri`, `partRecordUri`, `FIELD_VISIBILITY_WORDS`, `FIELD_VISIBILITY_READING`, `FIELD_PRIVACY_NOTES`, `PRIVATE_LOCK_WORDS`, `ROUTE_HOLD_WORDS`, `PART_COLLECTION`, `resplitRow`'s `'none'` | `FieldPrivacy.visibilityChoices`, `partKeys(of:)`, `publicValue(of:)`, `isPersonalSpaceURI`, `partRecordURI`, `visibilityWords`, `visibilityReading`, `privacyNotes`, `lockWords`, `routeHoldWords`, `partCollection`, `PartAction.noPart` |
| 08 | JS: the hooks `usePrivateInputLocks`, `usePrivatePartsHold`, `useRouteHold` | `store.privateInputLocks(for:row:)`, `store.privatePartsHold(for:entries:)`, `store.routeHold(for:entries:)`, over the pure `PrivateInputs.locks`, `.partsHold`, `.routeHold` (C-170) |
| 08 | JS: `AREA_WORDS`, `AREA_PRIVATE_WORDS`, `folderPartUri`, `areaPartGate`'s string, a member's `private`, `splitMembers`' `part`, `AREA_TEMPLATES`, `getAreaTemplate`, the reason strings of `areaPrivateWords` and `privateUnsavedWords`, `canJoinArea({ uri })` | `AreaWords`, `Areas.privateWords` (keyed by `PartsHold`), `Areas.folderPartURI(partSpace:folderURI:)`, `AreaPartGate`, `AreaMember.isPrivate`, `PartAction`, `AreaTemplates.all`, `AreaTemplates.template(_:)`, `PartsHold`, `canJoinArea(uri:partSpace:)` |
| 09 | JS: `routeParse.parseGpx`, `parseFit`, `parseWorkoutFile`, `FILE_PROBLEMS`, `fileProblemLine`, `sourceIdOf`, `previewWorkouts`, the worker's `previewFile`, `routeFiles.readWorkoutFiles`, `sniffFormat` | `GpxReader.parse`, `FitDecoder.parse`, `WorkoutFile.parse(bytes:cal:)`, `FileProblem.words`, `WorkoutFile.problemLine`, `WorkoutFile.sourceId`, `WorkoutFile.previews`, `WorkoutFile.previewFile`, `WorkoutFileReader.read`, `WorkoutFileReader.sniffFormat` |
| 09 | JS: `route.*` and `workout.*` functions and constants (`importRkey`, `ROUTE_TRIM_METRES`, `routeLabel`, …), a stored route object | `WorkoutRoute` and `Workout` statics (`WorkoutRoute.importRkey`, `WorkoutRoute.trimMetres`, `Workout.routeLabel(_:day:distance:)`, …), 01's `RouteValue` |
| 09 | JS: `ENTRY_MODES`, `WORKOUT_KEYS`, `SPORTS`, `SPORT_IDS`, `WORKOUT_FALLBACK`, `WORKOUT_FIELDS`, `MAX_MOVING`, `ROUTE_VISIBILITIES`, `getSport(id) ?? WORKOUT_FALLBACK`, `sportOf(t) ?? WORKOUT_FALLBACK`, `paceDistanceFor` | `Workout.entryModes`, `Workout.keys` (`WorkoutKey.allCases`), `Workout.sports`, `.sportIds`, `.fallback`, `.fields` (`KnownField`), `.maxMoving`, `.routeVisibilities`, `Workout.sportEntry(_:)`, `Workout.sportEntry(of:)`, `Workout.paceDistance(_:system:)` |
| 09 | JS: `IMPORT_DESCRIPTION`, `IMPORT_WAITING_WORDS`, `IMPORT_NOTHING_WORDS`, `useWorkoutImport` | `WorkoutImport.description`, `.waitingWords`, `.nothingWords`; `WorkoutImportState` (TrackerKit) and `WorkoutImportViewModel` (app; C-186) |
| 10 | `contrastRatio` | `Contrast.ratio(_:_:)` (built, K1.4) |
| 10 | JS: ListRow's `density="default"` | `density: .standard` (`default` is a Swift keyword) |
| 11 | `RunningClockActivity` | 21's `TimerActivityAttributes` and `TimerActivityController` |
| 12, 23 | `Route.decodePolyline`, `Route.projectRoute` (12 §7.12), `Route.IMPORT_ACCEPT` (12 §7.13, 23 §6.18) | `WorkoutRoute.decodePolyline`, `WorkoutRoute.projectRoute(polyline:…)`, `WorkoutRoute.importAccept` (09; `Route` was 23's navigation enum) |
| 12 | `WorkoutImportModel` | `WorkoutImportViewModel` (09's app file in `Screens/Tracker/Workout/`; C-25) |
| 12 | "a detached `Task`" (reading workout files, C-199's first wording) | "a `@concurrent` function" (C-199, §6.1; 23 §6.18) |
| 12 | `Tracker/Screens/Trackers/FolderSheet.swift`, `FolderMenu.swift` | `NewAreaSheet.swift`, `NewAreaViewModel.swift` (P8.4) |
| 12 | `Util/Trackers/FolderSheetDraft.swift`, suite `FolderSheetDraftTests` | `NewAreaDraft.swift` and `AreaEdit.swift`; `NewAreaDraftTests` and `AreaEditTests` |
| 12 | JS: `spaceUri.buildSpaceUri`, `colorIdOf` | `SpaceURI.build(authority:type:skey:)` (01), `TrackerLabels.colorIdOf(_:)` (a `TrackerLabel`, `.grey` when none; C-23, C-285: a named id or a hex) |
| 21 | `TrackerIntentService.logNumber(trackerID:value:day:) -> Double` | `logNumber(trackerID:value:unit:day:) -> LoggedNumber` |
| 21, 02 | `InboxRequest.Kind.logNumber(trackerID:value:)` | `.logNumber(trackerID:stored:)` (C-219) |
| 21 | the words "Folder" (`FolderEntity`'s type display name; the Focus filter's and Today widget's `folder` parameter title) and the filter's description "Shows one folder on Home…" | "Area", "Area", "Shows one area on Home and quiets social notifications." (Swift names keep `folder`, as the web's code does) |
| 23 | `PickedFile` (app target) | 09's TrackerKit `WorkoutFileBytes`, which `PickedFiles.read` returns |
| 23 | §6.19's `route.projectRoute` points | `RouteProjection.points` (09's `WorkoutRoute.projectRoute`; C-188) |
| 05 | JS: `trackerForm.logsItself(kind)` (a New tracker kind id: `auto`, `books` or `films`, #176) | `TrackerForm.logsItself(kind: KindID?)`; never C-8's `Connections.logsItself(_:device:)`, which reads a tracker |
| 05 | JS: `trackerPage.goalRowWords(tracker)` (04 names it as a JS import only) | `TrackerPage.goalRowWords(_:now:cal:locale:viewer:)` (05 §2.5.1): the Goal row, Start again's toast (12) and 04's `ProjectSteps.linkCandidates` call it |
| 14 | JS: `LIBRARIES[id]`, `LIBRARY_WORDS[id]`, `LIBRARY_IDS`, `runOps`, `useLibrary(id)`, `loadLibrary`, `saveLibrary`, `resetLibraries`, `useCatalogSearch`, `useLibrarySheet` | `Library.info(_:)` (`LibraryInfo`), `Library.info(_:).words` (`LibraryWords`), `LibraryID.allCases`, `LibraryService.run`, `LibraryStore.entry(_:)`, `.load(_:force:)`, `.save(_:ops:)`, `.reset()`, TrackerKit `CatalogSearchState` (the app's view runs its timer and task), TrackerKit `LibrarySheetState` and the app's `LibrarySheetViewModel` (C-25, C-186); `library.js`' other exports keep their names on `Library` (14 §3.2) |

---

## 6. Concurrency and platform rules

### 6.1 Isolation

| Module | Default isolation | Explicitly `@MainActor` | Actors |
|---|---|---|---|
| `TrackerKit` | nonisolated (+ `NonisolatedNonsendingByDefault`, `InferIsolatedConformances`) | `TrackerStore`, `Outbox`, `SyncStatus`, `ToastCenter`, `SpaceStore`, `AtGroupStore`, `CheckinDeviceStore`, `ShareLedger`, `CelebrationCenter`, `NotificationStore`, `OnboardingState`, `ComposeRequests`, `AuthSession`, `AppViewTrust`, `SocialCaches`, `IntentInbox` drain, `StoreSignOut` (and the `AccountChangeHandler` protocol), `HealthOverlay`, `HealthDeviceStore`, `HealthWorkoutLedgerStore`, `LevelingModel`, `ChallengeListModel`, `ChallengeBoardModel`, `GroupRowsModel`, `GroupBoardModel`, `AtGroupsListModel`, `AtGroupPageModel`, `AtGroupDesk` and the sheets' models over it, `NewAtGroupModel`, `SupportModel`, `LibraryStore` (14) | `BFFClient`, `IdentityResolver`, `UserLevelCache`, `ImageService`, `ProjectWriteChain`, `SnapshotWriter`, `AtGroupPictures` (`SpaceSupportCache` is a `Mutex`: 03's log of 27 December) |
| `TrackerIntents` | nonisolated (21 §4.3; intent/entity types are inferred nonisolated anyway) | `TimerActivityController`, `SharedClockMirror.write`, helpers that touch the store | — |
| `TrackerIntelligence` | nonisolated (22 §9.1: `@Generable` extension conformances fail in a MainActor-default module) | `IntelligenceService`, `WeeklyReflectionViewModel` | — |
| App, widget, Xcode tests | `MainActor` (A3) | default | — |

- `@Observable` classes in TrackerKit are always `@MainActor` (an
  `@Observable` class in a nonisolated module is not `Sendable`, 23 §6.1).
- `nonisolated async` functions in TrackerKit run on the caller's actor
  (`NonisolatedNonsendingByDefault`). Mark CPU-heavy work `@concurrent`:
  decoding large list pages, `OrderedJSON.parse` of samples, image
  downscaling, SHA-256 batches, export serialization (23 §5.2).
- In the app and widget targets declare `nonisolated` on: route enums
  (`AppRoute`, `FlowRoute`), every `Codable`/`Hashable` DTO the app defines,
  `AppIntentsPackage` conformers, `TimelineProvider`s, **`TimelineEntry`
  types**, control value providers and their value/state structs, and any
  value a nonisolated provider builds (as `nonisolated struct`: a plain
  struct in the MainActor-default widget target gets a MainActor-isolated
  memberwise init the provider cannot call; 21 §10.1 "and its entry type"),
  HealthKit glue types (`HealthAccessProbe` and `HealthDeviceFileStore`
  included, 25 §9.7, 20 §7.6; the app's
  extensions of TrackerKit types the `HealthSync` actor reads are
  `nonisolated extension`s, §6.4), `StoreKitMapping` (24 §7.2), notification and
  URLSession delegates, and any factory that builds a closure for a
  non-`@Sendable` callback (23 §5.3 pitfalls 1 and 2; 21 §4.3).
- **App and widget types that conform to a TrackerKit protocol get
  nonisolated witnesses, whatever the type's own annotation.** Under the
  package's `NonisolatedNonsendingByDefault`, a TrackerKit requirement such
  as `TrackerIntentService.trackers() async throws` is
  `nonisolated(nonsending)`, and a `@MainActor final class` adapter's
  witness, on the primary declaration or in an extension, is inferred
  nonisolated: a synchronous read of the `@MainActor` store inside it fails
  ("main actor-isolated property … cannot be accessed from outside of the
  actor"; reproduced with Swift 6.4.1 and the §1.2 flags). Write each async
  witness as `@MainActor func …` (allowed for an async requirement), or
  `await` the store inside a nonisolated witness. A TrackerKit protocol that
  a main-actor app object implements with **synchronous** requirements
  declares them `@MainActor`, as `WebAuthenticator` and `SignOutCoordinator`
  already do.
- `@Generable` types and `Tool`s live only in `TrackerIntelligence` (22 §9.1).
- ActivityKit calls stay inside `TimerActivityController`; an `Activity` is
  never stored outside it or returned (21 §4.5).

### 6.2 Sendable and state

- Every public type declares `Sendable`; value types by default. Allowed
  `@unchecked Sendable`, and only these: `URLSessionTransport`,
  `UserDefaultsKeyValueStore`, `ObserverAck` (20), `PickedFiles`' private
  `Coordinated` box (23 §6.18) and, in Debug, `PreviewImages`. `OutboxLog` is
  `@MainActor`, not on the list.
  `nonisolated(unsafe)` is banned.
- No global mutable state: `static let` of `Sendable` values only (metadata
  in App Intents must be `static let` literals, 21 §4.2). Module state from
  the JS becomes instance state (02 §3.7) or a `Mutex` (01 `TIDGenerator`, 04
  warn-once set).
- Closures stored on the main actor are `@MainActor`; closures crossing into
  services are `@Sendable`; mutators captured by a chain are
  `@escaping @Sendable` (01 correction 14, 03 correction 7).
- An `actor` does not serialize async work across `await`: serialize with the
  tail-`Task` chain of 03 §3.8 (`ProjectWriteChain`).
- Every async store path captures `sessionGen` (and `loadSeq`, `timerEpoch`
  where the JS does) before each `await` and re-checks after (02 §3.7).

### 6.3 What compiles where

- `TrackerKit` imports only Foundation, FoundationNetworking (`#if
  canImport(FoundationNetworking) import FoundationNetworking #endif` in every
  file that uses `URLSession`/`URLRequest`), Observation (A1), and
  Synchronization (C-78: `Mutex` in `TIDGenerator`, `MemoryKeyValueStore`,
  the `DateWords` cache; builds on Linux 6.4.1 and the 27 SDKs). Never: SwiftUI, UIKit, Combine, os, CryptoKit, Security,
  AuthenticationServices, UserNotifications, HealthKit, HealthKitUI, Network,
  WidgetKit, AppIntents, FoundationModels, StoreKit. Darwin-only Foundation
  API (App Group `containerURL`) sits behind `#if !os(Linux)` with a Linux
  fallback.
- **StoreKit** is imported only by `Tracker/Platform/Store/` (the one
  StoreKit owner, `AppStoreSupport`, and `StoreKitMapping`), by
  `Screens/Settings/SupportSheet.swift` (`@Environment(\.purchase)`,
  `manageSubscriptionsSheet`) and by `TrackerTests/Store/`. TrackerKit sees
  only the `Sendable` mirrors of 24 §6.3 (`AppStoreSubscription`,
  `SupportOffer`), which `StoreKitMapping` builds. Nothing outside
  the app reads support state: no App Group, widget or intent change (24
  §9.4). **HealthKitUI** is imported only by
  `Screens/Health/HealthExplainerView.swift` (`healthDataAccessRequest`
  needs SwiftUI and HealthKitUI together, 25 §9.7); no extension reads
  HealthKit (25 §3.6).
- `TrackerIntents` / `TrackerIntelligence`: the whole file inside `#if
  canImport(AppIntents)` / `#if canImport(FoundationModels)`; a file that also
  imports ActivityKit or WidgetKit adds `canImport` for it, and iOS-only
  symbols sit under `#if os(iOS)` so `swift test` on macOS still builds.
- App-target code may not be type-checked on Linux; keep it thin and put the
  logic in TrackerKit (23 §4.9).
- **App and widget code never imports CryptoKit.** TrackerKit exports its own
  `public enum SHA256` (01 §4.12), and a file importing both modules could
  not name either unqualified; SHA-256 always comes from TrackerKit. The same
  rule shape covers SwiftUI's `Visibility`, which is why the lexicon enum is
  `TrackerVisibility` (C-25).

### 6.4 Swift 6.4 pitfalls collected from the specs (all reproduced by a spec but 67's `webcredentials:`, which waits for a Mac)

1. `@Observable`: one stored property per `var` declaration (02 §3.8).
2. An enum case named `none` inside an Optional compares as `nil`
   (`ReferralReason.noPending`, `GoalChoice.none`, `GameResultMode.none`,
   `InviteAnswer.none`): compare non-optionals or spell the type (01 §4.5, 02, 06).
3. `public static let a, b: String` without initializers does not compile (01).
4. Public structs need an explicit `public init`, and so do public classes and
   actors another module constructs: a class's implicit `init()` is internal
   (01, 21; §3 preamble).
5. Synthesized `Decodable` ignores `var` defaults and throws `keyNotFound`;
   hand-write `init(from:)` with `decodeIfPresent ?? default` (06 `FeedItem`).
6. Tuples are not `Equatable`/`Hashable`: use small structs in stored
   properties of `Hashable` types (03 `QueryParam`, 04 `RatingBounds`,
   `ConflictOption`).
7. Swift `Regex` `\d` matches every Unicode digit; JS `\d` is ASCII: use
   `[0-9]` or byte checks (01 §4.16).
8. `CharacterSet.whitespacesAndNewlines` and `Unicode.Scalar.Properties.isWhitespace`
   differ from the JS trim set (U+0085, U+200B, U+FEFF): always `JSText` (02, 06).
9. `Double.rounded()` ties away from zero; JS `Math.round` ties toward +∞:
   always `jsRound` (01, 10).
10. `NumberFormatter` defaults round half-even on the binary value:
    `JSFormat.formatNum` rounds the shortest decimal (04 §2.0.2).
11. `DateFormatter` is not `Sendable`: per call or cached per (locale, zone)
    behind a `Mutex` (04 `DateWords`).
12. Linux and Darwin ICU differ in date punctuation: tolerant assertions (04).
    Node 22's ICU data (77.1, CLDR 47 in 22.22; 78.3, CLDR 48 in another build)
    differs from Foundation's in words too: in `en_GB` Node and Chrome print
    September's short month `Sept`, Swift on Linux, macOS and iOS `Sep`, as
    Safari on the same device does, in every date `DateWords` prints (`GoalText`'s
    and `GoalPace`'s words with them); the `hi-IN` and `ru-RU` labels differ
    the same way. A vector taken from Node keeps `en_US`, or pins such a
    word by platform; a device's ICU may differ again (04, K2.2 wave 3).
13. Foundation's `.urlPathAllowed` differs between Darwin and corelibs: use
    `URIComponent.encode` (11 §2.2).
14. `URLComponents.queryItems` leaves `+` undecoded: `FormURLEncoding.decodeForm`
    (03 §2.5).
15. A MainActor-default module's `Codable` conformance cannot be used in
    `@concurrent` code (23 §5.3 pitfall 1).
16. A closure built in MainActor-default code and handed to a non-`@Sendable`
    callback traps if called off the main thread (`UIColor(dynamicProvider:)`,
    `CTFontManagerRegisterFontURLs`, the Darwin-notification callback of
    `InboxSignal`): build it in a `nonisolated` context (23 §5.3 pitfall 2,
    §6.13). (No `BGTaskScheduler.register` exists in this app, C-41.)
17. `HKObserverQueryCompletionHandler` is not `Sendable`: box it in
    `ObserverAck` (20 §3); region-isolation errors show only in a full build
    or `-emit-sil`, not `-typecheck` (20).
18. `AppDependencyManager.add(dependency:)` takes a `@Sendable` autoclosure:
    build the dependency in a local `let` first (21 §3.5).
19. `@State` is a macro in Xcode 27: a default value OR an `init` assignment,
    never both; never stacked with another wrapper (23 §2.3, §6.1).
20. `$router.paths[.home, default: NavigationPath()]` does not compile: one
    stored path per tab (23 §6.1).
21. `TabView` may crash if the selection names a hidden tab (23 §2.3).
22. `SensoryFeedback.impact` needs labels: `.impact(weight: .light)` (10).
23. A ternary over two `Transition` types does not type-check: `AnyTransition` (10).
24. `swift test` builds every target: the per-file `canImport` guards (23 §4.8).
25. `.v27` platforms need tools 6.4 (23 §2.1); XcodeGen on Linux needs `USER` set (23 §4.2).
26. An `Info.plist` inside a synchronized folder breaks the build; same-named
    files in one target collide (23 §4.10).
27. `JSONDecoder` reads `1.0` as `Int` (verified on Linux; the Darwin run of
    01 §6.13 test 7 must pass too), and from 2^52 up its `Int` truncates a
    fraction (`9007199254740993.5` reads as `…993`): `JSONValue` keeps the
    `Int` only when the literal's `Decimal` equals it (01 §4.2; built, K1.2).
28. `swift-foundation` `String ==` uses canonical equivalence; JS compares code
    units: `JSText.utf8Equal` in dedupe and identity spots (01 Q4).
29. FoundationModels enums need `@unknown default`; `Variant`,
    `ToolCallingMode`, `Capability` are structs compared with `==` (22 §9.8).
30. A `ResponseStream` is not `Sendable`: iterate it where it was created (22).
31. Swift's `sort`/`sorted(by:)` is documented stable in 6.4.1 (03
    correction 1); keep `stableSorted(by:)` as the one spelling, with strict
    comparators.
32. A `String` raw enum is not `Codable` unless it says so; a `Codable` enum
    whose payload carries one fails synthesis (route payloads, §3.14).
33. `Decoder.userInfo` is get-only and one `JSONDecoder` has one `userInfo`
    for the whole tree: per-slice context goes through an explicit init
    (§3.3) or `DecodableWithConfiguration`.
34. A struct conforming through a `Codable`-refining protocol silently gets
    `Codable` synthesized over its stored properties unless the protocol
    extension supplies `init(from:)`/`encode(to:)` (§3.2; the extension wins).
35. Two imported modules exporting one type name make it ambiguous in a file
    importing both (`Visibility` with SwiftUI, `SHA256` with CryptoKit); an
    app type with a TrackerKit type's name shadows it silently (C-25).
36. A main-actor app type's witness for a `nonisolated(nonsending)` package
    requirement is nonisolated (§6.1).
37. Registering one BG task identifier twice (`.backgroundTask` and
    `BGTaskScheduler.shared.register`) raises `NSInternalInconsistencyException`
    at launch (C-41).
38. SwiftPM fails the build when a declared resource folder is missing, and
    git keeps no empty folder (§1.2).
39. `UNUserNotificationCenter.delegate` is weak and must be set before launch
    finishes, or a cold-launch tap is lost (C-41).
40. `NSFileCoordinator` and `CFNotificationCenterGetDarwinNotifyCenter` do not
    exist in swift-corelibs-foundation: Apple-only code (C-16).
41. `PurchaseAction` is `@MainActor` and exists only in a view's environment:
    read it with `@Environment(\.purchase)` and pass it per call, never store
    it (24 §2.4).
42. StoreKit's `RenewalState`, `OwnershipType`, `RevocationType` and
    `AppStore.Environment` are `RawRepresentable` structs: a `switch` on them
    needs `default:` (24 §2.4).
43. Never `JSONSerialization` for record, body or fixture JSON: on Linux it
    drops a raw U+FEFF at the start of a string and is not correctly rounded
    for doubles (47,347 of 108,986 17-digit values off in the last bit);
    `JSONDecoder`, `TrackerJSON.decode` and `OrderedJSON` are exact (01 §4.2,
    05, 09, C-178). Read a large fixture into `JSONValue` with
    `TrackerJSON.decode`: `TrackerJSON.decoder` reads the same values but
    is some 15 times slower under `swift test` on `route-tracks.json`
    (`JSONValue.init(from:)` probes each string with `try?`, and the test
    runner handles every throw; S0.8).
44. `Scale.clamp(nil)` is ambiguous across its three overloads: write
    `nil as Int?` (01 §4.11).
45. Work on UTF-8 bytes, not `Character`s, wherever the JS splits or compares
    code units: `"\u{e9}" == "e\u{301}"` is true in Swift and false in JS, and
    a `/` before a combining mark is no `Character` boundary (01 §3.4, §4.10;
    extends 28).
46. `RecordPatch`'s `set` is `mutating`: build a patch in a `var` (01 §4.3).
47. A figure on a screen never goes through `jsToFixed` or `String(format:)`:
    `JSFormat.formatPlaces` and `formatFixed` print it in the reader's signs
    (C-274). (Was `formatStored`, gone on 26 December 2026.)
48. A `Date` that stands for a JS time becomes epoch milliseconds or a string
    only through `ISOTime.string(_:)` and `string(ms:)` and `JSDate.parseMs`
    (§3.10), or inside TrackerKit through 04's internal `JSEpoch.ms`; never
    `(t.timeIntervalSince1970 * 1000).rounded(.towardZero)` by hand, which
    gives one short for 8,742 of 200,001 whole milliseconds from 1970 to 2100
    (09 §5.1.11; 02's `importWorkouts` `now` and 20 follow it; C-115, C-181).
49. `toISOString` prints a year outside 0000 to 9999 as a sign and six digits
    (`+011496`, `-001143`, `+275760`) and throws outside ±8.64e15 ms, where
    `ISOTime.string(ms:)` returns nil (09, C-115, C-181).
50. A JS `%` on a double is `truncatingRemainder(dividingBy:)`, never `Int`'s
    `%` after a conversion: the fraction and the sign are kept (09 §2.2.5,
    FIT's compressed timestamps).
51. `JSCalendar.make` reads a year 0…99 as 1900 + y, as `new Date(y, …)` does;
    `startOfDay`, `adding*` and `parseLocal` go through the internal
    `makeRaw`, which doesn't, as the setters and the ISO parse don't. A day
    check that reads back through `make` (`isDay`, `ymd`) rejects years under
    100 (04).
52. `hour: 'numeric'` prints one hour letter ("8:05" in en-GB):
    `DateWords.numericHour`, not the locale pattern's "08:05" (04).
53. A locale is its identifier alone (`Locale(identifier:)`, any calendar
    keyword dropped), never `Locale.current`'s user preferences or the iOS
    Calendar setting; date words use the locale's default calendar (Buddhist
    years for th-TH) (04).
54. An Invalid Date prints `"Invalid Date"` where the JS calls
    `toLocale*String` on it (`JSFormat.invalidDate`, 04).
55. The export tool's stale-file sweep removes a top-level `Fixtures/*.json`
    it no longer writes and any file (then any empty folder) under
    `Fixtures/WorkoutFiles/`, and never follows a symbolic link (`lstat`: a
    link is removed, its target untouched); every fixture path needs a
    `FIXTURE_NOTES` line (a `WorkoutFiles/` file by its folder) or the run
    fails; its child parts hand files to the parent as JSON text on stdout,
    so a workout file's bytes go as base64 (05, C-149; S0.8).
56. `FormURLEncoding.decodeForm` follows WHATWG, as `new URL(…).searchParams`
    does. Node 22's `new URLSearchParams(string)` turns a raw non-ASCII
    character into U+FFFD when the same name or value holds a `%XX` escape
    and something `decodeURIComponent` refuses (`'%7eé%G1'` → `~�%G1`;
    WHATWG `~é%G1`), so a vector taken through the string constructor is not
    the spec's (06).
57. A query written back keeps `key=`: `query(items:)` for `/s`'s
    destination; `queryDroppingEmpty` only where the JS's own `qs` drops
    empties (`og.js`, `appLink.js`) (06).
58. `check-friends` does not pin its zone: take its vectors under
    `TZ=Europe/London`, as the other benches pin themselves (06).
59. K1.2's typed list lenses read with `compactMap`
    (`FolderPartValue.members` drops an item that is a `{ uri }` object,
    `EntryPartValue.fields` a non-object): a rule that must see what the JS
    iterates reads `value["members"]` or `value["fields"]` raw (08 §3.2,
    §3.5).
60. Foundation's `pow` on Linux and V8's `Math.pow` can differ in the last
    bit (27 of 534 contrast ratios, at most 3.5e-16 relative): compare a
    ratio ported from the web within 1e-12 relative, never for equality; the
    printed two places and the compositing agree exactly (10). Under Node
    22, V8's runtime `10 ** -p` is one ulp off the nearest double at p = 4,
    5, 17, 20 and 21 (`10 ** -4` is `0.00009999999999999999`), and at many
    p past 22 (23, 24, 29, 32, …), where Foundation's `pow` gives the
    nearest; its `10 ** p` is the nearest up to 22 but not always past it
    (09 §3.2). `GoalFormModel.nextCheckpoint` (04 §2.9, built K2.2 wave 3)
    keeps V8's `10 ** -p` as a table up to p 22 and `pow`'s past it; the
    app passes it 2 places at most.
61. A web check that hands two URI strings to `sameRepo` (which compares
    their `.space` fields) is always true: port what it means
    (`SpaceURI.sameRepo(SpaceURI.spaceOf(a), SpaceURI.spaceOf(b))`) or drop it
    where another check already holds (13 §8.5), never the call as written.
62. A `count` or `any` aggregation never reaches a HealthKit statistics
    query: no answer would read as no days, and no days in the forward
    window are deletions (20 §5.2, §7.3).
63. The app's extensions of TrackerKit types that the `HealthSync` actor
    reads (`HealthMetric+HealthKit.swift`, `HealthAggregation.statisticsOptions`
    and `quantity(in:)`) are `nonisolated extension`s: in the MainActor-default
    app a plain extension's members can't be read synchronously from an
    actor (20).
64. The native callback is one string in two places, `TrackerOAuthCallbackURL`
    and the backend's `NATIVE_HTTPS_REDIRECTS` or `NATIVE_REDIRECT_URIS`
    entry, matched character for character (§1.4; 03).
65. Never log any part of a session token, only its DID (the backend's
    `logout.js` logged 20 characters until #175 removed that line, merged
    on main at `42a9fe7`) (03).
66. The backend's redirects are 307, not 302: a fake or a test expecting 302
    is wrong (03).
67. An `.https` callback needs its host as an associated domain (said to be
    `webcredentials:`, unverified until a Mac checks it, backend O4) and an
    `apple-app-site-association` file; never list the callback's path under
    `applinks` (backend O1; 03, 23 §6.9).
68. A scheme sign-in shows the account's consent page every time, and
    `NATIVE_CONSENT_UNSUPPORTED` is an answer to show, never to retry (03,
    C-137).
69. An account change is in process, not a relaunch, and the web's reload
    hides what it keeps: a module that keeps anything per account and is not
    a row of the account-change hub keeps the account left's state. Every
    `@Observable` holding per-account state (the effects' baselines, the
    overlay queue, the router's paths and hints, a first run in progress,
    the Live Activity, the reminder plan) keys it by the active DID or
    starts over at the hub; nothing of one account is said, posted or
    scheduled under the next (02 C-129, 03, 11, C-197).
70. An account switch never rebuilds the view tree (no `.id(did)` on the
    root, no new scene content): the container stays and its stores are
    rebound in process (C-127, 23 §6.1).
71. `@SceneStorage` belongs to the scene, not the account: a switch puts a
    screen's scene-stored values, and the state a tab's root holds (not a
    path, so the start-over doesn't empty it), back to their defaults or
    keys them by DID, or the next account opens on the last one's board,
    grouping or inspector selection (12 §1.6). As built the pages open in each
    place are kept by the app, with their account's DID, not by the scene,
    which an iPad may hand back empty (`KeptPlaces`, 11 §2.8).
72. A debounced snapshot is written before a reset that keeps the file
    (`persistNow()`): the web writes on every change, so a switch that skips
    it can lose the last change, a clock running only on this device among
    them (02).
73. A success path that resumes after an account swap re-checks the session
    generation before it touches state; the JS drain doesn't after a write
    lands, because its reload makes that safe (02, §6.2).
74. A queued write is sent with its own DID's token, never the active
    account's: `LiveStoreServices` sends it as the DID it names
    (`client.agent(as:)`), and a DID with no token left answers
    `ACCOUNT_CHANGED` without a request, so the op stays queued; an answer to
    another DID's request never moves the active account's sign-in state
    (02 C-128, 03).
75. Never `await` inside `addStamped`, the drain's snapshot with its `sent`
    marks, or `decideRefused`: the main actor is the outbox lock only while
    a section has no suspension point (02 C-118).
76. A widget or control can run while the app swaps accounts: the snapshot
    is emptied (`did: nil`) at `leaving` and written for the next account at
    `arrived`, so nothing acts as the account left; a `ControlWidgetToggle`
    whose configured entity no longer resolves hands `ToggleTimerIntent` a
    nil tracker with `value` true, which must start nothing (21, C-222).
77. A proposal sheet or a Siri confirmation can outlive an account change; it
    never writes as the next account (22 §11.0 rule 9; 21's facade refuses
    another account's tracker id, C-222).
78. The public `trackerapp_supporters` view (027) lists only DIDs that
    support now, `status` always `'active'`: absent means not a supporter,
    and no reader may expect or filter for `'inactive'` (24 §4.3).
79. Strip ANSI colour codes before grepping a build's output for warnings
    (`sed 's/\x1b\[[0-9;]*m//g'`): a coloured `warning:` line slips past a
    plain grep (K1's verification missed a `TIDTests` "not exactly
    representable" literal that way).
80. An `indirect enum` tree's synthesized `==` and `hash(into:)`, its
    release (deinit) and every walk over it recurse on its depth, and a
    stack overflow is a crash where the JS throws a `RangeError` its callers
    catch. Cap a parsed tree's depth where it is built: `Rollup.parse` runs
    on an explicit stack and stops nesting and depth at `Rollup.maxDepth`
    (512, `#rollup.expr`'s maxLength, so every expression a record can hold
    parses as the JS's does), throwing `RollupParseError(message:
    Rollup.tooDeepMessage)`, V8's `Maximum call stack size exceeded`. At
    depth 512 a debug build's `eval` takes under 300 KB of stack, `vars`
    under 200 KB, `==` and hash under 170 KB; a release build under 64 KB
    each (a recursive parser filled a 512 KB thread at 190 brackets in a
    debug build). Later walks over a rollup tree (04's
    `inferRollupDimension`, 08's) rely on the cap (04 §2.8.3, §3.4).
81. JS `toLowerCase()` applies Unicode's Final_Sigma and Swift's
    `lowercased()` doesn't: a capital sigma that ends a word lowers to `ς`
    in the JS (`ΣΑΣ` is `σας`, `ΟΔΟΣ` is `οδος`) and to `σ` in Swift. Each
    scalar's other mappings agree (`İX` is `i̇x` in both). A port of
    `toLowerCase()` on text a person or a record wrote uses `jsLowerCase`
    (04 §2.10.4) or the same rule. Every other `lowercased()` was read by
    2026-12-25: those left are on ASCII, on words the app wrote, or on text
    only ever compared with ASCII words.
82. A `Dictionary` or `Set` keyed by typed or recorded text has the fault of
    `==` in pitfall 28: two spellings of "Café" (composed, decomposed) are
    one key, where a JS object holds two. Key such text by its code units.

---

## 7. Cross-spec behavioural conflicts and how each is resolved

| # | Conflict | Resolution | Reason |
|---|---|---|---|
| C-1 | Envelope: 01 `RecordRef<V>`/`TrackerRef` (typed value, non-optional uri) vs 02/03 `RepoRecord` (raw value, optional uri, optional substrate) | `RepoRecord` (§3.3): raw `value`, non-optional `uri`, stored `collection`, computed `substrate`, named lenses | A2; one stored shape; the lens keeps 01's typed access; a raw value round-trips unknown keys |
| C-2 | `JSONValue.int(Int)` (01) vs `.int(Int64)` (02, 03) | `.int(Int)` everywhere; every `Int64` record number is `Int` | A2; 64-bit on every target |
| C-3 | Patch: 01 struct vs 02 `[String: PatchValue]` | 01's struct, made dictionary-literal compatible with `PatchValue` | A2; 02 call sites keep compiling; `touches` and removals explicit |
| C-4 | Errors: 01 `XRPCErrorInfo` + free `isRecordNotFound` vs 03 `XRPCError` | 03's `XRPCError` (`code` = 01's `errorName`) plus a free `isRecordNotFound(_:)` | the store's `retryable` needs `status`; the JS reads `e.code` (01 correction 20) |
| C-5 | Repo protocol: 01 `RepoClient` vs 03 `RepoAgent`/`XRPCAgent` vs 02 `StoreServices` | `RepoAgent` is the transport protocol (services use it); `StoreServices` is the store-facing facade (02 shape, 03 implements) | two layers with distinct jobs; 01's protocol duplicated 03's |
| C-6 | `StoreServices` details: `loadSpaceBundle` throws + `Set` (02) vs never throws + ordered `[String]` (03); `loadOwnCollection` sorted (02) vs unsorted (03); `sendComposedPost` shapes; `listForeignRecords` `[JSONObject]` vs `[JSONValue]` + `maxPages`; `fetchSampleFields` tuple vs `SampleFields`; `getRecord`/`putRecord` returns | §3.7: never throws, ordered `failed`; `StoreServices.loadOwnCollection` sorts as the JS loader of that collection does while `TrackerService.loadOwnCollection` stays unsorted; `sendComposedPost(did:post:) -> PostResult` with `ComposedPost`; `[JSONValue]` + `maxPages`; `SampleFields`; raw `getRecord -> JSONObject?`, `putRecord` Void | JS `loadSpaceBundle` never rejects (02 §2.10), so the `'*'` streak only covers a throw Swift cannot raise; the JS sorts inside the named loaders; foreign records can be any JSON; the drain needs only success |
| C-7 | Typing at API boundaries: 02 takes `JSONObject`/`String` for lens-shaped values and lexicon enums | lens in, lens out where a 01 lens exists; write APIs take the 01 enum; raw `JSONObject` only for whole records (`buildFields` output, copies, folders) and AppView rows | the lens wraps the same raw object, so nothing is lost; writers only ever emit known values |
| C-8 | **HealthKit provenance**: 01 documents `auto` as number-only and proposes tracker-level config; 20 writes `auto` on time sessions and proposes `#healthLink`; 02/05/12 ask whether to reuse `connection` | Tracker-level off-lexicon key **`health`** (`HealthLink` lens: `metric`, `direction`, `aggregation`, `unit`, `publish`, `categoryMap`, `linkedAt`, `backfilledAt`), never a pseudo-`connection`. Health-derived entries carry `auto: true` on **any** substrate (`backfill: true` for history), with deterministic rkeys (`deterministicEntryRkey` per day for number; `deterministicRkey("\(trackerUri)\|hk\|\(uuid)")` per sample for events). `hasConnection` keeps its JS meaning (a `connection.collection` exists; drives `listForeignRecords`); a new `Connections.logsItself(_:device:)` (`device: HealthDeviceEntry?`, no default; 05 §3.3a, C-214) = `hasConnection` OR `health.direction ∈ {read, both}` drives every "logs itself" surface (manual-write refusals, check-in exclusion, `· automatic`). Values reach the PDS only when `health.publish == true` (I-12); otherwise they are an on-device overlay (`HealthOverlay`, read through `effectiveEntriesByTracker`, C-81). A second device without Health access never deletes `auto` entries it did not derive (it runs no Health diff). `HKMetadataKeySyncVersion` is the save time in ms (no entry `updatedAt`; I-14). **Amended by 25 (I-12 decided):** the lens gains `publishFrom` (the consent day of the device that last turned copying on, 25 §9.3); values reach the PDS only through `HealthGate` (C-84), which also needs a consent receipt on this device; copied entries are written `visibility: "unlisted"` (I-44) and `backfill: true` before the consent day; sensitive links never go in the record (device-local, 25 §9.3, C-83); `Connections.logsItself` reads the effective link (record or device); a `both` input on the syncing device with saving allowed goes to `HealthSource.save` and the day is re-derived instead of being refused (25 §9.5 step 8). **Amended for Books and Films (P10, #176):** the `· automatic` surface reads `Connections.logsItself(t, device:) && Library.libraryOf(t) == nil`, so no surface calls a Books or Films tracker automatic (05 §2.10.6, §2.13.2); the other logs-itself surfaces (the hand-write refusals, the check-in exclusion) read `logsItself` unchanged, and the one tap and the page's foot ask 14's `Library.libraryOf` first (Add, Log: the library sheet, 05 §2.17, §2.5.7). `TrackerForm.logsItself(kind:)` is another predicate, over a New tracker kind id (§5) | a tracker-level key survives every web spread merge (01 Q2) while entry keys do not; `connection.collection` must stay an NSID the web can `listRecords` (02 Q5, 05 Q19); `auto` already means "derived, not hand-logged" to the web and the AppView |
| C-9 | Reconcile: 02 `ConnectionDiff` vs 20 `reconcile(derived:existingAuto:deletableDays:)` | one pure `AutoEntryDiff.diff(derived:existing:mode:compareKeys:) -> [Op]`: only `auto == true` entries are ever put over or deleted; for day-rkey substrates a date with a manual entry is skipped; modes `.forward(connectedDay:, cut:)` (deletes only auto days ≥ that day), `.history(cut:)`, where `cut` says how far a read that stopped at its limit reached (C-249), `.health(deletableDays:)` (deletes only inside the window Health vouches for); `compareKeys` = `["value"]` for connections (JS parity), the record's derived keys for Health; ops ordered deletes then puts, each by date then rkey | 20's version could overwrite a manual number day (same deterministic rkey); one diff keeps both paths honest |
| C-10 | Package manifest: 01 tools 6.0 + iOS 18/macOS 15; 21 tools 6.2 + `.iOS("27.0")` + manifest guard; 23 tools 6.4 + `.v27` + per-file guards; 23 `defaultIsolation(MainActor)` on TrackerIntents vs 21 "do not" | §1.2: tools 6.4, `.v27`, per-file guards, no default MainActor isolation in any package target, `TrackerIntelligence` added | A1; 21 and 22 own the reasons for nonisolated defaults |
| C-11 | Reminder maths: 03 `ReminderMath` (push-schedule.js port) vs 04 `CheckinModel` (checkin.js) | one implementation: 04's `CheckinPRNG` + `CheckinModel.occurrencesFor`/`randomMinutes` + `JSCalendar.make`; `ReminderMath` and `ReminderInputError` are dropped (server-side validation has no iOS caller) | A5/A6; `check-reminders.mjs` asserts the two JS copies agree, so one Swift copy loses nothing |
| C-12 | Reminder scheduling: 03 one-shot triggers, earliest 60 in 7 days, `userInfo["url"]`, title from `reminderText`, `.ephemeral` granted vs 11 repeating per time × weekday, "under 64", `userInfo["path"]`, hero-words body | One-shot `UNCalendarNotificationTrigger` (from `cal.gregorian` components) for every moment, `times` and `random` alike; horizon 7 days; cap 60 pending; skip paused and finished occurrences at plan time; identifier `checkin.{id}.{date}.{n}`, thread `checkin-{id}`, `userInfo` = the web payload with `url`; title `Reminders.notificationTitle(name)`, body per I-5; category `CHECKIN` (Start, Later); permission `.authorized/.provisional/.ephemeral` → granted; `remindsHere` = switch on ∧ granted ∧ eligibility ok ∧ requests pending (11); re-plan on launch, foreground, `app.ethogram.refresh`, check-in save, pause, finish, time-zone change, permission change; sign-out removes all `checkin.*` pending and delivered. **Accepted deviation:** native reminders have no fire-time veto (the server's `freshVeto`/`isPausedAt`), so a pause set on another device takes effect here at this device's next `load()`/re-plan; until then an already-planned reminder still fires | repeating triggers cannot express pauses, finished occurrences or per-day `days`; 03 §5.14 has vectors for exactly this plan; payload parity with the web push keeps one router path |
| C-13 | Toast API: 02 vs 11 vs 12; ToastCenter app-side (10) vs TrackerKit (02, 11) | §3.12 in TrackerKit; drawn by `App/Toasts/ToastHost.swift` with `DesignSystem/Overlays/ToastView.swift` | the store pushes toasts and must not import the app |
| C-14 | Shell: 11 `PhoneShell` + `PadShell` (NavigationSplitView, custom sidebar) vs 23 `.sidebarAdaptable`; 10 `RootView`; breakpoint 1000px vs size class | **Amended 2026-12-25 (as built):** one shell, `App/AppShell.swift`: the sidebar (`AppSidebar`, 232 pt wide, 332 at the accessibility sizes, never dragged) beside `App/PlaceTabs.swift`, a `TabView` of the four `Tab`s whose bar is put away where the sidebar stands, so each place keeps its pages when an iPad's window goes from wide to narrow. No `NavigationSplitView`. The sidebar shows at a regular width with a regular height (`LayoutMode.init(width:height:)`), so a large iPhone on its side is a phone; never by idiom (I-26 confirms iPad portrait). A window 600 to 731 pt wide is told it is narrow while the text is at an accessibility size (`App/LargeTextWindow.swift`) | 23 defers to 11; Concept D's sidebar carries the check-in Start, which `.sidebarAdaptable` cannot draw |
| C-15 | Sign-in: 03 `ASWebAuthenticator` vs 23 SwiftUI `WebAuthenticationSession`; callback `tracker://` (03, 11, 13) vs A1 | 03's `ASWebAuthenticator` (`@MainActor`, `prefersEphemeralWebBrowserSession = false`) behind `WebAuthenticator`; callback `.https(host:path:)` from `TrackerOAuthCallbackURL` in release (the backend's `NATIVE_HTTPS_REDIRECTS`, an associated domain, I-61), the scheme `app.ethogram://oauth/callback` (`NATIVE_REDIRECT_URIS`, forced consent) the fallback and the Debug default (03 C-135); no `CFBundleURLTypes` registration (the session intercepts its own scheme; registering would open a hijack surface for other apps' links) | `AuthSession` is built at launch, the SwiftUI value exists only inside a view (23 §6.9); A1/A4 fix both callbacks |
| C-16 | Processes: 21 §3.4 needs the store to accept writes from the widget process (controls may run there); 02's outbox has one writer (the app) | Mutating intents declare `allowedExecutionTargets = .main`. When an intent nevertheless runs outside the app process, its `@Dependency` is `InboxIntentService` (TrackerIntents/Shared, §4.2), which never touches the outbox: it appends an `InboxRequest` (§3.17: `id`, `at` ISO, `day`, `did` (C-223), and one kind for every mutating `TrackerIntentService` member but `logWorkout`, which a non-app process refuses (C-219): logNumber (the stored integer), setDone(true/false), clearDay, startClock, stopClock, addListEntry) to `inbox/intents.jsonl` through `CoordinatedInboxFile` (`NSFileCoordinator`), updates `SharedClockMirror` optimistically, and posts `InboxSignal`. The app's `IntentInbox` (TrackerKit, Linux-safe over the injected `InboxFile`) drains on launch, foreground and the signal, replaying each request in order through the normal store actions **with the request's `at`/`day`** (02 adds the time parameters listed in §3.17), so a replay hours later records the moment the person acted. Widgets read only `widgets/widget-snapshot.json` (`WidgetSnapshotReader`; written by `App/Effects/WidgetSnapshotWriter.swift` after store changes, debounced, and after each challenge-board read) and the clock and Focus mirrors, never the store snapshot | one writer keeps the JSONL outbox's ordering and coalescing guarantees (02 §3.5); replaying through store actions keeps leak checks, guardrails and toasts in one place; the full snapshot is too large for widget memory; TrackerKit must build on Linux, where neither `NSFileCoordinator` nor Darwin notifications exist; a suspended app runs no handler, so the stamp must travel with the request |
| C-17 | Keychain group: 21 `keychain-access-groups $(AppIdentifierPrefix)app.ethogram.shared` vs A4 App Group | `kSecAttrAccessGroup = "group.app.ethogram"` with only the application-groups entitlement | A4; one group for files, defaults and Keychain |
| C-18 | Store root: 02 App Group container; 20 Health caches out of iCloud | store files under the App Group's `Library/Application Support/TrackerStore/`, excluded from backup; Health anchors, any Health overlay cache and the Health device file (C-88) in the app sandbox's Application Support, excluded from backup; no CloudKit or `NSUbiquitousKeyValueStore` anywhere | 20 §8.5 (App Review 5.1.3(ii)); the PDS is the source of truth, like the web's IndexedDB |
| C-19 | Ordering: 01 comparators use `jsLocaleCompare`; 02 once said `<`; 06 `buildFeed` uses `<`; 03 sorts sample paths with `compare(_:locale: "en")`; `findSessionConflicts` order (02 vs 04); `buildFeed` iteration order; `loadAllTrackers` order | every JS `localeCompare` is `jsLocaleCompare` (comparators, `buildFeed`, sample paths, names); sorts via `stableSorted(by:)`; `findSessionConflicts`: trackers by URI, first-seen `startedAt` within a tracker (04); `buildFeed` walks `trackers` order (06); `loadAllTrackers` reassembles in substrate order then `byNewest` (01) | one comparator, platform-independent (Foundation ICU differs Linux/Darwin); Swift dictionaries have no insertion order, so the URI/trackers orders are the deterministic stand-ins (04 Q5, 06 Q7) |
| C-20 | `SessionConflict` twice (02 `Session`, 04 `Stop`) | 04's type (§3.16), `Codable` added; `timerConflicts` is recomputed, never stored | 04 owns the function |
| C-21 | `RunningClock` twice (01, 02) | 02's, in `Store/Core/StoreTypes.swift`; 21's `RunningClockSnapshot` stays a separate widget/intent type built from it (adds name, label, `Date`) | the store owns the running clock |
| C-22 | `Substrate` twice (01 `LexEnum`, 02 `Codable`) | 01's, now `Codable` through `LexEnum` | — |
| C-23 | Labels: 10 `TrackerLabel` (7 cases, `labelOf → TrackerLabel` grey fallback) vs 04 `LabelID` (6 cases, `labelOf → LabelID?`) vs 05 `colorId(of:) → LabelID` "incl. grey" | `enum TrackerLabel { brick, slate, mustard, moss, plum, kraft, grey }`; `TrackerLabels.labels` = the six with names and hues (picker order); `labelOf(_:) -> TrackerLabel?` = JS `labelOf` (nil = no label; never `.grey`); `colorIdOf(_:) -> TrackerLabel` = `labelOf ?? .grey`; `labelName(nil)` = "None"; `TrackerLabel.displayName` = capitalized raw ("Grey") | mirrors `utils/labels.js` exactly while giving views a total type. **Amended by C-285** (web D-37): `TrackerLabel` is a struct, a named id or a hex; everything else here stands |
| C-24 | Glyphs: 10 `glyphNameFor`/`ConceptIconName` vs 05 `TrackerGlyph.name(for:kind:)`/`GlyphName`; 11's view named `TrackerGlyph` | 05's API; app view `TrackerGlyphView`; a test asserts every `GlyphName` has a `ConceptIcon` (21 cases, `film` included: a Films tracker's glyph, 10 §7 and §13; this file's §3.16) | 05 owns `trackerGlyph.js`; a same-named app type would shadow the TrackerKit enum |
| C-25 | Name collisions between app views/view models and TrackerKit types (`FeedCard`, `TileQuote`, `LevelCard`, `TrackerGlyph`, `GoalFormModel`, `PreviewModel`, `SettingsRowsModel`, `Charts` vs Apple's `Charts` module, `GoalScope`, `TrackerIdea`, `ChartDraft`, `QueueItem`, `NoteInput`, `CatchUpCard`), and between TrackerKit and Apple frameworks (`Visibility` vs SwiftUI, `SHA256` vs CryptoKit) | TrackerKit models that collide take the renames of §5 (`CatchUpCardModel`, `ChallengeNoteInput`, `TrackerVisibility`; the app's queue row is `CheckinQueue.Row`); every app-target `@Observable` screen class ends in `ViewModel`; app code never imports CryptoKit (§6.3); §1.2's Mac check keeps the TrackerKit/app type-name intersection empty | an app type shadows a TrackerKit type silently inside the app module; two imported modules with one name make it ambiguous (a compile error at every use) |
| C-26 | Router shapes (11 vs 13 vs 23) | §3.14 | 23 defers to 11; 13's restorability rule keeps routes small |
| C-27 | `ArmedClock`: 12 ports it; 11 says dead code | port the pure choice only, as 04's `Clocks.armedClockTracker` + `ClockMemory` (key `tracker-last-clock`), used by `StartTimerIntent`, `TimerControl` and the toggle control; no screen uses it | 21 needs "the timer to start" without a named tracker |
| C-28 | Leak-rule helpers in 01 `SpaceURI.swift` and 02 `LeakRule.swift`; two `namesSpace` | `Store/Pure/LeakRule.swift` owns `canReference`, `namesSpace` (deep JSON scan, depth > 16 false), `inferSpace`, `spaceOf`, `parentURIFields`; `ShareCompose.namesSpace(payload)` (06) is the different, payload-level JS function and keeps its name | two JS functions, two homes |
| C-29 | `TrackerService` in 01 and 03; mutator shapes; `ProjectWriteQueue` vs `ProjectWriteChain` | 03 owns `Services/TrackerService.swift` and `ProjectWriteChain` (tail-`Task` chain); mutator `(inout TrackerValue) -> Void` (JS `mutator(value) \|\| value`); pure halves stay in 01's `RecordBuilders` | 03's chain is the verified serializer; the lens mutator covers both JS return styles |
| C-30 | `TrackerDraft`: 05 value struct, 23 `@Observable` class, 02 `updateTracker(_:mutate: (inout TrackerDraft))` | `TrackerDraft` is 05's `Sendable` value; the screens hold it in `NewTrackerViewModel` and `TrackerSettingsViewModel`; the store's typed convenience is `updateTracker(_:mutate: (inout TrackerValue) -> Void)` reducing to a `RecordPatch` | values test on Linux; the store patches records, not drafts |
| C-31 | `now`/calendar/locale defaults (`= Date()`, `= .current`) in 05, 06, 04's `JSCalendar.init` | no defaults in TrackerKit; only `SystemStoreClock`, `SystemIDSource`, `TIDGenerator` read the system. What is printed at set places has one (since 26 December 2026): `UnitsViewer`'s `locale`, and a speed's and a workout row's (07 `formatSpeed`, 09), are American unless a reader's is given (C-274), and only text for others, stored text and tests leave it out | A6; a hidden clock read is a compile error, not a flaky test |
| C-32 | 04's "Swift passes `now` everywhere" vs JS real-clock reads (`soloFigure`, `completionSnapshot`, `goalPeriods`, `oneTapFor`) | pass `now` to both readers | identical whenever `now` is the present (04 Q4, 05 Q5) |
| C-33 | Key order: 06 claims `JSONObject` preserves insertion order; 05 needs JS order for `exportDocument` and `flattenPaths` | `JSONObject` is unordered; `OrderedJSON` for the export writers and for sample records (`RepoAgent.queryOrdered`); `goalForWin` and every other JSON comparison in tests is semantic (`JSONValue ==`) | Swift dictionaries have no order; only three outputs depend on it |
| C-34 | `FeedItem` placeholder (03, JSONValue fields) vs typed (06) | 06's typed struct with a hand-written `init(from:)`; `FeedService.enrichEntries` fills it | 06 verified the decoding trap |
| C-35 | Missing web origin: share links would be relative (06 Q6) | `AppLinks` with an empty origin is a configuration error: a DEBUG assertion, the Release "Check web origin" pre-build script on `TRACKER_WEB_APP_URL` (§1.3 edit 8), and share/invite actions hidden (no new copy) if it is still empty at runtime | the JS has no such case; a relative link outside the web app is useless |
| C-36 | Space trackers' clocks and projects; widgets of space trackers | keep both store guards (12 §12.3 items 4–5): a space clock stays device-local (`isLocalClock`); charts of space trackers are refused; `WidgetSnapshot` and Spotlight follow I-22 | the timer singleton and dashboards are public records |
| C-37 | `CheckinDevice` three ways (02 store's `Settings`, 11 using it as the store, 04 value) | 04's `CheckinDevice` is the per-check-in value; `CheckinDeviceStore` (02) is the store and returns it | one value type for model and store |
| C-38 | `UserLevelCache` (03 actor) vs 13's `SocialCaches.userLevels` | `UserLevelCache` stays the one level cache (services use it for feed enrichment); `SocialCaches` (a `@MainActor @Observable` class, 13's first option) reads levels through it and keeps the screens' observed copy (`UserLevelReads`), which `prime` tells of a page's levels before it returns | an actor cannot be observed; the services need the cache off the main actor |
| C-39 | `ConfirmSheet` defined by 13, absent from 10 | lives in `DesignSystem/Overlays/ConfirmSheet.swift` (13's spec), used by 11/12/13; 12's `DeletePhotosSheet` builds on it | one confirm primitive |
| C-40 | App Intents in a package vs a framework target (21 unverified) | start with the package (`TrackerIntentsPackage` + app/widget packages including it). If Xcode 27's extractor misses package types (intents absent from Shortcuts), move `Sources/TrackerIntents/` unchanged into an Xcode framework target `TrackerIntents` in project.yml and drop the package product; nothing else moves | A1 fallback, not needed: Xcode 27.2 reads the package's intents (S0.6, 2026-12-22). The `AppShortcutsProvider` has to be in the app target (C-67) |
| C-41 | One `TrackerApp` (11, 20, 21, 23 each sketch one) | one `App/TrackerApp.swift`: `init` builds `AppContainer.shared`, registers `TrackerBackend`, calls `TrackerShortcuts.updateAppShortcutParameters()`; `@UIApplicationDelegateAdaptor(AppDelegate.self)` (Health observers at launch); `WindowGroup { AppRootView() }` with `onOpenURL` (capture `?ref=` first, then `RouteParser`), `onContinueUserActivity`, `scenePhase` (foreground resync 30 s floor, notifications refresh ≤ 1/min, `persistNow` on background), `.backgroundTask(.appRefresh(BackgroundTasks.refreshID))` and `(…healthRefreshID)`, **the only registration of either identifier**: nothing calls `BGTaskScheduler.shared.register` (registering one id twice raises at launch); `BackgroundTasks.scheduleRefresh()`/`scheduleHealthRefresh()` only submit requests. **Notification delegate:** `AppContainer.live()` (run from `TrackerApp.init`) builds `ReminderCenter`, whose `init` assigns `UNUserNotificationCenter.current().delegate` to its strongly held `nonisolated ReminderDelegate` (it hops to `@MainActor` to route `userInfo["url"]`) and calls `registerCategories()`; `AppDelegate.application(_:didFinishLaunchingWithOptions:)` touches `AppContainer.shared` too, so both happen before launch finishes. From N6.5, `AppContainer.live()` also calls `appStore.start()`, so `Transaction.updates` is observed from that same moment (24 §7.1) | Apple requires the delegate before launch finishes (a cold-launch tap is lost otherwise) and the property is weak |
| C-42 | Store API names used by screens (11 `initTrackers`, 13 `getDefaultVisibility()`) | 02's names (`initialize(did:handle:)`, `defaultVisibility`) | 02 owns the API |
| C-43 | 02 Q3 cold-start overlay | on `initialize`, lay queued outbox ops over the painted snapshot with `LocalOverlay` (an improvement over the JS, never worse) | a lost debounced snapshot write can no longer show pre-edit data offline |
| C-44 | 02 Q6 background drain | `app.ethogram.refresh` flushes the outbox (inside `beginBackgroundTask`), re-plans reminders, refreshes notifications and the badge, rewrites the widget snapshot; no timer-based retry loop beyond the JS triggers | the JS triggers plus iOS's own scheduling cover it |
| C-45 | 02 Q7 `markAllRead` with an unparsable date | unparsable dates are ignored by the max; `lastSeen` stays finite | NaN in memory has no meaning; harmless deviation |
| C-46 | 02 Q8 keyboard-shortcuts flag | kept (D-17, per device, key `tracker-keyboard-shortcuts`); row visibility per I-31 | D-17 is decided |
| C-47 | 02 Q9 / 03: who removes reminders on sign-out; who implements 03's `SignOutCoordinator` | TrackerKit `Store/StoreSignOut.swift`: `@MainActor final class StoreSignOut: SignOutCoordinator` over the store, `SpaceStore` and `CheckinDeviceStore`, built by `AppContainer.live()` before `AuthSession` (whose `init` takes it); `resetAfterSignOut` → `CheckinDeviceStore.settleSignOut` → `ReminderCenter.removeAll()` (through 02's reminder sink). **Amended by 25:** it also removes this account's Health device entries (`HealthDeviceStore.removeAll(did:)`, matched by each key's record DID through `SpaceURI`, so a group-space tracker is handled), forgets its overlay rows, and runs Health's row of the account-change hub (02 §3.10, C-129): at `leaving` `.signedOut` and `.forgotten` remove that DID's device entries, overlay rows (`HealthOverlay.removeAll(did:)`, never `removeAll()`) and workout ledger entries, then re-register the observers for what other accounts here link (anchors and hashes only when none does); `.switched` removes nothing (20 C-216). **Amended for P10:** it also runs over 14's `LibraryStore` (`init(…, libraries:)`): `libraries.reset()` at a sign-out (after `spaces.reset(forgetCache: true)`) and at a switch (before the next DID is initialized, so a read in flight never counts the next account's trackers from the left one's records), nothing at forget (02 §3.10) | the coordinator already sequences sign-out; a separate object breaks the AppContainer ⇄ AuthSession init cycle and tests on Linux |
| C-48 | User activity spelling `checkIn` | `app.ethogram.checkin` | §5 spelling rule; nothing shipped yet |
| C-49 | 03 Q8 PostgREST `or=` quoting | quote a value with PostgREST double quotes only when it contains `,`, `(`, `)` or `"` (the rule 03 already applies to `in`); a `did:plc` request is byte-identical to the web's | parity where it matters, safety for exotic `did:web` |
| C-50 | 01 Q3 `1.0 → 1`; Q4 utf8 equality; Q5 optimistic uri | accept all three | semantically identical in atproto; JS `===` is code-unit equality; no JS path reads a missing uri |
| C-51 | 01 Q7 lexicon fixtures | `LexiconFixtureTests` reads `<repo>/lexicons/` by walking up from `#filePath` (six levels from `Tests/TrackerKitTests/Model/`; five would be `ios/lexicons`, which does not exist); never copied; a checkout without it fails, not skips (§4.6) | `lexicons/` is the source of truth; a silent skip would never check it |
| C-52 | 04 Q6, Q7; 05 Q1–Q4; 05 Q7 | non-number `value` reads as 0; drop the `levelWords()` undefined assertion; truncate `scale` to an `Int` 0…6; read scale through `effectiveScale` everywhere except `Challenge` (06 documents `clamp6` with `Number`); CSV time cell for an invalid `createdAt` is `"Invalid "` (byte parity); a retired `timer` input reads back as `toggle` (parity); `getByPath` supports keys, indices and `.length` only | parity wherever a vector or visible behaviour depends on it; no client writes the malformed inputs |
| C-53 | 05 Q10 failed PDS lookup cached for the session | failures cached for 5 minutes, successes for the session | a transient failure should not hide images all day |
| C-54 | 05 Q11 emoji newer than iOS fonts | catalogue and search stay byte-identical to the web (tests); the picker hides glyphs the system font cannot draw (app-side coverage check) | search parity plus no tofu |
| C-55 | 05 Q13, 13 Q9 "Check for a new version" | dropped on iOS; About shows the version line (`AppVersion`) | the App Store updates the app (03 §2.10) |
| C-56 | 05 Q9 EXIF | `ImagePrep` draws every picture again, which strips all metadata (GPS included) | the web does the same, a small picture too since 25 December 2026 |
| C-57 | 05 Q17 bench fixtures | the committed `ios/Tools/export-trackerkit-data.mjs` (05 §4.2 step 0) writes `Tests/TrackerKitTests/Fixtures/*.json`, `Sources/TrackerKit/Resources/*.json` and `Tracker/Resources/Preview/fixture-*.json`; the module-local check-tracker-models fixture (lines 101–311 of the script, `const NOW` to `const eOf`, at `ddecb23`, `2ac5180` and `42a9fe7`) is copied verbatim into `ios/Tools/models-fixture.mjs` with its source line range in a header comment, and the tool imports that copy; `scripts/` is not changed by the port | fixtures must be exact (04 correction 10) and reproducible on every JS change |
| C-58 | 05 Q18 `EntryGuardrails` | confirmed | avoids FoundationModels' `Guardrails` |
| C-59 | 05 Q22, 10 Q7 haptics row | "Vibrate on a tap" shows where the device can vibrate (iPhone yes, iPad no), exactly as the web's rule | parity with the existing rule |
| C-60 | 06 Q3 lone surrogates; Q4 malformed escapes | drop the dangling high surrogate; `parseRecordRoute` returns nil → `NotFoundView` | Swift strings cannot hold lone surrogates; a crash is never right |
| C-61 | 06 Q10, 21, 22 social text from intents and the model | intents and Foundation Models compose and gate social text only through `ShareText`, `ShareCompose.composeBlocker`, `Engagement.canEngage`, `FeedItem.mine`'s privacy filter, `LeakRule` and `HealthGate.mayLeaveDevice` (C-87); a generated post about a space or off-profile tracker is refused by the same gates | one set of privacy gates |
| C-62 | 10 Q8, Q9 fonts and line height | verification tasks on the first Mac build (DEBUG launch assertion on PostScript names and `tnum`); **answered (A4.1):** the 27 SDK has `lineHeight(.exact(points:))`, so a text style sets its line height with it and `CentredInLine` puts the letters in the middle of the line, as CSS does; all PostScript names resolve; Gabarito has `tnum`; Rethink Sans has none and needs none, its digits being one width at each weight | not decisions |
| C-63 | 11 status bar on the check-in cover; sidebar next-check-in text | light status-bar content in both themes (`toolbarColorScheme(.dark, for: .navigationBar)`); the sidebar derives its text from the Home hero model (`SOON_MINUTES` included) | the hero is dark in both themes; p618 finding 14 |
| C-64 | 12 iPad List/Board switch; phone tile long-press | keep Concept D's `Segmented` in the header; a tile tap opens the page, where the panel's content is; a held tile's context menu has Open, Log and Edit over the tile itself, which the system lifts, and only a list row, which isn't a tile, has one made for it as the preview | 12's recommendations; no copy or data change |
| C-65 | 13 Q10 pull to refresh | `.refreshable` on Home, Check-ins, Trackers, Friends, profiles, notifications, leaderboard; not on You or Achievements (store-only reads). **As built:** 13 pages take it, You, an area, a group and a challenge among them, through `pullsToRefresh` (`DesignSystem/Layout/PullToRefresh.swift`), never `.refreshable` itself: under a navigation bar iOS 27.2 never lets go of a refresh control, and it kept every page alive (`PullToRefreshTests`) | refresh where a network read exists |
| C-66 | 20 per-device sync; 18:00 sleep window | "Sync Apple Health on this iPhone" is device-local, on for the device that linked; **amended by 25:** it is `HealthDeviceEntry.syncHere` in `health-device.json` (C-88), not a `UserDefaults.standard` key, and a second device takes over through the link sheet (25 §3.7); sleep uses the 18:00 → 18:00 window ending on the wake day | 20's recommendations; device state never goes in a record |
| C-67 | 21 single `AppShortcutsProvider`; 10-shortcut limit | one provider in `App/Intents/TrackerShortcuts.swift`; 21 picks the ≤ 10 shortcuts from its own set plus 11's and 13's proposals | Apple's limits; 21 owns the intent layer |
| C-68 | 11 `StateToast`, `SignInPrompt` copy keyed by `AuthSession` | as 11 §2.10 with `AuthSession` | rename only |
| C-69 | 13 Mention needs `Hashable` (06) | `Mention: Sendable, Hashable, Codable` (03 file) | synthesis must be in the declaring file |
| C-70 | 06 `PersonRef` lacks did; `AppViewState` lacks offline | §3.16 | 13's needs |
| C-71 | Day key year padding (20 `%04d` vs JS unpadded) | `JSCalendar.dayKey` (unpadded, JS parity) | identical for every year the app sees |
| C-72 | Logging inside pure code (04 `missingLinkCtx`) | `LogSink` (§3.11) | no `os` on Linux |
| C-73 | Live Activity ownership | attributes and controller in `TrackerIntents/LiveActivity/`; UI in `TrackerWidgets/LiveActivity/TimerLiveActivity.swift`; ActivityKit is called only inside `TimerActivityController`, and the controller is called by exactly three things: (1) `App/ClockActions.swift` after each store clock action (screens are foreground); (2) the clock intents' `perform()`, awaited inside it, so a background start counts as coming from the `LiveActivityIntent`; (3) one `AppEffects` observer of `store.runningTimer` calling `follow(_:)` (which reconciles) for clocks changed by `load()` or another device. The clock intents pass `ClockChange.accountDID`, the app's callers the store's `did` (no activity without one); the account-change hub's row 3 ends the account left's activity at `leaving` and reconciles the next at `arrived` (21 §3.5, §11.2). The store never calls ActivityKit | A1: TrackerKit cannot import TrackerIntents, and 02's `TrackerStore.init` has no clock hook |
| C-74 | `OkResult` refusals for intents (02 §3.4) | `OkResult.refusal: StoreRefusal?` (the enum of §3.16, with associated values for the dynamic texts); intents speak `refusal.message`, the exact toast text | one source of words; a guardrail or spaceStore message is not a compile-time literal |
| C-75 | 11 Q1: mixed web and iOS use of one account; which device reminds (A5 only says reminders are on-device) | Reminders are per device: a device reminds only when its own `CheckinDevice.remind` switch is on and notification permission is granted (`remindsHere`, C-12). iOS never registers, reads or removes a web push subscription; a browser and the phone with both switches on both remind (accepted) | the switch is already device-local on the web (`checkinDevice.js`); A5 rules out a server-side arbiter |
| C-76 | 11 residual: Home's one-tap Stop uses `stopClock` + its own toast while the strip uses `stopClockWithToast` | both call `ClockActions.stop()` (12 §1.4, `App/ClockActions.swift`, the port of `stopClockWithToast`): `stopClock()` plus the `ClockWords.stopped` toast, then the Live Activity update (C-73) | same words, one path |
| C-77 | 03 residual: upload-blob maps any error whose message contains "invalid" to 401 `SESSION_EXPIRED` | `ImageService` upload failures show the upload-failure toast of the owning screen and never `SignInPrompt` copy; `needsSignIn` is unchanged (03 already never raises it here). The backend's words for the refusal are "Session expired", so `BFFClient.uploadBlob` tells the two apart by asking: a 401 to an upload has `/oauth/session` read again, and only if that says the session is over does the error keep its words (and the sign-in is raised by that answer, as anywhere); else it has none, and each screen says its own ("Couldn’t save your profile. Try again.") | a PDS validation error is not a sign-out, and a session that did end while a picture was going up is still said |
| C-78 | A1's TrackerKit import list (Foundation, FoundationNetworking, Observation only) vs the specs' `Mutex` (01 `TIDGenerator`, 02 `MemoryKeyValueStore`, 04 `DateWords` cache) | **Amendment to A1:** TrackerKit may also import Synchronization, for `Mutex` only | builds on Linux 6.4.1 and every 27 SDK; the alternative is `@unchecked Sendable` locks, which §6.2 bans |
| C-79 | 10 §4.1 asks for an Acknowledgements row (OFL 1.1: the licence must be viewable); 13 has none | `Screens/Settings/AcknowledgementsView.swift` (owner 13) reads `OFL-Gabarito.txt` and `OFL-RethinkSans.txt` from `Bundle.main`; reached from an `Acknowledgements` row under About in `SettingsRows.rows(...)` (after the version line), pushed as `AppRoute.acknowledgements`; no `Settings.bundle` | one licence surface inside the app, in the Settings grammar |
| C-80 | No spec plans a privacy manifest (22 §10.3 assumes one) | `PrivacyInfo.xcprivacy` in both bundles (§2 row). **Amended by 24 and 25:** the app's collected-data list declares Health and Fitness from the first release, not only once copying ships (what people type into health trackers is already "user provided health data" the AppView indexes, 25 §10.4), Purchase History from N6.5 (24 §9.5), Precise Location once a build can write a workout's route, by Import from a file (12 §7.13) or by copying from Apple Health (25 §2.2), in the manifest as built (25 §10.4, I-106), and User ID, Name, Photos or Videos and Other User Content once the owner confirms (I-12); Search History once the owner confirms I-12's third item, that 14's catalogue searches (a title typed here and sent to Bookhive's or Wikidata's search) count as it (default: declare it, not linked); until the owner confirms, the types waiting on I-12 keep their dictionaries in the manifest's XML comment (25 §10.4). These confirmations follow the front matter's rule like every open question: F7.3 settles them with the owner, and with no answer by then the dictionaries waiting on I-12 go in on their defaults (Search History not linked; User ID, Name, Photos or Videos and Other User Content Linked); the widget's list stays empty; the App Store Connect answers match. **As built (F7.3):** all ten types are declared, Contacts (I-112) among them, on their defaults, and none waits in a comment | App Group `UserDefaults` is a required-reason API; uploads without declared reasons are rejected (ITMS-91053); the label describes the app, not one setting |
| C-81 | The default Health path (I-12 overlay) had no type, file or merge point; TrackerKit cannot import HealthKit | `HealthSource` (TrackerKit protocol, app `HealthSync` implements it, `TrackerStore` takes `health: (any HealthSource)?`), `HealthOverlay` (TrackerKit `@MainActor @Observable`, cache `health-overlay.json` in the app sandbox) and the one selector `effectiveEntriesByTracker`/`readEntries(for:)`, with §3.17's reader rule; overlay entries are synthesized with the same deterministic rkeys as published ones, so a day the gate later publishes moves to the outbox unchanged. **Amended by 25:** the reader rule is 25 §9.5 step 3 (§3.17: per tracker this device reads, overlay replaces stored `auto` entries by rkey, never a manual one), the overlay always receives derived figures, and the glance surfaces read `glanceEntriesByTracker` (C-85) | one merge point keeps Health values out of the outbox and the PDS by default while every screen shows them; the protocol lets previews and Linux tests run without HealthKit (20 §11); with consent per device and per day one tracker can hold copied and held days at once, which the old "overlay only while `publish != true`" rule hid |
| C-82 | 21 §8 puts App Shortcut phrases in `AppShortcuts.xcstrings` | English-only v1 (I-29): phrases stay in code (`TrackerShortcuts.swift`); no `AppShortcuts.xcstrings` until a second language ships | a catalog with one language adds an extraction step and nothing else |
| C-83 | Sensitive Health types: I-12's and 20 §8's lists vs a fail-safe tier | `HealthPolicy`'s allow-list of 14 everyday metrics decides (25 §2.3); every other metric id, including any added later, is sensitive: read-only, its figures only on this device, never copied, never saved to Apple Health in v1, its link kept in `health-device.json` (never the record); New tracker seeds no name for a sensitive preset, starts it Off your profile and says its name and set-up are public data (25 §3.2; I-42, I-46) | a public record naming `menstrualFlow` tells everyone the person tracks it; an allow-list fails safe |
| C-84 | Consent in copy only vs in code | `HealthGate` (TrackerKit, pure) runs before every read, every save and every publish, in 25 §9.4's hold order; publishing needs the record's `health.publish`, a consent receipt on this device no older than the record's `publishFrom` (else `staleConsent`), an everyday type, a matching repo and a day on or after this device's consent day (earlier days only in `.copyPast` within `pastFrom`, as `backfill: true`); the drain re-checks `auto` entry puts at flush and drops held ones with a log line; stopping purges queued puts (`Outbox.removeQueued(where:)`); `apply` writes the receipt first and turns nothing on if it did not reach disk | Apple's express-permission rule and 5.1.2(i); a consent that would be gone after a relaunch never backs a publish |
| C-85 | Glance surfaces (21, 11 §3.9, 13 §18) vs device-only sensitive figures | widgets, controls, the Live Activity, Spotlight and every intent read `glanceEntriesByTracker` (§3.17), which drops the overlay entries of sensitive or device-held links; an intent's dialog for such a tracker is `{name} shows its figures only in the app.`; everyday device-only figures show like any figure (I-22's reasoning); no extension reads HealthKit or asks Apple Health; which intents speak the dialog: 21 C-224 (`GetStreakIntent` and `currentStreak`, through `TrackerSnapshot.figuresInApp`) | lock-screen and Siri surfaces can be read without unlocking |
| C-86 | Copies of a linked tracker | `copyTracker`, `TrackThisToo.copy` (13) and Discover saves strip `health` and never copy a local link; challenge templates cannot carry it (`TEMPLATE_KEYS` in `src/utils/challenge.js` is a whitelist, pinned by a test); onboarding presets carry none of their own, only first run's Health step adds a link; duplicating toasts `Made {Steps copy}. The copy doesn’t use Apple Health.` | a copy would otherwise read Apple Health on a device that never agreed |
| C-87 | Paths off the device (posts, board and chart shares, exports) | each consults `HealthGate.mayLeaveDevice` (true only for no link, a save-only link, or an everyday record-held link with `publish == true`); a device-only Health tracker offers no share action; export and *Your data* read stored entries only, with 25 §7's export note | 5.1.2(i); one gate for every way out |
| C-88 | Health device state in `UserDefaults.standard` (20 §5.4, C-66) vs backups | one file, app sandbox `Application Support/health-device.json` (25 §9.2): per tracker URI `syncHere`, the effective link's `metric` (so `linkedMetrics()` works at `didFinishLaunching` with no store), consent receipts, `limitedFrom`, sensitive links; atomic writes, excluded from backup, `.completeFileProtectionUntilFirstUserAuthentication`; a file that exists but can't be read holds every write until a later `reload()`, and one that reads but doesn't decode (or has another version) is moved aside before the first write | `UserDefaults` is backed up (5.1.3(ii), read conservatively as C-18 does); a failed read must never erase sensitive links or receipts |
| C-89 | Supporter status on iOS (13 §12.7 server-only vs StoreKit) | the backend's union (any provider), or this device's own entitling App Store subscription for this DID; never a subscription carrying another DID's token, nor a tokened one before this DID's token has loaded (`SupportSheetModel.isMine`) | the badge shows at once after a purchase, and on Sandbox for App Review |
| C-90 | Offering a plan | never while the backend's answer is unknown or failed, nor to anyone it calls a supporter through any provider | nobody pays twice (3.1.2(b)) |
| C-91 | Stripe, Patreon and web links on iOS (03 §2.11, 13 §12.7) | none in any storefront; Stripe and Patreon supporters see a read-only line and are never offered a second payment | 3.1.1(a) and 3.1.3 outside the US; one code path (I-49) |
| C-92 | Finishing App Store transactions | after the backend answered verify (200, 409, 400, 422), or at once in the Xcode environment; never on an unverified result or an unreachable backend (which covers the built verify's 401, 500 and 503: the transaction stays unfinished) | the badge is delivered by the backend; StoreKit re-offers unfinished transactions at launch |
| C-93 | Supporters in 03 and 13 vs 24: 03 §2.11 (Stripe link-out), §3.2 `AppConfig.patreonURL`, §3.8's `checkoutURL`/`portalURL`/`patreonURL`/`stripeEnabled`; 13 §11.2's `support` row ("Shown"), §12.7's "iOS: App Review" paragraph and its Monthly/Yearly/Patreon buttons, §12.8 (Stripe's return), §19.2 question 1; §4.3's old `SupportLinks.swift` | 24 owns supporters on iOS: `SupporterService` and `AppConfig` as 24 §6.6, `SupportModel` as 24 §6.7 (13's server rules kept: one read in flight, the 3 s re-read, a failed read keeps what this DID knew, another account's reading never shows, sign-out clears it), the row and sheet as 24 §8 (row shown per `SupportSheetModel.rowShown`, exact copy per §8.3), no Stripe return on iOS. Until N6.5 attaches StoreKit, `offers` stays `.unavailable`, so A5.15 builds 13's Settings with the row shown only to existing supporters, read-only (I-6's old default) | the owner decided I-6 (2026-10-20); one spec per feature, and A5.15 never waits for StoreKit |
| C-94 | Apple Health in 20 vs 25: 20 §0 item 6, §2's purpose strings, §4's "Rules that shape the UX" and the `LinkHealthButton` sketch, §5.4's `UserDefaults` registry, §7's publish path, §8 (incl. the §8.2 consent sentence), §9's sensitive rows, §10's proposal | 25 owns everything the person sees and every consent rule; 20 keeps the HealthKit engine (queries, writes, sync ids, anchors, reconcile, background delivery) and runs it behind `HealthGate`; 20 §9's sensitive rows are direction R only; forward copies start at each device's consent day, the copy-past job is `.copyPast` with `backfill: true`; unlink and delete offer 25 §4.3's choices (keep copied entries, remove saved samples opt-in); per-device take-over per 25 §3.7; `HealthMetric` gains `isWritable` and `HealthMapping` (20 §9's table as data); 20 §8's quotes stay as background | the owner decided I-12 (2026-10-20); 25's precedence line gives it the UX and consent rules |
| C-95 | Health on the screen specs vs 25: 12 §10 (settings sections, *How it's logged*, unit locks, posting, export, delete, duplicate), §11 (New tracker), §7.3.2 (about rows), §12.2 and §12.4's Health bullets; 13 §7.9 (Join), §11.2 (rows), §12.10 (sign out), §18's HealthKit row; 11 §9 (first run), §9.3 (`joinSentence`), §14 (the `From Health` pick); 10 (`PrivacyNote`, `ConceptIcon`) | the screens follow 25 §3–§8 with `HealthWords`' exact copy: the `health` settings section after *From another app* (25 §5); New tracker's *From Apple Health* kind and step-4 *Where its figures go* (25 §3.2); the `appleHealth` row and review screen (25 §3.4, §6); the Join card's consent box, off, Join disabled until ticked, no Apple Health request there, consent written before `joinChallenge` (25 §3.5); the conditional first-run step with every box off (25 §3.1); 11 §14's `From Health: {71.4 kg}` pick is dropped (it would publish a Health figure as a hand entry); 10 gains `PrivacyNote(kind: .device)` and `ConceptIcon.health` | one consent flow and one set of words everywhere a Health figure appears |
| C-96 | Incoming URLs (03 §2.5, 06 §2.21, 11 §1.3; the web's `?signin=` nonce and `/s` param drop) | every URL the app receives (universal link, user activity) runs, in order: `CallbackQuery.stripped` (drops `session`, `did`, `signin`, `error` unread), `ReferralService.captureRef`, `AppLinks.shareDestination(query:)` for `/s?…` (same origin only), then `RouteParser`; a session is taken only from the `ASWebAuthenticationSession` completion (C-15, I-10) | a link carrying someone's session signs nobody in, as on the web |
| C-97 | Signed out (D-22, I-3): 02 §1.19, 11 §2.15, 12 §9.4, 13 §1.5, 21 §3.5, 22 §11.0, 25 §9.5 | the store's `noAccount` guard comes first in every mutation and refuses with no words (`OkResult(ok: false, refusal: nil)`); screens drop every control that writes on `\.isSignedOut`; overlays are refused; intents check the session before the store, entity queries answer `[]` and the rest throw `IntentFailure.signedOut` ("Open the app and sign in first."); Foundation Models and Health copying are offered only signed in | one guard where the data is, words where the user is |
| C-98 | A failed load is never read as none (web architecture rule 9; 05 §2.5.8, §2.36; 11 §2.16; 12 §1.5; 13 §1.3–1.4) | an absence is said only when `missingState == .gone` (a tracker, a page) or `ownRecords == .known` (your own challenges, follows, likes, blocks); until then a screen waits or says it didn't load with Try again. Two retry paths, as on the web: `LoadRetry` (11's screens and 13's) and `MissingRecordView`'s `TryAgainButton` (12), both busy while `store.retrying`; a screen showing its own failed-load card registers with `LoadErrorCenter` so the first-load toast stands aside. A profile whose handle couldn't be looked up is a failed load too, on both | Join rewrites a place, Follow duplicates a follow and a block would be shown in full if an unread list counted as empty |
| C-99 | Own-record helpers (05 asked for `loadFacts`; 03 and 13 call `ownBlockRead`) | `TrackerStore.loadFacts`, `ownRecords` and `ownBlockRead()` (02, §3.18); social reads default `localOutgoing: false` as the web's do, and every caller in 13 passes `ownBlockRead()`'s values; block reads fail closed (03 §2.8.7) | a failed first load never brings back someone you blocked |
| C-100 | Refused tracker writes (02 §1.18; 12 §1.5; 20 §7.3; 21 §3.5) | `refused`, `wasRefused`, `claimRefused` (`String?`, as the JS takes null); one dropped-write toast per drain; a view claims its tracker from `.onChange(of: store.refused, initial: true)` (`.refusedCard(uri:active:)`), with no store counterpart of `useClaimRefused`; a Health copy the server refuses is reverted and derived again on the next pass | the page says it wasn't saved instead of that it is gone |
| C-101 | Motion (spec §3.5, P7.4): 10 §5.5, 11 §2.18, 23 §6.3 | 10 owns the mapping of each `transitionFor` kind (push and pop, the tab switch, an iPad crossfade, a flow's full-screen cover, `AnyTransition.stepSlide`, nothing for the same screen); 11 applies it through `PageTransition.swift`; 23's zoom into the check-in is withdrawn (a flow rises); settings sections keep the system push though the web draws none; sheets keep native motion | one mapping, native where the platform has one |
| C-102 | Back on a public page opened cold (10 §6.2, 11 §2.15, 12, 13 §1.2 differed) | 11's: a tracker or a check-in gets its owner's profile built under it (back title `Profile`); a profile, a challenge or an unknown handle is the stack's root, and signed out on iPhone its back slot is BackLink's `link` form, "What is Ethogram?", to the landing; 10 and 13 now say the same | the web's `usePublicBack`, and the signed-in deep-link rule of 11 §1.2 |
| C-103 | Sign-out clean-up (extends C-47 and C-16; 21 §3.5, §6.4) | `StoreSignOut` also removes the account's Spotlight items before the reset, clears the clock mirror, ends the Live Activity and rewrites the widget snapshot with `did: nil`, through 21's rows of the account-change hub (02 §3.10, C-129) at `leaving`, for every account change (`.forgotten` only ends that DID's Live Activity), the snapshot then written for the next account at `arrived`; an intent-inbox request drained signed out is refused and dropped, never kept for the next account, and one stamped with another DID than the bound one is dropped and logged without its contents (21 C-223) | nothing of one account survives into the next |
| C-104 | 22's `LogCatalog` vs 05's `AgentInstructions.loggableTrackers` (which drops space trackers since P6.18) | `LogCatalog` keeps space trackers (the on-device model sends nothing anywhere) and does not call `loggableTrackers`; the three shared rules are inlined | the agent export leaves the device, the model does not |
| C-105 | Toast placement (10 §9 Toast, 11 §2.10; spec §8 2.4.11) | `ToastHost` publishes the staying toasts' height as a bottom inset, keeps toasts in the band beside `MainColumn` on iPad, puts them at the top of the check-in page with a staying toast first, posts a layout change when a toast with VoiceOver focus inside goes, and holds an action toast for at least `actionTTL` | focus and content never sit under a toast |
| C-106 | Page titles (`hooks/useDocumentTitle.js`, not ported) | each screen's h1 is its navigation title and its scene title, without the web's " · Ethogram" suffix | the native place for the same words |
| C-107 | `remoteReadFailure` needs a status (05 §2.5.8 vs 03's identity errors) | `IdentityResolver` throws `HTTPStatusError(status:, message:)` with the status set and the message keeping "HTTP NNN" (03 §5 vectors); `remoteReadFailure` reads `status` first | missing and failed lead to different words and Try again |
| C-108 | Build order the update added | 05's `HomeModel.rankLine` calls 06's `Groups.gapWords`; 06's `FriendsFeed` and `Engagement` read 05's `OwnRecordsState`; 06's `ShareText` reads 01's `AppInfo`. Port in dependency order (README Phase 2) | |
| C-109 | Phase 8 wire enums (P8.1 to P8.6): 01 §4.5 declares the new keys' enums while 07's draft declared `MeasureDimension`, `UnitSystem` and its own `MeasureUnit` again in `Util/Measure/Units.swift`; 08 and 09 read the rest | the ten enums, cases and raw values only, are declared once, by 01, in `Model/Enums.swift`: `MeasureDimension`, `UnitSystem`, `FieldVisibility`, `RouteVisibility`, `FormEntryMode`, `SportID`, `MetricBasis`, `MetricAggregation`, `MetricPeriod`, `MeasureUnit`. 07, 08 and 09 declare no other enum for these keys; 07 adds its members (`words`, `label`, `base`, `scale`, `pickerOrder`, `factor`, …) to the three unit enums in extensions in `Util/Measure/Units.swift` (C-157), and `MeasureUnit`'s case names are 07's (`inch`, `litre`, `flOz`, `celsius`, `fahrenheit`, `kmh`). Names avoid Foundation's `Dimension` and `Unit`, 22's `Period`, 23's `Route` and 04's `Metrics`; §3.16 lists the three unit enums as declared by 01 and extended by 07. Built (K1.2) | one wire enum per key, as for every other lexicon enum; two declarations of one type do not compile |
| C-110 | `entryMode` is one key with two lists: the game's closed `generic`/`cricket` and, since P8.5, the dataset's open knownValues `generic`/`workout` (01 §2.11 item 11, §4.5, §4.7; 09 §3.6) | `TrackerValue.entryMode: GameEntryMode?` stays the game's; `TrackerValue.formEntryMode: FormEntryMode?` is the dataset's; both read the raw `entryMode`, with `entryModeRaw` beside them. "Is a workout" is 09's `Workout.isWorkout(_:)`, which reads the substrate too, never a lens property; 09's `WorkoutSubject` reads the holder's raw `entryMode`. Built (K1.2) | the game's list is a closed enum and the dataset's open knownValues; one Swift enum would misread one of them |
| C-111 | A joined row's private part (P8.3): the JS keeps and persists the part on the row (`row.part`); 01 §4.4, 02 and 08 (C-168) needed one place for it | `RepoRecord` gains one stored optional, `part: JoinedPart?` (JSON key `part`, omitted when nil, read by `init(persisted:defaultCollection:did:)`), set only by 08's join and cleared by its unjoin; `JoinedPart` carries `uri`, `cid`, `rkey`, `space`, `value`, `entryFields` (nil: the entry had no `fields` key), `lens` and `record`. 02 never writes a joined `value` to the PDS: it starts from 08's `publicValueOf`. Built (K1.2) | a side map in the store would split one row in two |
| C-112 | Space-only collections: P8.3 and P8.4 add `entryPart` and `folderPart`, which must never be written or read in public (`backend/lib/scopes.js` `SPACE_ONLY_COLLECTIONS`; 01 §4.8, 6.8) | `TrackerCollection.isSpaceOnly` is true for `.entryPart` and `.folderPart` only: the store writes them only into the personal space (02's enqueue refuses otherwise), no public read or AppView path ever asks for them, no `repo:` grant names them (C-134), and `allCases.filter { !$0.isSpaceOnly }`, sorted, is `APP_COLLECTIONS`. Built (K1.2) | a part on the firehose publishes the private values it exists to keep |
| C-113 | `unitOverride`'s type: a typed `MeasureUnit` (07) or the raw string on every lens (01 §4.6, §4.7) | every lens types `unitOverride` as `String?` and reads it typed with `MeasureUnit(rawValue:)`; `MeasureUnit.allCases`' raw values are exactly the lexicons' `unitOverride` knownValues, in order (01 6.14 item 13 and 07's tests). Built (K1.2) | an unknown pin must survive a read and a re-encode, and the pin is display only (07 drops one that is not a unit of the dimension) |
| C-114 | The import's rkey (P8.6): 09's `importRkey` builds a TID from a workout's start and its source's hash, which `TIDGenerator` cannot (01 §4.12; 09 §3.2) | `TID.from(micros:clockId:)` (an `Int` and a `Double` overload; the free `tidFrom(micros:clockId:)`) is the one parameterised TID encoder; 09's `WorkoutRoute.importRkey` calls it with `clockId = hash32(sourceId) & 0x3ff`; `TIDGenerator.next`'s output is unchanged. Built (K1.3) | re-importing a file must give the same rkey on every device and in the web app |
| C-115 | Import instants in milliseconds (09's C-181, which this answers): a `Date` round trip does not keep every millisecond (09 §5.1.11), and K1.1's `JSDate` and `ISOTime` neither read nor print V8's extended year, so an extended-year time imports differently (09 §2.2.6, §3.2) | `Util/Core/JSDate.swift` adds `JSDate.parseMs(_:cal:forms:) -> Double?` (`Date.parse` as epoch ms, nil where the JS gives NaN) and `ISOTime.string(ms:) -> String?` (`toISOString` whole: truncated toward zero, `±YYYYYY` outside 0…9999, nil past ±8.64e15 ms); `JSDate.parse` and `ISOTime.string(_ date:)` go through them. Both read V8's extended year (`±YYYYYY`, `-000000` refused, a result past ±8.64e15 ms nil), so whatever `ISOTime` prints reads back; K1.1's `+002026-10-20` row becomes 2026-10-20T00:00:00.000Z (01 §3.6, §4.13). 09's import (R3, R4) reads through them; 02's `importWorkouts` `now` (a `Date`) reads TrackerKit's internal `JSEpoch.ms` (04), the same millisecond, so `JSEpoch` stays internal (02 §2.29). Built (K1.1's 2026-12-17 follow-up, the fold's (d)) | an import's rkey must match the web's to the millisecond |
| C-116 | GPX date forms (09's C-180, which this answers): GPX files carry the date-time with a space for the `T` and RFC 1123, which V8 reads and 01 §3.6's record parser refuses; either 01 adds the forms or 09's `GpxReader` tries them (09 §2.2.2) | 01 adds them: `JSDate.Forms { model, gpx }`. `.model` (the default) is 01 §3.6's record subset, with C-115's extended year; `.gpx` adds the date-time form with one space for the `T` and RFC 1123 (`[Www, ]D[D] Mmm YYYY HH:MM[:SS]` then `GMT`, `UTC`, `Z` or `±HHMM`; a year from 0100; a real day only), as 01 §4.13 pins with its vectors and its refused list. 09's `GpxReader.timeOf` passes `.gpx`; nothing else does. Built (K1.1's 2026-12-17 follow-up, the fold's (d)) | one date parser, in 01, with one set of vectors, and no record read accepts a form the web's writers never emit |
| C-117 | The `.none` lint: 01 §4.5 requires a grep for `.none` compared with an optional of an enum that has a `none` case (`GameResultMode.none`, `GoalChoice.none`), and nothing ran it at K1.2 | 01 owns it inside TrackerKit as `Tests/TrackerKitTests/Model/SourceLintTests.swift` (§4.6): the grep `[!=]= \.none\|case \.none?` over `Sources/`, found through C-51's walk-up from `#filePath`, gated `.enabled(if: insideRepo)` like `LexiconFixtureTests`, failing on a hit outside a `//` comment. 23 §2.2's CI step runs the same grep over `Tracker/`, `TrackerWidgets/` and `TrackerTests/`. Built in TrackerKit (`SourceLintTests`, the fold's (e), 2026-12-17); 23 §2.2's CI step comes with the app targets | inside an optional `.none` is nil, so the wrong comparison compiles with only a warning |
| C-118 | The outbox lock: the JS runs an enqueue's read, stamp and write, a pass's snapshot and `_sent` marks, and a refusal's decision under `underOutboxLock`, because every IndexedDB call awaits (02 §2.26, §3.5) | the lock is the main actor: `addStamped`, the drain's snapshot with its `sent` marks, and `decideRefused` are synchronous `@MainActor` sections with no `await` inside; no lock type and no actor. Never `await` inside these three (§6.4) | the Swift `Outbox` is synchronous (02 §3.5), so a section with no suspension point runs whole; §6.1 already has `TrackerStore` and `Outbox` on the main actor |
| C-119 | A part item's start: the JS carries it as `base` on the item, turns it into the first version and deletes it before storing, while `OutboxOp.base` is an occurrence's merge base (02 §2.3, §2.19, §3.5) | the start is a transient `BatchItem.start: PartStart?`, turned into the first version by `WriteLedger.stamp` and never stored; `OutboxOp.base` stays the occurrence's merge base only | the two uses never meet; one field for both would invite a stored part `base` |
| C-120 | `sameRecord`: the JS compares `JSON.stringify` texts, so a different key order reads as different (02 §1.20, §2.26, §3.2) | `PartVersions.sameRecord` compares `JSONValue`s by value. Where the JS re-sends a record the host already has, or replaces a live op with an equal one, Swift sends nothing more and leaves the op; the host ends with the same record | a `JSONObject` has no key order (01) |
| C-121 | Refusals of a private value (P8.3, P8.4): the row writers toast and refuse a write that would make private space data public or can't save a private value (02 §1.20, §2.26), and `LEAK_REFUSED.folder` changed its words; §3.16's `StoreRefusal` had no case for them | `StoreRefusal` gains `privateLeak` (`message` = `A change that would have made private space data public wasn’t saved.`) and `unsavedPrivate(String)` (the words `unsavedPrivateWords` composes), returned with `ok: false` where the JS toasts them and refuses; `LeakRefusal.folder`'s `message` becomes `A tracker in a group’s space can’t be in an area.` (was `A tracker in a private space can only be in a folder in the same space.`). A row write that saves its public values and toasts the unsaved words returns `ok: true` with no refusal, as the JS | intents and screens read the refusal's words (C-74), so every refused write needs a case |
| C-122 | The units viewer in the store: C-156 removes the JS registry (`setUnitsViewer`, cached by `pref\|did`, 02 quirk 36), so the store must give the viewer and follow the device's region (02 §2.27, §3.4, §3.9) | `TrackerStore.unitsViewer` is a computed, observed property, `UnitsViewer(system: Units.systemFromPreference(preferences.units, locale: clock.locale), did: did)`, reading an observed `localeRevision` that `localeChanged()` bumps; `AppContainer` (§3.15) calls `localeChanged()` on `NSLocale.currentLocaleDidChangeNotification` (I-59's default); `setUnits(_:)` takes `UnitSystem`. An account change needs nothing more: the rebind changes the viewer's inputs (C-127). What every other view reads goes the same way: `AppRootView` hands down `\.storeClock`, `\.locale` and `\.timeZone` from `TrackerStore.viewsClock`, observed through the same revision, and `localeChanged()` is called on `NSSystemTimeZoneDidChange` too, so a date picker's today is the store's. No view or view model keeps a locale or a zone of its own, and words one keeps so as not to work them out again are kept with the calendar and the locale they were made in | the store half of C-156, with no stored copy to go stale |
| C-123 | `heldEntryRkeys`' order (P8.6): the JS follows `entriesByTracker`'s insertion order and caches on its identity; a Swift `Dictionary` has neither (02 §3.4) | walk `trackers` in order, then any other key of `entriesByTracker` sorted, keeping the first holder of each rkey; cached on an `entriesRevision` counter that every write of `entriesByTracker` bumps | the two orders differ only when two trackers hold one rkey, which needs the public repo and a space |
| C-124 | Result enums with a `none` value: the JS `routes: 'none'` and `RouteWriteState`'s `'public'`/`'private'` (02 §3.2) | no result enum has a case spelled `none`: `ImportRoutes.notKept = "none"`, as `ReferralReason.noPending`; `RouteWriteState` spells its cases `` `public` `` and `` `private` `` | inside an Optional `.none` is nil, so `result.routes == .none` would compile and test the wrong thing (C-117) |
| C-125 | A dismissed toast (web PR #167, `LEAVE_MS`): the web draws it leaving before removing it (02 §3.8, §5.22) | `ToastCenter.leaveInterval: Duration = .milliseconds(160)`; `dismiss` marks the toast `leaving` and a Task removes it after `leaveInterval`, never at the fade's end; `isShowing` is false from the dismiss; a second dismiss, or an unknown id, changes nothing. Under Reduce Motion it still leaves for 160 ms, drawn without the fade | parity with the web, and the store's callers that ask whether a toast is still up (the dropped-write count, the unsaved words) see it gone at once |
| C-126 | Await and clock in the area writers and the import (P8.4, P8.6; 02 §2.28, §2.29, §3.4) | the area writers, `seedArea` and `importWorkouts` are synchronous; `importWorkouts` takes `now: Date? = nil` (the store's clock); every `Areas.folderPartFor` call passes `clock.now()` where the JS lets it default; `seedArea`'s `system: nil` is `unitsViewer.system` | in the JS they await only the outbox add (02 §3.4), and 08's `folderPartFor` reads no clock (C-31) |
| C-127 | An account switch (P9.1, D-29): the web reloads into the other account; 03 §2.2a and 11 §2.1 said the stores are rebuilt, 02 and 23 §6.1 that they are rebound, and nothing said what becomes of §3.15's `AppContainer` | the same stores are rebound in process. `AppContainer` keeps every `let` (no `.id(did)` on the root, no rebuilt view tree). `StoreSignOut.switchStores(to:)` calls the hub's `leaving` for the account left (C-129); clears the toasts, the composer queue, the celebration (a deferred one too, `CelebrationCenter.reset()`) and first run; `reset()`s the store (its snapshot written first and kept, with its outbox ops and device keys; `sessionGen` moves) and the space store (cache kept); `initialize`s the store, the notification store and the space store for the next DID; then calls the hub's `arrived`. A sign-out that carries on resets as a sign-out (snapshot and device keys deleted, ops kept), then switches. §3.16's `StoreSignOut` init gains `notifications:`, `toasts:`, `compose:`, `celebrations:`, `onboarding:` and (P10) `libraries:`, whose `reset()` a switch and a sign-out both call, a forget neither (02 §3.10). Owners 02, 03 (`AuthSession`'s calls), 11 (the shell's start-over), 23 (the App) | the views hold the container's instances, and every per-account cache is keyed by DID, so a rebind reaches what the web's reload reaches without rebuilding the view tree |
| C-128 | Writes across a switch: the web's reload aborts the page's requests; in process the switch waits at most 4 s for the drain and the client re-points, so a pass of the account left can still be sending (02 §3.3, §3.7; 03 §3.4) | a write or a read goes out as its own account (a load crosses a switch too, since 26 December 2026): `LiveStoreServices` sends every read and each write (`putRecord`, `deleteRecord`, `spacePutRecord`, `spaceDeleteRecord`, `sendComposedPost` and its card's thumb upload) with the token of the `did` it is given (`client.agent(as:)`, `proxyCall(…, as:)`, `uploadBlob(…, as:)`), never the active one; with no token for that DID it throws `XRPCError(status: nil, code: "ACCOUNT_CHANGED", message: "Signed out of that account.")` without a request, so the op stays queued (status nil stays retryable). The account in use goes by the session in hand, since the Keychain may not have kept it. A group's space is read for a screen the same way (`SpaceService.of(_:)`, `readSpace(…, as:)`, `AppServices.posts(of:)`). An answer to a call sent as another DID never touches the active account's sign-in state (03 §3.4, §5.2 row 36). Owners 02, 03 | under the next account's token the write would land in the wrong repo, or come back 4xx and be dropped, and what the last account still had to load would be asked of the next one's host |
| C-129 | Who tells each module of an account change: 13 named no trigger for its caches, 20, 21 and 25 an "app sink", 24 a boot effect watching the DID, C-47 and C-103 an unnamed sink | one hub carries every account change. `StoreSignOut.leaving(did, why)` (`Leaving`: `.signedOut`, `.switched`, `.forgotten`) runs first on every path, before anything of `did` is reset; `arrived(did)` runs last in `switchStores(to:)` (a switch, an account added at sign-in, a sign-out that carries on), never at launch or at a sign-in with nothing bound. `AppContainer.live()` sets both to the app's `AccountChangeHub` (`App/AccountChangeHub.swift`, §4.3), which awaits each `AccountChangeHandler` (`leaving(_:_:)`, `arrived(_:)`, both `async`) in a fixed order: 1 `IntentInbox`, 2 the shell (11; 12's `TrackersViewState` and `BoardUndo`), 3 the glance surfaces (21), 4 `ReminderCenter` (03), 5 Health (20, 25), 6 Foundation Models' caches (22), 7 `SupportModel` (24), 8 `SocialCaches` and `AppViewTrust` (13) (02 §3.10's table). Each owner's spec states its handler's cases; a handler never throws and puts network or Health work in a `Task`; no module learns of an account change any other way (no boot effect watching `store.did`, no second sink), and a new module that keeps anything per account joins the table. Owners 02 (the hub and its order) and each row's owner | the web's reload reaches every module at once; in process, one ordered list is the only way to be sure the inbox drains as the account left before the shell starts over, and that nothing is missed |
| C-130 | Granular scopes (#166): the BFF tags a 403 `SCOPE_MISSING` with `collection`, `actions` and `base`, and a step-up answer with `retryAfter`; §3.5's `XRPCError` has none, and says `retryable` reads `status` only while the web's keeps a `SCOPE_MISSING` op with `base` (03 §2.3, §3.3) | `XRPCError` (still `Hashable`) gains `collection: String?`, `actions: [String]`, `base: Bool` and `retryAfter: Int?`, each defaulted, set only by the BFF client's failure mapping (a 403 `SCOPE_MISSING`: the three scope tags; a step-up failure: `retryAfter` and `collection`). 02's `retryable` keeps an op on `code == "SCOPE_MISSING" && base`, so it reads `status`, `code` and `base` | web `trackerStore.js#retryable`: with `base` the drain stops with every op kept and signing in again drains them; without it the op is dropped like any 403 |
| C-131 | `SpaceBundle` (§3.7, owner 02) lacks the parts P8.3 and P8.4 read from the personal space (03 §2.8.2, §3.8; 02 §3.3) | `SpaceBundle` gains `parts: [RepoRecord]` and `folderParts: [RepoRecord]` (rows `{ uri, cid, rkey, space, value }`, as `folders`); `SpaceService` fills them only for a space whose type declares `entryPart`/`folderPart` (the personal one), never names them in `failed` otherwise, and names a failed part read in `failed` so 02's merge keeps the parts it holds | a failed read is never read as none (C-98) |
| C-132 | Asking for another app's write access (#166): the web's `requestAccess` navigates away and back with no result, and its `{ returnPath }` builds a page address (03 §3.4; 11 §11) | `AuthSession.requestAccess(_:)` takes no `returnPath` and returns `RequestAccessOutcome`: `.already` when nothing needed adding (no sheet); else it always runs `completeSignIn(callbackURL:)` on the sheet's return (the session state is then the web's exactly) and reports `.granted` only when the return carries `session` and `did`, `.refused(String)` when it carries only `error` (the callback's other-account sentence), `.cancelled` for a closed sheet and `.failed(XRPCError)` otherwise (a step-up refused or unreachable included). The caller is 14's book and film sheets (P10, I-60 settled): `requestAccess` with every collection the library writes (Bookhive's one, or Popfeed's four together) and `AuthSession.hasWriteAccess` with the same list (03 §3.4). The sheet stays open on the outcome with its draft: `.already` and `.granted` clear the refused scope and read the grant again, `.refused` shows its words, `.cancelled` changes nothing, `.failed` shows `AccessWords` and keeps `retryAfter`; a grant never retries the save, which waits for another press (14 §2.11, §3.10, §9.4) | the native return is the bare callback and the screen that asked stays put; an outcome is an addition, not a change of behaviour |
| C-133 | A sign-in to widen the grant (#166) has no reason in `SignInReason` (03 §2.3, §3.4; 11 §2.10) | `SignInReason` gains `.scope`: raised by a `SCOPE_MISSING` with `base`, never cleared by a successful call (`noteSuccess` clears `.reauth` only), cleared by any confirmed session answer and by sign-out. 11 quotes its words | a grant older than the app's scope is fixed by an ordinary sign-in of the same account, so the prompt stays up through later successful calls, as the web's `_noteSuccess` leaves it |
| C-134 | Phase 8 keys in the feed: 03's `FeedService.enrichEntries` (03 §2.8.7, §5.10) carries `dimension`, `unitOverride`, `entryMode`, `sport` and `route`, which 06's `FeedItem` lacked, and 01's `TrackerCollection` had no part collections | 06's `FeedItem` carries `dimension`, `unitOverride`, `entryMode`, `sport` and `route` (`String?` each, absent when they don't apply) and treats `fields` as already the broadcast subset; 01's `TrackerCollection` has `.entryPart` and `.folderPart`, and no `repo:` grant is ever asked for either (C-112, C-151) | a card reads Phase 8's figures and words from the item alone; `enrichEntries` has already cut `fields` to 06's `broadcastItemFields` and gives `route` only when 08's `broadcastRoute` passes |
| C-135 | The native callback (S0.5): the backend built a claimed https kind (`NATIVE_HTTPS_REDIRECTS`) as the one to use, with the scheme (`NATIVE_REDIRECT_URIS`) as the fallback, while `AppConfig.callbackScheme`, §2's OAuth-callback row, C-15 and 23 §6.9 could express only a scheme (03 §2.5, §3.2, §3.4) | the callback is a value with its kind: `AppConfig.nativeCallback: NativeCallback?` (`.https(host:path:)` for an https `oauthCallbackURL`, `.customScheme(scheme)` for any other, nil only without a scheme or an https host) replaces `callbackScheme`, and `WebAuthenticator.authenticate(url:callback: NativeCallback)` replaces `authenticate(url:callbackScheme:)`; `ASWebAuthenticator` maps it to `ASWebAuthenticationSession.Callback`. Release builds set `TrackerOAuthCallbackURL` to the https address S0.5 lists in `NATIVE_HTTPS_REDIRECTS` (I-61); the scheme `app.ethogram://oauth/callback` stays the Debug default and the fallback, with its forced consent page. C-15's no-`CFBundleURLTypes` rule stands. Owners 03, 23 | a scheme-only API cannot express the kind S0.5 built, and any app can claim a scheme |
| C-136 | Several accounts (P9.1): the web's `oauth-client-backend.js` and `useAuth` grew an accounts API with no Swift counterpart (03 §2.2a, §3.4) | `SessionTokenStore` gains `dropToken(for:)`, `setActive(_:)` and `tokenDids()`; `BFFClient` gains `accounts()`, `accountUpdates`, `switchTo(_:) -> AccountSwitch`, `checkAccounts()`, `signOutAccount(_:)`, `forgetAccount(_:) -> Bool`, `nextAccount()`, `updateProfiles(_:)`, and `signOut()` returns the DID carried on as; `AuthSession` gains `accounts`, `switchAccount(_:leavePending:to:)`, `changesLeft()` and `unkeptChanges()` (C-262), `signOutAccount(_:discardClock:)`, `forgetAccount(_:losing:)` (C-258) and `checkAccounts()` (C-196's names); `SignOutCoordinator` gains `flushPending() -> ChangesLeft`, `unkeptChanges()`, `switchStores(to:)`, `deviceClock(of:)`, `forgetAccountOnDevice(_:)` and `resetAfterSignOut(carryOn:)`, which 02's `StoreSignOut` implements (the web's `changesLeft`, the reload, `deviceClockOf`, `forgetAccountOnDevice` and `resetTrackers({ keepDeviceSubscription })`; `carryOn` changes nothing in Swift, 02 §3.10); `SignOutResult` gains `next` and `unkept`. Owners 03, 02 | one API for the screens (11, 13) and the store, named once |
| C-137 | Sign-in errors: `resolveAuthURL`'s failure kept no code, so S0.5's `400 NATIVE_CONSENT_UNSUPPORTED` could not reach the words, and 11 §2.10 and 13 toasted a throw from `AuthSession.login`, which never throws (03 §2.5, §3.4) | `resolveAuthURL` throws `XRPCError(status:code:message:)` with the body's `code`, and `AuthSession.login` sets `authError` to the backend's sentence. `login` never throws: every caller (the sign-in and Create an account, 11 §11.1; the Accounts sheet, 11 §11.3; SignInPrompt, 11 §2.10; the report sheet's Sign in, 13) reads `authError` once it returns, and a prompt or sheet that toasts shows `signInErrorWords(authError)` (error), nothing when `authError` is nil or reads as cancelled. 11's `signInErrorWords` has a native-only row, `NATIVE_CONSENT_UNSUPPORTED` or `consent page` → `Your account’s host can’t show its consent page, so the app can’t sign in to it this way.` The web's `Couldn’t start signing in.` has no iOS case: a missing BFF URL reads `Sign-in isn’t set up on this copy of the app yet.` Owners 03, 11, 13 | `NATIVE_CONSENT_UNSUPPORTED` is an answer to show, never to retry; one way to read a failed sign-in |
| C-138 | The units viewer in 04 (C-156's part for 04): the JS reads the module's registry inside the goal, check-in, readings and dataset code (04 §3.1) | every 04 type that prints or types a measured figure holds `viewer: UnitsViewer` as a stored property beside `cal` and `locale` (the viewer's own `locale` is what a figure is printed in, C-274), with no default, and passes it as `viewer:` to each 07 call: `CheckinFlow`, `GoalEngine`, `GoalText`, `GoalFormModel`, `Readings` and `DatasetSchema`. The composition root builds them from 02's `TrackerStore.unitsViewer`, and a viewer change rebuilds them (cheap structs); an account switch is a viewer change (the stores rebound, C-127), every per-account input (the device settings, the clock memory, the parts state) the active account's (C-197). 07's names as 07 settles them (`UnitsViewer`, `FigureHolder`, a struct, so a `TrackerRef` passes `FigureHolder(trackerRef)`, `FigureOpts`, `FieldRef`, `Figures`, `FigureHelpers`) and 09's (`Workout`, whose functions that read a tracker take a `WorkoutSubject` with a `TrackerRef?` overload, and `Workout.Sport` from `sportEntry(of:)`, C-183). `serializeFields` and `fieldsToRows` take `system: UnitSystem` explicitly, as 05's `buildFields` does | as C-156: no process-wide holder, and a caller can't forget the viewer |
| C-139 | The parts state's absent argument (P8.3): the JS's missing `partsState` reaches 08's defaults (04 §3.6, §3.8) | 04 takes 08's `PartsState` and `PartsHold` as they are; every 04 parameter is `partsState: PartsState = PartsState()`, never an optional: "not passed" and "not read yet" are one state (`read: false, reachable: true`); a caller that knows nothing waits (`loading`) | one state where the JS has one |
| C-140 | Leveling and areas (P8.4): `LevelingInput.folders` was a count, which cannot tell an area from a group's descriptor folder (04 §3.7; 13's `LevelingModel`) | `LevelingInput.folders` is `[FolderRef]`, the store's `state.folders` (never a folder part, which is not in it); `groupNames` is counted with 05's `TrackerList.isSpaceDescriptor`; 13's `LevelingModel` passes the records | the web's `leveling.js` counts both from the records ("Groups you named"), and XP never counts a part |
| C-141 | Two JS functions named `parseClock`: `checkin.js` (`'HH:MM'` → minutes of the day) and `duration.js` (a typed duration → seconds) (04 §3.3, §3.11) | `CheckinModel.parseClock` and `DurationText.parseClock` keep their types' names; neither is exported as a top-level `parseClock` | two functions with different inputs and results; a free `parseClock` would be ambiguous |
| C-142 | The unit system in 05's functions (P8.1): some take `{ system }` defaulting to `units.viewerSystem()`, others read the module's viewer inside (05 §0 fact 23, §3.2, §3.3) | Same as C-156, applied to 05's files (05's reconcile narrowed it to that): a function whose JS takes `{ system }` takes `system: UnitSystem` (`Drafts.buildFields(_:now:system:)`); one whose JS reads the module's viewer inside, directly or through 07's figures, takes `viewer: UnitsViewer`. Neither has a default, and the web's process-wide holder is not ported | as C-156 |
| C-143 | Two public TrackerKit types named `VisibilityChoice`: 05's tracker-level choice (`trackerForm.js`) and 08's column choice (P8.3) (05 §3.1; 08 §3) | 05's becomes `TrackerVisibilityWords`; 08 keeps `VisibilityChoice` for a column's choice | two types of one name in one module do not compile |
| C-144 | The six workout templates in `Resources/onboarding-presets.json` (P8.7): carried as built or rebuilt in Swift at load (05 §3.1, §4.2 step 0; 09) | the resource carries their `fields` and `metrics` as the JS builds them (09 `workout.workoutColumns`, `workout.defaultMetrics`); a test asserts they equal what 09's Swift builds. The resource is built (S0.4); the test waits on 09's `Workout` | a drift between the catalogue and the workout model fails a test |
| C-145 | 05's `ctx` (P8.3): the JS passes the parts state inside `ctx` to `heroModel`, `monthModel`, `mainAction`, `figureSpec`, `workoutWeek`, `workoutBestRows`, `tileModel`, `rowReading` and Home's readers (05 §3.3) | 05's `ctx: TrackerContext?` is 04's `ProjectContext` (§5), which already carries `partsState: PartsState = PartsState()`; no 04 change. The default `PartsState()` and a nil `ctx` both stand for the JS `undefined`, which 08's `privatePartsHold` reads as not read yet, so a private column's figure is held until the caller passes the store's `getPartsState()` | as C-139: one state where the JS has one |
| C-146 | `TrackerPage.metricTiles` with nothing to show: the JS returns one shared frozen empty array, and check-trackers asserts its identity (05 §2.5.11) | Swift returns `[]`; the Swift test asserts `isEmpty` where the bench compares identity | Swift arrays are values |
| C-147 | `TrackerPage.figureSpec`'s result: the JS returns `null`, one spec, or for a workout's head an array (05 §2.5.13) | `[FigureSpec]?`: nil for "prints no such figure", one element for the JS lone object, the distance and the count (or the one the head prints) for a workout's head | `repeatsFigure` reads one shape |
| C-148 | Chart formats: 05 §2.13 and §2.14 had `.duration`, `.real`, `.number` and `FigureFormat`, and Phase 8 adds measured and moving-time charts (05 §3.3) | `ChartFormat` is the one format enum for tiles, widgets and models (`.plain(scale:)`, `.minutesAsDuration`, `.secondsAsDuration`, `.unit(String, scale:)`), and gains `.measured(Measure, FigureOpts)` (07's types; values and geometry stay record numbers) and `.durationSeconds(perSecond: Double)` (a workout's moving time); `text(_ v: Double, viewer: UnitsViewer) -> String`, the other cases ignoring the viewer. A `TileChart.route`'s `isPrivate` is always false (the JS object has no `private` key) | the model stays `Sendable` and `Hashable`, and only the words convert |
| C-149 | The route fixtures (P8.6): the builders the export's routes part needs live only inside `check-routes.mjs` and `check-workout-import.mjs` (05 §4.2 step 0; 09 §4 R0, §5) | as C-57: they are copied verbatim into `ios/Tools/routes-fixture.mjs` and `ios/Tools/workout-import-fixture.mjs` between `// ---- BEGIN verbatim` and `// ---- END verbatim` lines; each run finds the blocks in the scripts by their first line (once in the script) and the line that follows it (several blocks end in a bare `}`), fails when a copy differs, and writes the line ranges into the fixtures' `source`; `scripts/` is not changed. The tool's stale-file sweep also covers `Fixtures/WorkoutFiles/` recursively (files, then empty folders) and never follows a symbolic link (`lstat`), the part hands a workout file's bytes to the parent as base64, and `FIXTURE_NOTES` lists the `WorkoutFiles/` files by folder (pitfall 55). Built at S0.8 (2026-12-17). 09 §5.1.12's walks come from `ios/Tools/route-walks.mjs` with its seed. Applies to 05 (the tool) and 09 (its suites; C-178 stands beside it). Extends C-57 | fixtures must be exact and reproducible on every JS change (C-57), and a copy that drifts from its bench fails the run |
| C-150 | The units viewer in 06 (P8.1): its challenge, group and share functions read the units registry directly or through `figures.js` (06 §3.3 to §3.10) | every 06 function whose JS reads the registry takes `viewer: UnitsViewer` with no default (C-156; the lists in 06 §3.3 to §3.10); one that reads only what a record measures (`challengeMeasured`, `qualifyWords`, `metricOf`, `boardSelfValue`, `draftProblem`, `compatibleTrackers`) takes none. Screens and intents pass `store.unitsViewer`; a post, invite or OG card is composed once in the composer's units, a post's figures in `viewer.forOthers` (C-274) | C-156's part for 06; words composed once keep the composer's units |
| C-151 | A feed item's holder: 07's `FigureHelpers.itemTracker` reads the item's figure fields (C-160), 08's `FieldPrivacy` takes a `TrackerRef`, and 09 §3.6 had `WorkoutSubject(holder: value)`, which drops the `uri` the owner's pin reads (06 §3.4, §6 item 13; 09 §3.6, now `WorkoutSubject(item.holderRecord)`) | `FeedItem` adopts C-160 (`dimension`, `unitOverride`, `entryMode`, `sport` and `route` stored; a computed `figureFields` for `FigureHelpers.itemTracker`) and adds `holderRecord: TrackerRef` (`item.tracker`, else a `RepoRecord` of the tracker's uri with the item's figure fields as its value), which feeds 08's `FieldPrivacy` and 09's `WorkoutSubject(item.holderRecord)` | settles 07's `FigureHolder` against 08's `TrackerRef` without either importing 06, and keeps the `uri` by which 07 finds the owner (`didOfUri`), so an owner keeps their pin on their own items |
| C-152 | Locale numbers at or past 1e21: C-159 asks 06's `JSLocaleNumber.fixed` to expand them as `toLocaleString` does (06 §3.2, §5.1) | one `JSLocaleNumber.fixed`, owned by 06, expanding at or past 1e21 (`fixed(1e21, digits: 0, en_US)` → `"1,000,000,000,000,000,000,000"`, `fixed(1.5e21, digits: 2)` → `"1,500,000,000,000,000,000,000.00"`, never `"1e+21"`, which is `toFixed`'s); 07 calls it | one implementation, the JS's output |
| C-153 | A challenge that stops counting (P8.3): `challenge.js#progress` returns a stopped status when 08's `challengeCountProblem` answers (a private column or total), and 04's `GoalStatus` had no field for it (06 §2.23, §3.6; 04 §3.5) | 04's `GoalStatus` gains `stopped: ChallengeCountProblem? = nil` (08's type: `code` `"private"`, `key`, `label`), set only by 06's `Challenge.progress`; the stopped status is indeterminate with no figure. Every reader of a challenge status tests it before reading a figure (`standingFor`, `boardSelfValue`, `heroReading`; `challengeFigure` through `indeterminate`). Owners 04 (the type), 08 (`ChallengeCountProblem`) | a private value never counts on a challenge, and the screen says why it stopped |
| C-154 | `pickTemplate` and the units (P8.1): 06 needs `dimension` among 01's `ChallengeTemplate.templateKeys` (06 §2.23, §3.6; 01 §4.7) | `templateKeys` has ten keys, `dimension` after `scale`, never `entryMode` or `sport` (those ride only on a workout's template, added by `pickTemplate`'s `withWorkout`); 01 owns the constant, 06 reads it. Already true at K1.2: this confirms it | the web's `TEMPLATE_KEYS`; a challenge matches on its template's dimension |
| C-155 | Not a ruling: 06's reconcile log names this number only as the next free one ("none added (the next would be …)"), and the fold numbered it | none | kept so §7's numbers run on; 06 proposes C-150 to C-154 only |
| C-156 | The units viewer (P8.1): the JS keeps a module-level registry (`units.setUnitsViewer`, filled by `trackerStore.set()` before listeners) that `units.js`, `figures.js` and `figureHelpers.js` fall back to when a caller passes no `system` or `owner` (07 §2.1.4, §3.2 to §3.4; 04, 05, 06, 08, 09 and 13 reach them) | no registry and no module-level holder: `UnitsViewer { system, did, locale }` (07's value; `locale` since 26 December 2026, C-274) is passed as `viewer:` with no default to every Swift function whose JS falls back to the registry, as `locale:` is under C-31. 02's `TrackerStore.unitsViewer` is the one source (computed from `preferences.units`, `did` and `clock.locale`, observed, re-read on the locale notification: C-122). Every port in 04, 05, 06, 08, 09 and 07's second half on a path that reaches these modules without an explicit `system` or `owner` takes `viewer:` too (C-138 for 04, C-142 for 05, C-150 for 06); screens (10 to 13) pass `store.unitsViewer`; 21's intents and widget snapshot format figures with the store's viewer, and the snapshot is rewritten when `unitsViewer` changes. An account change needs nothing of 07: the rebind changes the viewer's inputs (C-127), and a pin reads only for the account bound | a module-level `Mutex` would be legal under §6.2 but shared across parallel Swift Testing suites, and the JS itself treats the registry as only a default |
| C-157 | The unit enums' names and homes (P8.1): 07's draft declared `MeasureDimension`, `UnitSystem` and its own `MeasureUnit` in `Util/Measure/Units.swift` beside 01's `Model/Enums.swift`, and Foundation has `Dimension` and `Unit` (07 §3.1, §3.2; 01 §4.5) | 07's half of C-109: `MeasureDimension`, `MeasureUnit`, `UnitSystem`, never `Dimension` or `Unit`, declared once by 01 in `Model/Enums.swift`, cases and raw values only, with 07's case names (`inch`, `litre`, `flOz`, `celsius`, `fahrenheit`, `kmh`); 07 adds every member (`words`, `label`, `base`, `scale`, `pickerOrder`, `unit(_:)`, `units`, `counterpart`, `system`, `decimals`, `step`, `factor`, `toBase`, `fromBase`) in extensions in `Util/Measure/Units.swift` and never declares them again; §3.16 lists the three as declared by 01 and extended by 07. Built (K1.2: seven dimensions, 19 units) | two declarations of one type do not compile, and Foundation's classes would shadow the short names |
| C-158 | The device's default unit system (P8.1): the web reads its region table (`IMPERIAL_REGIONS`) against the language tag; iOS keeps a Region setting and offers `Locale.measurementSystem` (07 §1.1, §2.1.4, §3.2; 13 §1.3, §12.6 had a rule of its own, C-207) | `Units.deviceSystem(locale:)`: `locale.region?.identifier`, when there is one, against `IMPERIAL_REGIONS` (US, LR, MM, PR, GU, VI, AS, MP, UM: imperial when listed, else metric); with no region, `defaultSystem(identifier: locale.identifier)` (the JS algorithm on the tag, as `Intl.Locale` reads it: 07 §2.1.4; built at K2.1a, so `en_US@rg=gbzzzz` is metric), with `locale` from `StoreClock.locale`; never `Locale.measurementSystem`. It differs from the web only where a region extension (`rg`) is set: iOS follows the Region, the web the language tag. iOS's Measurement System setting is I-66 (default: the table only); the account's Units setting overrides all of it | the web's table, read where iOS keeps the region; `Locale.measurementSystem` is not one to one with the table (MM, PR, GU, VI, AS, MP and UM differ) |
| C-159 | How a measured figure prints (P8.1): the JS printed with `toLocaleString('en-US', …)` (grouped, the shortest decimal rounded half away from zero: 1005 m reads "1.01 km") and types with `toFixed`, and both differ at or past 1e21, where `toLocaleString` prints every digit and `toFixed` the exponent (07 §2.1, §2.3; 06 §3.2) | every figure in 07 goes through 06's `JSLocaleNumber`, never a `NumberFormatter`, in the viewer's `locale` (C-274; it was always `Units.enUS` until 26 December 2026, on the web too); `fixed` expands values at or past 1e21 (`"1,000,000,000,000,000,000,000"`; one implementation, 06's, C-152), and 01's `jsToFixed` returns `jsNumberString(x)` for \|x\| ≥ 1e21 (`"1e+21"`), as `toFixed` does (built) | a figure is rounded and typed the same on every device and on the web |
| C-160 | A feed item's figure fields (P8.1): `figureHelpers.js#itemTracker` reads them from the item (`dimension`, `unitOverride`, `entryMode`, `sport`, the schema), and 07 must not import 06's `FeedItem` (07 §2.3, §3.4; 06 §3.3) | 06's `FeedItem` stores `dimension`, `unitOverride`, `entryMode` and `sport` (C-134) and adds a computed `figureFields: FigureItemFields` (07's type: `tracker`, `trackerUri`, `uri`, `inputMethod`, `unit`, `scale`, `dimension`, `unitOverride`, `fieldSchema` as raw field objects, `entryMode`, `sport`, each only where the JS sets it), which `FigureHelpers.itemTracker` takes; never the item itself, whose `value` is the entry's figure. 06 adds `holderRecord` beside it (C-151) | a card's figure reads from the item alone, and 07 stays below 06 |
| C-161 | Foundation's measurement types for tracker figures: `Measurement`, `UnitLength`/`UnitMass`/…, `MeasurementFormatter` and `NumberFormatter` use other coefficients and rounding than the web's, and Health (20, 25), intents (21) and the on-device parser (22) receive amounts in Foundation's or HealthKit's units (07 §3.3; 20 §5.2; 21 §3.6; 22 §0, §11.1) | none of them is used for a stored or printed figure. Health reads a quantity in its dimension's base `HKUnit` (`.meter()`, `.gram()`, `.literUnit(with: .milli)`, `.degreeCelsius()`, `.meter().unitDivided(by: .second())`) and stores it with `Units.baseToStored` (C-212). Siri, App Intents and the parser take a typed amount in the viewer's unit, store it with `Figures.displayToStoredNumber` and speak or show it with `Figures.measuredFigure`; a unit they receive (21's `IntentUnit`, a `Measurement`'s unit, a word said or typed) maps to a 07 unit id by identity (`MeasureUnit(rawValue:)`, `Units.recogniseUnit`) and 07 alone converts it (`Figures.displayToStoredNumber`, or `Units.displayToStored(.double(x), measure, FigureOpts(unit: u), viewer:)` with the unit forced). Takes in 21's C-218, which adds no rule of its own | Foundation's factors differ (miles 1609.34 against 1609.344, pounds 0.453592 kg against 453.59237 g, km/h 0.277778 against 1/3.6), so 3 mi would store 4828020 against 4828032 and 150 lb 680388 against 680389 |
| C-162 | Names for `trackerMetrics.js` and `metricForm.js` (P8.2): 05 already called `DerivedMetric` and `LiveSession`, and `MetricOption` and `MetricTarget` were taken by 05's `ConnectionForm` and 06's `GroupsDraft` (07 §3.1, §3.6, §3.7; 05 §2.5) | the files are `Util/Measure/TrackerMetrics.swift` and `Util/Measure/MetricForm.swift`, beside 07's first half. A metric is 01's `MetricDef` everywhere (the record, 05's draft, every argument and result), never a second struct; `MetricBasis`, `MetricAggregation` and `MetricPeriod` are 01's (C-109). `DerivedMetric` and `LiveSession` are 07's under 05's names; `metricOptions`' element is `MetricBasisOption` and `targetOf`'s result `MetricTargetRow`; the other new names (`MetricKind`, `MetricProblemCode`, `MetricProblem`, `MetricWindow`, `MetricBar`, `MetricTargetSpec`, `MetricGoal`, `MetricChoice`, `MetricTargetDirection`, `AddedMetric`, `RemovedMetric`, `MetricRemoval`, `MetricChange`) are in no other spec | one type per name in TrackerKit, and one metric type from the record to the editor |
| C-163 | What `trackerMetrics.js` reads from around it (P8.2): counts, plain ratios, free-text figures, durations and the series' labels print in the device's locale, measured figures in the viewer's units, and the windows read the clock (07 §0 fact 21, §2.5; 05 §2.5, §2.13) | `TrackerMetrics(cal:locale:words:)`, built like 04's `Readings` from the store's `StoreClock` (calendar, locale) and 04's `DateWords`; the statics (vocabulary, offers, problems, kinds, scales, target conversions, options, names, keys, `cleanMetrics`) need neither. Every function that reaches 07's first half takes `viewer: UnitsViewer` with no default (C-156), and `now:` has none (C-31). 05's `TrackerPage.metricTiles`, `TrackerPage.workoutWeek` and `BoardTiles.metricLines` take `cal:` and `locale:` and build one from them, as they build `Readings` | as 04's `Readings`: no hidden clock or locale read, and the viewer per call |
| C-164 | The month-and-year words (P8.2): the series' `long` for a month or all time is JS `toLocaleDateString(undefined, { month: 'long', year: 'numeric' })` ("October 2026"), which 04's `DateTemplate` lacked; 07 first named it `monthYearLong = "yMMMM"`, and K1.1 built `monthLongYear = "MMMMy"` (07 §2.5.12; 04 §3) | 04's `DateTemplate.monthLongYear = "MMMMy"`, pinned "October 2026" by `JSFormatTests`; `TrackerMetrics` prints it through `DateWords.string(_:_:)`. Built (K1.1) | the web's words, under the built name |
| C-165 | The units in the metric editor (P8.2): `metricForm.js` calls the core with `{ system, owner: true }`, every figure in it being the owner's, where C-156 gives 07's other functions a viewer (07 §0, §2.6, §3.7; 12 §10.6.1) | each `MetricForm` function that prints or converts takes `system: UnitSystem` with no default and builds `FigureOpts(system: system, owner: true)` and `UnitsViewer(system: system, did: nil)` (with `owner` set the DID is never read); `addMetric` alone takes `viewer:`, for 05's `TrackerPage.figureSpec`. 12's Metrics editor passes `store.unitsViewer.system` | the JS passes the system, and a viewer's DID means nothing where the owner is forced |
| C-166 | 05's draft and the metric rows (P8.2): `TrackerDraft.metrics` was `[JSONObject]?` until 07 named its row type, and the JS editor tests identity (`editMetric` returning the same object) (05 §3.3; 07 §3.7; 12 §10.6.1) | `TrackerDraft.metrics: [MetricDef]?` (nil = the key absent; `EMPTY_DRAFT` has none); 07's `MetricForm` edits 01's `MetricDef` itself, and the identity checks become `==` in 12's editor (C-171). 09's `defaultMetrics` and `metricsForSport` keep record shapes, crossing with `MetricDef(raw:)` and `.raw` | one metric type from the record through the draft (C-162) |
| C-167 | Not a ruling: 07's reconcile log names this number only as the next free one ("the next stay …"), and the fold numbered it | none | kept so §7's numbers run on; 07 proposes C-156 to C-166 only |
| C-168 | 00 §3.3's envelope listing and the joined row (P8.3): every reader of rows must see whether a row is joined (08 fact 8), and the snapshot persists joined rows (fact 9) (08 §3.1; 01 §4.4) | Same as C-111: §3.3 shows `part: JoinedPart?` (JSON key `part`, omitted when nil; `entryFields` written as `null` when nil) and its init parameter, and two rows are equal only when their parts are. Built (K1.2) | as C-111 |
| C-169 | Who declares `PartsState` and `PartsHold` (P8.3): 02 first put them in `Store/Core/StoreTypes.swift`, while 04's `Project`, 05's `ExportData` and 08 are pure `Util/` code that take them (08 §3.4; 02 §3.2; 04 §3.6; 05 §2.5) | 08's `Util/Privacy/PrivateInputs.swift` declares both: `PartsState(read:reachable:)`, whose default `PartsState(read: false, reachable: true)` every 04, 05 and 08 parameter takes, and `enum PartsHold: String, Sendable, Hashable, CaseIterable { case loading, unavailable }`. 02 fills the state (`partsState`, `getPartsState()`) and declares neither; §3 lists them under 08 | `Util/` code must not depend on a `Store/` file |
| C-170 | The web's three hooks over the parts (P8.3, P8.6): `usePrivateInputLocks`, `usePrivatePartsHold` and `useRouteHold` read the store and call `fieldPrivacy.js`, and have no app file to port to (08 §2.3; 02 §3.4) | `TrackerStore+Selectors` (owner 02) gains `privateInputLocks(for:row:) -> InputLocks`, `privatePartsHold(for:entries:) -> PartsHold?` and `routeHold(for:entries:) -> PartsHold?` beside `goalHeld`, each calling 08's pure `PrivateInputs` (`locks`, `partsHold`, `routeHold`) with 02's `privatePartSpace`, `partsAt` and `partsState`; the app adds no file | as §3.18's `ownRecords` over 05's `OwnRecords.ownRecordsState`: the store observes, the rule stays pure |
| C-171 | "The same object" when nothing changes: utils of 07, 08 and 09 return the same array or object when nothing changed, and their benches and callers test identity (08 §0.1 fact 15, §3.5 item 7; 02 §3.2; 12 §10.6.1) | Swift returns an equal value and tests assert `==`; a caller that must know whether anything changed compares (02's `AreaPartsState`, 12's view models before publishing, 12's metric editor, C-166) | Swift values have no identity |
| C-172 | A public route's prior value (P8.6): `fieldPrivacy.js#refusesEntryRoute` compares the stored route with the record's by `JSON.stringify` text, and `JSONObject` has no key order (08 §2.1.10, §5.1.15) | Swift compares them by `JSONValue` equality (order-insensitive). The only difference: a route equal by value but serialised with its keys in another order passes in Swift and is refused in the JS (5.1.15 marks the row). As C-120 for `sameRecord` | it is the same stored route, so nothing can leak |
| C-173 | A folder's `members` that is not an array (P8.4): where `areas.js` reads it (`joinedOrder`, `areaMembers`, `areasWith`) the JS iterates whatever is there, so a string `"x"` reads as its characters, de-duplicated (08 §2.4.4, §3.5, §5.4.4) | Swift reads a non-array `members` as `[]`; a part with a non-array `members` is no part in both (`isFolderPartRow`); 5.4.4 marks the row | no writer stores a non-array (the folder lexicon requires an array and 02's writers always write one) |
| C-174 | The area gate's owner (P8.4): `areaPartGate` is 08's pure rule, which 12's view models switch on, `getAreaPartsState()` the store's, and `areaPrivateWords` and `privateUnsavedWords` take the JS's reason string (08 §3.5; 02 §3.2, §3.4; 12 §2.4, §3.4) | `Util/Trackers/Areas.swift` declares `enum AreaPartGate { ready, loading, unavailable }` with `hold: PartsHold?` (nil for `.ready`); 02's `AreaPartsState` (`partSpace`, `read`, `reachable`, `privateRead`) stays a store type, and `areaGateFor(folder)` returns `AreaPartGate`. `areaPrivateWords` and `privateUnsavedWords` take 08's `PartsHold` (C-169): the JS's `'loading'` is `.loading` and every other reason `.unavailable`, so the store passes `gate.hold ?? .unavailable` and 12 `areaPrivateWords(n, partsLoading ? .loading : .unavailable)` | the rule is pure and 08's; the state is what the store reads |
| C-175 | First run's areas (P8.4): 05's `FirstRun.areaWrites(_ areas: [FirstRunArea]?, …)` assumed a name for `areas.firstRunAreas`' rows, and the idea type such a function would take is not one type (05's first-run idea or 22's `@Generable` `TrackerIdea`) (05 §3.3; 08 §3.5; 11 §9.4) | `Util/Trackers/Areas.swift` declares `FirstRunArea { templateId, name, presetIds, ideaIds }` (the JS row's four keys; 05 reads `templateId`, `name` and `ideaIds`); `Areas.firstRunAreas` takes the kept idea ids, `[String]`, and 11's first run passes `ideas.map(\.id)` | no dependency on whichever type ends up named `TrackerIdea` |
| C-176 | Not a ruling: 08's reconcile log names this number only as the next free one ("the next stay …"), and the fold numbered it | none | kept so §7's numbers run on; 08 proposes C-168 to C-175 only |
| C-177 | Where workout files are read (P8.6): the web reads them in a Web Worker and, where there is none, on the page's thread up to `MAIN_THREAD_MAX_BYTES`, printing `…: it’s too big to read in this browser.` past it (09 §2.3; 12 §7.13, I-77; 23 §6.18) | iOS reads them in a `@concurrent` TrackerKit function (`WorkoutFileReader.read`, after 23's `PickedFiles.read` has the bytes); there is no main-thread fallback, so `MAIN_THREAD_MAX_BYTES` has no counterpart, the too-big line is never produced (`FileProblem.tooBig` keeps its web words for parity tests). **Amended 2026-12-25:** a file over 100 MB reads as damaged, since one of that size holding a single unclosed tag took 2.5 GB. Settles I-77 at its default (a); whether to refuse a very large file anyway is I-70. Applies to 09, 12, 23 | iOS always reads off the main actor, so the browser's fallback and its cap have nothing to guard |
| C-178 | The route and workout-file fixtures (P8.6): 09's suites need the harness's sample files, the bench's FIT files, the import bench's files and the route tracks the web's benches build (09 §5; 05 §4.2 step 0) | 05's `ios/Tools/export-trackerkit-data.mjs` gains a routes part: it runs `scripts/preview/fixtures/build.mjs --check`, copies the four sample files byte for byte to `Tests/TrackerKitTests/Fixtures/WorkoutFiles/samples/`, writes the FIT files 09 §5.2 reads to `…/WorkoutFiles/encoded/` (09 §5.2.3's spec in its six layouts and §5.2.4's cuts, chains and session orders from `encodeFitForTest`, §5.2.4's hand-built `raw-*.fit`, and check-routes' own `bench-*` files) and the import bench's files (`run.gpx`, `rides.fit`, `broken.gpx`, `plan.gpx`) to `…/WorkoutFiles/import/`, and writes `Fixtures/workout-files.json` (each file's sniff, parse head and `readWorkoutFiles`' answer, `previewFile`'s with the file name, for routes off, public and private, with the tracker sport the entry names, none for `encoded/`), `Fixtures/route-tracks.json` (09 §5.1.12's 45 tracks, numbers as strings, with their polylines and lengths) and `Fixtures/workout-import.json` (each import file's `WorkoutFileResult` for routes off, public and private and the sports `run` and `ride`, and the bench's seven-file `readWorkoutFiles` run). Suites decode with `TrackerJSON.decode` (pitfall 43), never `JSONSerialization`; porting `encodeFitForTest` to `Tests/TrackerKitTests/Support/` stays optional. The builders come through C-149's verbatim copies. Applies to 05 (the tool) and 09. Built at S0.8 (2026-12-17: 69 workout files, the three JSONs; `PackageTests` checks them), read by K2.1b's and K2.1c's suites | as C-57: exact, reproducible fixtures; Linux's `JSONSerialization` is not correctly rounded for doubles (47,347 of 108,986 17-digit values off in the last bit) |
| C-179 | Table lookups and the prototype (P8.6): at `2ac5180` `routeParse.js` and `workoutImport.js` looked words up in plain objects (`SPORT_NAMES`, `SPORT_CODES`, `ENTITIES`, `FILE_PROBLEMS`, `WORKOUT_PROBLEMS`), so a prototype member (`constructor`, `__proto__`, `toString`) read as a value (09 §2.2.9, §5.6.4) | a ported table lookup, in 09 and in any spec, reads the table's own keys; a prototype member is never a value. Where the JS result differed (`sportFromFit("constructor")`, `workoutProblemLine(name, "constructor")`), Swift gives nil (a typed `ImportProblem?` can't name such a code). The web's behaviour was a bug, fixed on main by #175 (`42a9fe7`: own keys through `hasOwnProperty.call`, and `routeParse.js#isFileProblem`), so the web now gives the port's results; the rule stays for the port. Precedent: 05's `own(table, key)`, which already reads own keys. The goal code (04, built K2.2 wave 3) reads own keys too, as the web's goal tables do since 25 December 2026; before that they read the prototype: `GoalEngine`'s period words (`PERIOD_LABEL`: a cadence `frequency` of `toString`, `__proto__`, `constructor` or `hasOwnProperty` reads `5 day streak`, where the JS prints `5 function toString() { [native code] } streak`, or `5 [object Object] streak` for `__proto__`), `GoalText`'s word tables (`goal every day`, where the JS prints `goal every function toString() { [native code] }`) and `GoalFormModel.perDay` (`sumPeriod: 'toString'` gives `That is 20 a day.`, where the JS gives `''`); pinned by `GoalEngineTests.rawCadences` (`toString`) and `signedZeros` (`__proto__`, `constructor` and `hasOwnProperty`), `GoalTextTests.wordTablesReadOwnKeysOnly` and `GoalFormTests.aPeriodNamedLikeAPrototypeKey` | a Swift dictionary has no prototype, and the web's results (a function as a sport, a `DataCloneError`, `…: undefined.`) are not behaviour to keep |
| C-180 | GPX times (P8.6): GPX writers emit the date-time with a space for the `T` and RFC 1123, which V8's `Date.parse` reads and 01's record parser refused; V8 also reads lenient ISO shapes (an impossible day rolled over, `T24:00:00Z`, `10/20/2026`, the extended year) (09 §2.2.2) | Same as C-116: 01 adds the two forms (`JSDate.Forms.gpx`) and `GpxReader.timeOf` passes `.gpx`. Any other V8 legacy form, and V8's lenient readings (`2026-02-30T07:00:00Z` → 2 March, `10/20/2026`), read as no time on iOS; so do the date-only forms `2026-10` and `2026` (UTC midnight on the first in V8; with a time too, `2026-10T06:17:05+02:00`), an offset without its colon after a `T` (`2026-10-20T07:00:00+0100`), a one-digit day before a time and junk before a year (09 §2.2.2), which V8 reads and 01's `.model` refuses (K2.1b and K2.1c pin them); `T24:00:00Z` and the extended year are read (01's `.model`, C-115) | one date parser, in 01, with one set of vectors |
| C-181 | Import instants (P8.6): 09's import (`importRkey`, `importTimes`, `sameWorkout`, `importProblem`, the readers) works in epoch milliseconds, a `Date` round trip does not keep every millisecond (about 4 % wrong across 1970 to 2100), and `toISOString` prints a year outside 0000 to 9999 in the extended form and throws past ±8.64e15 ms (09 §2.2.6, §3.2, §5.1.11) | Same as C-115: the import keeps epoch milliseconds as `Double` from parse to print, through 01's `JSDate.parseMs` and `ISOTime.string(ms:)` (nil past ±8.64e15 ms, which `FitDecoder` turns into `.damaged`); `parseMs` reads the extended form back, so 09 §2.2.6's difference is gone. 02's `importWorkouts` passes `now` as `Double(JSEpoch.ms(now))` to `WorkoutRoute.importTimes(startedAt:endedAt:nowMs:cal:)`, never `(t.timeIntervalSince1970 * 1000).rounded(.towardZero)` by hand (§6.4) | an import's rkey must match the web's |
| C-182 | `jsNumber`'s string grammar (P8.6): GPX's `lat` and `lon` and other strings go through JS `Number(s)`, and Swift's `Double(String)` accepts hex floats, `nan` and `inf` and refuses `0b11` and `0o7` (09 §2.2, §5.2.1; 01 §4.2) | 01's `jsNumber(.string(s))` is JS `StringNumericLiteral` after `JSText.trim`: decimal (sign, fraction, exponent, `Infinity`), unsigned `0x`, `0o` and `0b` integers in either case; everything else (`1_0`, `-0x10`, hex floats `0x1p3`, `nan`, `inf`) is NaN. Built (K1.2's `jsNumber(string:)`, every row pinned by `JSCoercionTests`, `"-Infinity"` and `"+Infinity"` among them) | `Double(String)` can't be the whole implementation |
| C-183 | `workout.js`'s inputs (P8.5): its functions take a tracker in three shapes (a store record's `value`, a draft's `config`, the object itself: `modeHolder`) and a sport as a string or null resolved inside each, and 02, 04, 05, 06, 07, 08, 12 and 20 call them (09 §2.5.1, §3.6) | one input, `WorkoutSubject` (`substrate`, `uri`, `did`, `holder: JSONObject`; `init(_ record: TrackerRef)`, `init(substrate:uri:did:holder:)`, `init(jsObject:)` keeping `modeHolder`'s edge cases), and every function also takes a `TrackerRef?`, so store code never builds one; a feed item's is `WorkoutSubject(item.holderRecord)` (C-151). A sport is resolved once at the call site to a `Workout.Sport` (`Workout.sportEntry(_:)`, `sportEntry(of:)`; an unknown or absent id is `Workout.fallback`), and every words, metrics and goal function takes that `Sport`, never a string (`Workout.defaultMetrics(Workout.sportEntry(record.sport))`). Applies to 02, 04, 05, 06, 07, 08, 12, 20 | one typed input in place of three shapes, with the JS's results (the fallback's pace distance is the JS's no-sport km and mi) |
| C-184 | An import's cells (P8.6): `workout.importFields`' result, 02's `ImportWorkout.fields` and 20's `HealthWorkoutCopy.fields` (`[JSONObject]` at `ddecb23`'s pass) had different types (09 §3.6; 02 §3.2; 20 §7.6) | `Workout.importFields` returns `[JSONValue]`, `#fieldValue` objects `{ key, value: .int }` in `WORKOUT_KEYS` order, the type of 02's `ImportWorkout.fields`; a cell whose `toStored` is nil (past `Int`) is left out. 20's `HealthWorkoutCopy.fields` and `HealthWorkoutPlan.heartRate` take `[JSONValue]`. Applies to 02, 09, 20 | a copy reaches `importWorkouts` without a mapping, as `importRows` returns 02's `ImportWorkout` (I-58) |
| C-185 | The HealthKit workout import (20 §7.6) must write what a file import writes, and `workoutImport.js`'s `rowShape` and `rowIsWorkout` are private in the JS (20's C-215; 09 §2.6.6) | `WorkoutImport.rowShape` and `rowIsWorkout` are public in Swift (settles C-215). 20's engine makes 09 §2.6.6's calls and copies none: `WorkoutFile.importProblem` (must be nil), `WorkoutRoute.importRkey`, `WorkoutImport.readerRoutes` (the effective routes setting: nil in a space or where the part can't be written), `WorkoutRoute.storedRoute` inside the call that holds the points, 02's `heldEntryRkeys`, `rowShape`, `rowIsWorkout`, `WorkoutRoute.sameWorkout`, then `WorkoutImport.importRows(_:previews:cal:)` or its three calls (`WorkoutRoute.importTimes` with no `now`, `Workout.importFields`, the route reduced as `importRows` reduces it), then 02's `importWorkouts`. Applies to 09 and 20 | a Health workout and a file of the same run get the same rkey rule, cells and route |
| C-186 | `useWorkoutImport` (P8.6): a React hook holding the files, the reads and the commit, which claims an overlay (`findOverlay`, `setOverlayBusy`) so a PWA update waits, and lets a replace read hide an append still reading (09 §2.7; 11 §2.8; 12 §7.13) | two halves: TrackerKit's `WorkoutImportState` holds the rules (pure, Linux-tested; one ticket per read in flight, so a replace read never hides an append still reading: the web's quirk is not kept), and 09's app-target `WorkoutImportViewModel` (`Tracker/Screens/Tracker/Workout/`, beside 12's `ImportSheet.swift`) holds the picked bytes, runs the reader in a `Task` per read, reads the store and commits. It claims no overlay: neither `findOverlay` nor `setOverlayBusy` is ported. The bytes, previews and candidates never outlive the sheet (never the disk, the snapshot, `UserDefaults`, the outbox, a URL, a toast or a log line), and an account change closes the sheet (11 §2.8). Applies to 09, 11, 12, 14: 14's `LibrarySheetViewModel` (the `.library` overlay, P10) claims no overlay and holds no update either; `useLibrarySheet`'s `useSheetBusy` is not ported (14 §3.10) | an App Store update never reloads a running app, so there is nothing to hold off; the full track stays in memory only (D-28) |
| C-187 | Not a ruling: 09's reconcile log names this number only as the next free one ("the next stay …"), and the fold numbered it | none | kept so §7's numbers run on; 09 proposes C-177 to C-186 only |
| C-188 | Drawing a route (P8.6): 09's `RouteProjection` (`route.projectRoute`'s result: `d`, `start`, `end`, `box`, `width`, `height`, `viewBox`) gave the line only as an SVG path string, while 10's `RouteLine` and 23 §6.19's `RoutePath(points:viewBox:)` draw from points (10 §9.8; 09 §3.2; 12 §7.12) | `RouteProjection` gains `points: [Point]`: the points `d` prints, in its order (rounded to the projection's places, a point equal to the last one written left out), so `d` is exactly those points as `M` and `L` commands (09 §5.1.9). `RouteLine` takes `points` (each mapped to a `CGPoint`), `start`, `end` and `viewBox` (`width` × `height`, never `box`) and never parses an SVG path; `d` stays for 09's parity tests. 12's `RouteFigureView` passes them through, re-projecting for `align: .end` as `RouteFigure.jsx` does. Taken by 09 | a SwiftUI `Shape` draws from points, and parsing the path back would duplicate the projection |
| C-189 | A metric tile whose figure waits for the private parts (P8.3): on the web the caller passes a `Skeleton` as the tile's value, and 12's `MetricTilesView` passed a view (10 §9.9 Tile; 12 §7.11) | `Tile(valuePending: true)` draws an 88pt-wide skeleton in the figure's place, as tall as the value line less 8, with no unit beside it, the title and note kept; 12's `MetricTilesView` uses it rather than passing a view as the value | the line keeps its height, so nothing moves when the figure lands |
| C-190 | How VoiceOver reads a tracker row's metric lines (P8.2): the web reads them as a separate list after the row and its action (10 §9.9 TrackerRow, §12 item 13; 12 §2.5, §2.8) | they are spoken inside the row's open element, after the subtitle, as `label text, target`, then `more` (", " where the drawn line has " · "; 10's `trackerRowSpokenName` and `detailLineText`); the lines themselves are hidden. 12 §2.5 already does this | a row stays two elements |
| C-191 | The route's colour on the import sheet's rows: a route's `--l-mark` on `--sunken` (C-192), a pair `check-tokens.mjs` does not list (10 §3.7) | `ContrastTests` asserts `l.mark` on `sunken` at 3:1 or more in both themes for all seven labels: `ContrastPairs.iosOnly`, 14 checks against `TokenOracle.markOnSunken`, outside the 520-check parity count. Built (K1.4) | the web asserts nothing there, and the parity count stays the web's |
| C-192 | RouteLine's start ring (P8.6): its hole is the colour behind the line, which the web's CSS sets per surface (`Tracker.module.css` from 1000px) (10 §9.8; 12 §7.5, §7.12, §7.13; 13's Friends card) | the hole is filled from the environment's `routeHole` (`RouteHole`, in `Environment+Design.swift`): 12 sets `.canvas` on the iPad tracker page (its head route and History's thumbnails) and `.sunken` in the import sheet's list, FeedCard's `media` sets `.surface`, and everywhere else it is `.page` | the ring reads as a hole on whatever it is drawn over |
| C-193 | A tracker row's metric lines (P8.2): 05's `boardTiles.metricLines` returned 05's own `MetricLines` and `MetricLine`, while 10's and 12's `TrackerRow` takes `details: TrackerRowDetails?` (05 §2.13.3, §3.1; 10 §9.9; 12 §2.5) | `metricLines` returns 10's `TrackerRowDetails?` (TrackerKit `DesignTokens/A11yText.swift`: `lines` of `Line(id:label:text:target:)`, the web's `key` as `id`, and `more`; an empty target or `more` is nil), so 12's rows hand it to `TrackerRow(details:)` unchanged; `MetricLines` and `MetricLine` are gone. A plain value type with no dependency, ported with K2.6 (05's `metricLines`) or before. Taken by 05 and 12 | one type from the model to the row |
| C-194 | The legal pages (web #168): the web draws `/privacy`, `/terms` and `/contact` from `constants/legal.js` (`LegalPage.jsx`), linked from the landing's foot and Settings' About section, and 24 §8.2's link row opened `openURL` (11 §10.3; 13 §11.2; 24 §8.2) | the app does not port `legal.js` or draw `LegalPage.jsx`: `openLegal(_ page: LegalPage)` presents `SFSafariViewController` (11's `SafariSheet`) on `AppConfig.privacyPolicyURL` (Privacy policy), `AppConfig.termsURL` (Terms of use) or `{webAppURL}/contact` (Contact), from the landing's foot (`LegalLinks`), Settings' About section (13, C-206) and the Support sheet's link row (24 §8.2). A link whose `LegalPage.url(_:)` is nil is left out: with no `privacyPolicyURL` (Debug only; Release fails without it, 24 §9.2) the Privacy policy link. I-74 asks the owner (default: this). Owners 11, 13, 24 | one live policy, changed on the web with `POLICY_DATE`, never stale in a binary; the web text is browser-specific and false on iOS; I-48 already puts the iOS sections on that one page, which App Store Connect also links |
| C-195 | A legal link received as a universal link: once I-7 adds `apple-app-site-association`, `/privacy`, `/terms` and `/contact` would open the app, which draws no legal page (C-194) (11 §2.15, §10.3) | the association file leaves out `/privacy`, `/terms` and `/contact`, so Safari keeps them; a link that reaches the app anyway (`publicPageOf == .legal`; `PublicPage.legal` has no `AppRoute`) presents the Safari sheet over the current screen, or over the landing signed out | the pages are the web's, so the browser is their place |
| C-196 | Who ports the web's several accounts (P9.1, D-29): `utils/accounts.js`, `utils/signInIdentity.js`, `services/identityService.js`, the sign-in's steps and `screens/accounts/`; 11's scope table had listed `accounts.js` under 11 (03 §1.24, §2.2a, §3.4, §3.7; 11 §11.1, §11.3; 13 §11.2) | 03 owns the accounts in `AuthSession` (a token per DID in the Keychain, the list in the app's defaults, public fields only, twelve kept; `accounts`, `switchAccount(_:leavePending:to:)`, `unsyncedChanges()`, `signOutAccount(_:discardClock:)`, `forgetAccount(_:)`, `checkAccounts()`; C-136), TrackerKit's `Services/IdentityService.swift` (`IdentityService`: `resolveSignInIdentity`, `resolveSignInHost`, `loadAccountProfiles`; `AccountProfile`) and `Util/Auth/AccountList.swift` (`AccountList`, `AccountEntry`, `DeviceAccount`: `accounts.js`, its words included). 11 owns `Util/Auth/SignInIdentity.swift` (the pure half of the lookup and its words), the sign-in's steps (§11.1) and `Screens/Accounts/` (the Accounts sheet, §11.3, opened by `openAccounts(intent:)`). 13 owns the Accounts row and Sign out's `carryOnWords` line, and points at 11 §11.3. Owners 03, 11, 13 | the list is `AuthSession`'s state and the screens only read it; 13's rows use the list's words too; one sheet, drawn where the overlays are |
| C-197 | An account change on iOS (P9.1): the web's switch reloads the page, so every per-account state starts over and a browser plans one account's reminders (spec §10.32), while on iOS the switch is a store swap in process (03 §2.2a, C-127; 11 §2.1, §2.7, §2.11, §7.4; 12 §1.6, §10.11; 13 §1.3) | when the active DID changes (a switch, an added account, a sign-out that carries on), the shell does what the reload does: every overlay closes, held ones too; the cover goes; the paths empty; the app lands on Home (Welcome back's `to` excepted); the effects' per-account state starts over; the running clock's Live Activity ends. Before it runs, each tab's top screen is asked `canLeave()`, and one with unsaved changes asks its own leave question (I-79 at its default (b), the web's `beforeunload`). Reminders: only the active account's check-ins are planned; a change removes every `checkin.*` request, pending and delivered, and plans the new account's; each account's device settings stay keyed by DID. The start-over, the reminders and the Live Activity are rows of 02's account-change hub (C-129), run at its `leaving` and `arrived`, never by watching `store.did`. Owners 02 (the rebind, the hub), 03 (`AuthSession`, `ReminderCenter`), 11, 21 (the Live Activity) | every per-account state must be named when nothing reloads; local notifications have no endpoint to own, so the web's one account per browser need not carry over, and a tap always opens a check-in of the account you're in |
| C-198 | What a workout's route is drawn on (P8.6, D-28 decision 3): MapKit would put a basemap under it, which the web never draws (10 §9.8; 12 §7.12, §12.3 item 16) | no basemap: no MapKit, no tiles, nothing fetched; a line in the tracker's colour with a start ring and an end dot, through 10's `RouteLine` (the web's `RouteFigure`). Applies to 09, 10, 12 and 13's Friends card | a map fetches tiles and names places |
| C-199 | Reading workout files off the main thread (P8.6): the web uses a Web Worker, and 12 first wrote "a detached `Task`" (12 §7.13; 09 §3.5; 23 §6.18) | they are read off the main actor in `@concurrent` functions (§6.1; 23's `PickedFiles.read`, then 09's `WorkoutFileReader.read`; never a detached `Task`), and only previews cross back to the main actor; nothing read from a file outlives the sheet (never the snapshot, `UserDefaults`, the outbox, a URL or a toast; C-186). The picker is `.fileImporter(allowedContentTypes: WorkoutFileTypes.allowed, allowsMultipleSelection: true)`, each URL read under `startAccessingSecurityScopedResource()` and released. Applies to 09 (its `routeFiles.js` port; 03 leaves that service to 09), 12 and 23 | the full track lives only in memory while a file is read (D-28), and §6.1's form of work off the main actor |
| C-200 | Screens with no artboard: Phase 8's (P8.2 to P8.6: the area page, the metric tiles, a workout's route and the import sheet; 12 §3, §7.11 to §7.13, §12.3 item 14), P9.2's pace on the page (the head's `Since` label, the bar's mark and the pace note, Pace and Checkpoints with Start again and Add, the pace on rows, tiles and the inspector; 12 §2.5, §4.4, §4.6, §7.6, §7.14) and P10's Books and Films (a library's row, tile and one tap, the head with no goal: `This year`, the count, `N this month.`; the foot's `Add a book` or `Log a film`, the `Kept in` row, the shelf, the diary and the watchlist, the iPad rail's shelf in History's place, and the book and film sheets; 12 §2.5, §4.4, §4.6, §7.2 to §7.6; 14 §6 to §9) | the build follows the JSX, spec.md §6 and 12 (and 14), and the web harness's shots stand in as the visual reference: `--variant areas`, `metrics`, `private-fields`, `workouts` and `routes`; `--variant pace` (`tracker-books-pace`, `tracker-sketchbook-pace`, `tracker-films-pace`, `tracker-run-pace`); `--variant library` (`tracker-books-library`, `tracker-films-library`; the sheets through `--click 'Add a book'` or `'Log a film'`, the searches faked, `--writes` showing a save). `pace` and `library` never run together (their Books and Films share names) | there is no artboard to read a screen against, and the harness draws the web as built |
| C-201 | Line breaks in a figure (P8.2, P8.6): the web's `keepUnit` (`MetricTiles.jsx`) and `keepParts` (`History.jsx`) are module-private screen helpers (12 §7.5, §7.11, §13) | they live in TrackerKit, `Util/Trackers/LineBreaks.swift` (`keepUnit(_:)`: the last space before the last word becomes U+00A0; `keepParts(_:)`: every space inside each ` · `-separated part), with `LineBreaksTests`, so any screen that prints a figure with its unit keeps the unit on the figure's line; the views never insert the no-break space themselves | one tested rule, so a unit never wraps alone at phone width |
| C-202 | Focus when an area's sheet opens (P8.4): the web's touch rule (`utils/mobileAutofocus.js`) blurs a field focused on mount, except one marked `data-tap-focus` (12 §3.2, §3.6) | no field in an area's sheets takes focus on open on iOS (Edit details' Name, Add to {area}'s search), as for every sheet in 12; the one field that does is New area's Name after `Next` on Start empty, because that tap brought it in | every iOS device is a touch device, and the keyboard rises only for a field the person's own tap brought in |
| C-203 | The parts of a tracker's settings and New tracker with no artboard: Phase 8's (P8.1 to P8.7: Measures and a measured Unit, Sport, Areas, a column's Who can see it, the workout editor and Routes, Metrics, the export notes and the sport grid; 12 §10, §11, §12.3 item 14), P9.2's and P9.3's goal plan (Counts, By when and Checkpoints in the Goal section and New tracker's goal step, and the checkpoint blockers; 12 §10.6, §10.11, §11.5) and P10's (New tracker's Books and Films with `LibraryDraftFields` and `Count the books you’ve already finished`, and settings' `LibrarySectionView` in From another app's place; 12 §10.9, §11.3, §11.4; 14 §6.5, §9.7) | extends C-200: the build follows the JSX, spec.md §6 and 12 §10 and §11 (and 14), and the harness's shots of `…/edit[/:section]` and `/trackers/new[/all]` stand in as the visual reference: `--variant metrics`, `private-fields --spaces`, `workouts` and `routes --spaces`; `--variant pace`'s `tracker-books-edit-goal-pace` (`settings:Books/goal`); `--variant library`'s `tracker-books-edit-library` (`settings:Books`) | as C-200 |
| C-204 | Copy helpers in the web's screen files (P8.1 to P8.6): `removalWords`, `stopsWords` (`TrackerSettings.jsx`), `privateExportNote` (`MoreSection.jsx`), `detailWords` (`create/Preview.jsx`), `unitsByKey`, `unitChoice` (`WorkoutEditor.jsx`), `nameExample` and `sportOptions` (`DetailsFields.jsx`) are module-private there (12 §13) | they live in TrackerKit, `Util/Trackers/SettingsWords.swift`, with vectors (`SettingsWordsTests`), so the views print them and never build the sentence | the words are tested in one place, as the rest of 12 §13 |
| C-205 | Making the personal space (P8.3, P8.6): the store never makes it (02's `privatePartSpace()` is nil until it exists), while a Save or a Create that makes a column or the routes newly private needs it before any write names it (12 §10.11, §11.7, §12.3 item 18; 02 §3.4) | only a Save or a Create that needs it makes it (a column or routes newly private, a new form with a private column), through `readyPrivateSpace(needed, online:)` (over 02's `SpaceStore.ensurePersonalSpace()`) before any write that names it; where it can't be made (offline, or spaces not working here) nothing is written and a toast says why (`PRIVATE_SPACE_OFFLINE`, `PRIVATE_SPACE_UNAVAILABLE`). The store never makes it. Applies to 02, 03 and 12 | a private value must never be written public while the space is missing |
| C-206 | The legal rows in Settings (web #168): Settings' About section links `/privacy`, `/terms` and `/contact`, and 13 §11.3 gives no row that opens a sheet a link trait (13 §11.2) | the `Privacy policy`, `Terms of use` and `Contact` rows open 11's `openLegal(_:)` (the Safari sheet of C-194), drawn as rows with the link trait and a chevron, no value, Settings only (not You), each left out when its `LegalPage` URL is nil; iOS draws no legal page | what opens is a web page, not a sheet of the app's own |
| C-207 | Withdrawn: 13 proposed its own rule for the device's default unit system (13 §1.3, §12.6) | Same as C-158: `Units.deviceSystem(locale:)`, the Region against `IMPERIAL_REGIONS`, never `Locale.measurementSystem`; 13 proposes no rule of its own | 07 owns it |
| C-208 | A Health workout's key (P8.6, D-28): 20's invariant 6 keys every Health-derived event entry by `deterministicRkey` over the tracker URI and the sample's uuid (C-8), while a workout row must upsert as the file import's does, and `companion-app.md` says only "prefixed by the platform" (20 §7.2, §7.6; 09 §2.6.6 step 3) | `HealthWorkouts.sourceID(_:)` = `sourcePrefix` (`"healthkit:"`) + `HKWorkout.uuid.uuidString`, passed as given (upper case); the row's rkey is `HealthWorkouts.rkey(_:cal:)` = 09 `WorkoutRoute.importRkey(sourceID, startedAt:cal:)` with `startedAt` the record's ISO string (nil, a start before 1970, is skipped as `.noKey`). It is invariant 6's one exception and amends C-8's `deterministicRkey` rule for workout trackers; workout rows are additive only (a workout deleted in Apple Health leaves its copied row, I-85). A web companion, if one is ever built, uses the same string (a web docs note). Owner 20 | a re-read upserts the same record; `HKDeletedObject` carries no start, so no key can be mapped back |
| C-209 | A workout tracker's view (P8.6): 25 §9.5 step 3 replaces a stored entry by its overlay entry of the same rkey, but an imported row edited by hand keeps `auto`, and may carry a note, a title, photos or a part (20 §7.6; 25 §2.6, §9.5; 02 §3.4) | for a workout tracker this device reads, `effectiveEntriesByTracker` gives the stored rows as stored, never replaced by an overlay row; on this device only, a stored row named in the plan's `heartRate` (by its own rkey or a `sameAs` pair) gains the `hr` and `hrMax` cells it lacks, never another key and never losing one (display only, C-231); then the overlay rows that match no stored rkey, aren't in the ledger's `copied` and have no `sameAs` pair. It replaces 25 §9.5 step 3 for workout trackers only (`HealthWorkoutViewTests`). Owners 25 (the rule), 02 (`effectiveEntriesByTracker`), 20 | 25's replace-by-rkey would hide the edit, the note and the photos |
| C-210 | 25's drain re-check (§9.5 step 4) and purge on stop (step 5) act on a tracker's queued `auto` entry puts, but on a workout tracker a hand edit and a file import are `auto` too, and an entry put dropped or purged could leave its part op (20 §7.6; 25 §9.5; 02 §3.5) | `OutboxOp.origin: String?` (encodeIfPresent; the one op field with no web counterpart) is `"health"` on the ops the Health pass queues, through `importWorkouts`' `origin:` (C-211); every other writer leaves it nil, so their ops encode as the web's. The re-check and the purge act only on ops with it, on every tracker since 2026-12-26 (a copied session with a note, or put back with Undo, is `auto` too and was dropped), and dropping or purging such an entry put also removes the part op queued with it (the same rkey, the personal space). Owners 02, 25 | neither may drop a person's own edit or a file import, and no private part lands for an entry that didn't |
| C-211 | `importWorkouts` for Health (P8.6): the web's takes the tracker, the rows and `{ now }`, while a Health copy needs its own `backfill` (days before the consent day), the copies' visibility (I-82) and the op mark (C-210) (20 §7.6; 02 §2.29, §3.2, §3.4; 09 §2.6.6 step 8) | `importWorkouts(_ t: RepoRecord, _ workouts: [ImportWorkout], now: Date? = nil, visibility: String? = nil, origin: String? = nil) -> ImportResult` and `ImportWorkout.backfill: Bool? = nil`: true forces `backfill`, nil keeps the 48 h rule, a held row still keeps its own; `visibility` nil is the tracker's, as on the web; `origin` is stamped on every op it queues. Called without them it behaves as the web. 20 passes `backfill: b \|\| importBackfill`, `visibility: "unlisted"` and `origin: "health"`. Owner 02 | one writer, so a file import and a Health copy split, key and queue a row alike |
| C-212 | Health units (P8.1, D-24, D-25): a measured tracker stores its dimension's base unit at 07's fixed scale, while 20 stored Health figures in a unit `preferredUnits(for:)` picked at link time (01 `toStored`, mass as kilograms × 1000, written back as grams ÷ 1000) and 25 §3.2 chose a unit with a `Segmented` (20 §5.2, §6.2, §9; 25 §0 item 9, §3.2, §5; 07 §3.3) | a measured tracker linked to Health is read in its dimension's base `HKUnit` (`gram()` for mass, `literUnit(with: .milli)` for volume, `meter()` for distance) and stored with 07 `Units.baseToStored` (C-161); a save converts the stored integer with 01 `fromStored(_:scale:)` and saves it in the same `HKUnit` (714000 at g @ 1 → 71400 g), never through the display unit or the pin (`gramUnit(with: .kilo)` from grams ÷ 1000 is the fallback, for reads and saves, if `gram()` isn't there). `preferredUnits(for:)` picks no stored unit: 25 §3.2's `Measures` row locks while linked (`Fixed while it fills in from Apple Health.`) and its Unit row is the owner's pin, open, display only. Caffeine stays free-text `mg`, never mass. Owners 20, 25 | one base unit for every reader (D-24), with no display unit in a day's sum (20 §7.2 invariant 5) |
| C-213 | A workout tracker's read types (P8.5, P8.6): it reads more than `workoutType()`, and asking for every type at once would ask for heart rate and routes a tracker never keeps (20 §4, §7.6; 25 §2.6, §4.5, §10.1) | its read types follow its columns and routes (20 §4's table): `workoutType()` always; the sport's distance type while `distance` is on; `activeEnergyBurned` while `calories` is on; `cyclingCadence` for a ride with `cadence` on; `heartRate` only while `hr` or `hrMax` is on; `HKSeriesType.workoutRoute()` only while routes are on; each asked for when it is turned on, alone. `HealthLinkRegistry.linkedSampleTypes()` adds `workoutRoute()` while a reader's routes are on; routes Off reads no route. Owner 20 (25 for the words) | App Review 5.1.1(iii) and 5.1.2(i), and the HIG's "only when you need it" |
| C-214 | Check-ins and hand logs for a workout tracker linked to Health (D-19, I-83): C-8's `logsItself` keeps a tracker that fills itself in out of check-ins and refuses hand logs, and D-19's `importedRowsOn` could read the overlay (20 §7.6; 05 §3.1, §3.3a; 11 §4.7, §14; 25 §0 item 8, §3.2, §3.6, §7) | a workout tracker's Health link never makes `Connections.logsItself(_ t: TrackerRef?, device: HealthDeviceEntry?)` (no default) true, so it stays loggable by hand and through intents and is asked in check-ins (`CheckinChoice` open for a workout preset). 11's `importedRowsOn` reads the store's stored rows, never `HealthOverlay`: only a copied, stored `auto`, non-`backfill` row of that day answers a card, and a hand answer and the Health run of it pair by 20 §7.6's step 8 match. Owners 11, 05, 25 | a run without a watch is still a run, and an occurrence naming a device-only row would publish the workout's start |
| C-215 | Settled: 20 asked 09 to expose its Swift port of `workoutImport.js#rowIsWorkout`, private in the JS, for its plan's step 8 rather than copy it (20 §7.6) | Same as C-185: `WorkoutImport.rowShape` and `WorkoutImport.rowIsWorkout(_:startedAt:date:distance:cal:)` are public in Swift (a row with a start: `WorkoutRoute.sameWorkout`; one logged by hand: the same local day and `WorkoutRoute.sameDistance`), and 20 calls them | 09 owns the match |
| C-216 | Health clean-up with several accounts (P9.1, D-29): C-47 as amended by 25 forgets the overlay and stops the observers on sign-out through an app sink, as if one account were here, so `HealthOverlay.removeAll()` would drop the account carried on as, while the observers serve every account's links (20 §7.3; 25 §0 item 10, §7, §9.2, §11.1; 02 §3.4, §3.10) | `HealthOverlay.removeAll(did:)` (02 `Store/HealthOverlay.swift`) matches each tracker URI's record DID through `SpaceURI`, as `HealthDeviceStore.removeAll(did:)` does; C-47's "forgets its overlay" calls it for the DID left, never `removeAll()`. Health's row of the account-change hub (row 5, C-129): at `leaving`, `.switched` stops and removes nothing; `.signedOut` and `.forgotten` remove that DID's device entries, overlay rows and workout ledger entries (`HealthWorkoutLedger.removeAll(did:)`), then re-register the observers for the types other accounts here link (none: stopped, background delivery off); anchors and hashes go only when no account here has a link. At `arrived` it starts the next account's `reconcileRecentDays()` in a `Task`, whose copies wait for its whole load. The pass acts as `tokens.activeDid()` only; a switch's `sessionGen` drops a pass in flight. Owners 02, 20, 25 (C-47's text) | the account carried on as keeps its own; the observers start before any account is bound |
| C-217 | An empty Health copy (P8.6): plan step 10 checks `importFields(tracker, summary)`, hr included, while the copy is built from `copySummary` (hr and hrMax removed, I-81), so a tracker with only `hr` or `hrMax` on got a copy with no cell that 02's `importWorkouts` skips as `invalid` on every pass (20 §7.6 steps 10, 11, §11) | step 11 makes no copy of a workout whose copy would hold no cell (`Workout.importFields(tracker, HealthWorkouts.copySummary(summary))` empty), a route or not: it stays an overlay row only. Step 10 still reads the full summary (`.noFigures` when it fills no column), since the overlay row keeps hr. Vector: only `hr` on, `{ 10200.4 m, hr 151.6 }`, routes off → an overlay row with `hr 152`, `copySummary` `[]`, no copy. Owner 20 | the web's `importWorkouts` refuses a row with no fields, part or route |
| C-218 | Folded into C-161: 21 proposed that no figure enters a record through Foundation's `Measurement.converted(to:)` or `UnitConverter` (21 §3.6; 22 §0 item 11, §11.1) | Same as C-161, which took in its one addition: a `Measurement`, or a unit said or typed, that an intent or the parser receives maps to a 07 unit id by identity (`.kilometers` → `km`, `.miles` → `mi`, …) and only 07 converts it; 21 keeps its text as C-161's reasons for intents | Foundation stores 3 mi as 4828020 against 4828032 and 150 lb as 680388 against 680389 |
| C-219 | A unit in a queued intent (P8.1): an intent run outside the app queues an `InboxRequest` the app replays later through the store (C-16), but a measured figure is read in the account's units, which may change before the replay; and a workout row may hold a private value that only the store's split may place (21 §3.6, §7.12; 00 §3.17) | `InboxRequest.Kind.logNumber(trackerID:stored:)` carries the stored integer (was `value:`), worked out at intent time by `IntentLogging.resolveNumber(_ t: TrackerSnapshot, value:unit:)` from the snapshot alone (a measured figure: 07 `Units.displayToStored` with the unit forced; free text: 01 `toStored(value, scale:)`), so the app and `InboxIntentService` store one integer. `logWorkout` has no kind: `InboxIntentService.logWorkout` throws `IntentFailure.openApp` (`Open the app to log this.`), and `LogWorkoutIntent` runs `.main`. §3.17's "exactly the mutating TrackerIntentService methods" and C-16's list of kinds read "every mutating member but `logWorkout`, which a non-app process refuses". Owners 21, 02 | a replay hours later stores what was said |
| C-220 | Figures on glance surfaces (P8.1 to P8.5): measured figures print in each reader's units with the owner's pin, and widgets, controls, snippets, entity subtitles and Spotlight run with no store (21 §10.3; C-16) | no glance surface converts a figure: the app works each one out through 07's figures in the account's units with the owner's pin when it writes the widget snapshot or builds an entity (`TrackerSnapshot.unit` is 07 `Figures.figureUnit`; a measured goal's label and a workout's `27.5 km this week` arrive as text; a private distance whose part isn't read says `Done`), and rewrites the snapshot and reloads the timelines when the Units row or a pin changes (the writer's debounce, C-16). No metric reaches a glance surface in v1 (I-92). Owner 21 | the reader of every glance surface is the account's owner, and one conversion keeps them equal to the app's figures |
| C-221 | Folder pickers (P8.4, D-27): a public folder is an area, a group's descriptor folder is never listed, and an area with personal-space trackers keeps its whole order in its `…folderPart`, while 21's Focus filter and Today widget listed every folder by its public `members` (21 §3.6, §6.1, §10.1, §12) | every folder picker the system shows (the Focus filter, the Today widget's configuration) lists areas only (08 `Areas.isAreaFolder`; `FolderQuery` lists `TrackerIntentService.folders()`), never a group's descriptor folder. `FolderSnapshot.memberIDs` is 08 `Areas.areaMembers(…).order` (personal-space members included, trackers only, an `unavailable` slot dropped), kept only in the App Group snapshot, never a donation or the Spotlight index. The widget and Home under the Focus filter by it: the widget in that order, as the area's page, while Home keeps the order it always has (the check-ins', then the account's). An area deleted since, one of another account, or one with nothing in it to log (empty, or only projects and trackers that fill themselves in) reads as no area (every tracker), never an empty widget or Home. The week's table under a Focus is of the area's trackers and says so. Words say Area; the code keeps `FolderEntity`. Owner 21 | the Focus and the widget show what the area's page lists; Home's rows stay where they were when a Focus comes on |
| C-222 | Intents, widgets and Siri with several accounts (P9.1, D-29): one account is active (03 §2.2a), while widgets, controls, Siri, Spotlight, donations and the Live Activity run outside the app or across an in-process switch (21 §3.5, §6.3, §6.4, §9, §10.1, §11.2, §12; 02 §3.10; 12 §12.2; 13 §18; 22 §11.9; 23 §6.9) | one widget snapshot, holding the active account (`did` names it). Every intent, entity query, widget, control, Siri phrase, Spotlight item, donation, the Focus filter and the Live Activity act as that account only (the store's `did` in the app, the snapshot's outside it): no account parameter, picker or per-account widget. An id whose record DID (through `SpaceURI`) isn't the active account's never resolves: `trackers(ids:)` drops it, and a query that drops every id for that reason, or a mutating member given one, throws `IntentFailure.otherAccount` (I-93). Row 3 of the hub (C-129): at `leaving`, `.switched` and `.signedOut`, the account's Spotlight items and donations are removed, its Live Activity ended, the clock mirror cleared and the snapshot rewritten with `did: nil`, then every timeline and control reloaded; `.forgotten` only `end(accountDID:)`; at `arrived`, the next account's snapshot, the reloads, the mirror, `reconcile(with:accountDID:)`, its Spotlight items and `updateAppShortcutParameters()`. `show(_:accountDID:)` updates only that account's activity; another's ends, never retargeted. Owners 21, 02 (the hub, the writer), 03 (the pointer) | one snapshot per DID would need the pointer to pick a file, go stale while inactive and reach a store that isn't bound |
| C-223 | The intent inbox across an account change (P9.1): an `InboxRequest` carried no DID, so a tap queued as one account could replay into the next (21 §3.5; 02 §3.4, §3.10; C-16, C-103) | `InboxRequest.did: String`, required, stamped when queued (the widget snapshot's `did` for `InboxIntentService`). `IntentInbox.drain()` runs first at the hub's `leaving` (row 1, C-129; `.switched`, `.signedOut`) into the store still bound, so a tap made as the account left is written as it and its ops go out with its token (C-128), kept keyed to that DID until it is bound again; **amended 2026-12-25:** a request whose `did` isn't the bound DID stays in the file and waits for that account (`InboxFile.take(where:)`), as does one drained while signed out, and one whose tracker this load could not read; before, a refused launch or a switch threw a tap away. Owners 02 (`InboxRequest`, `IntentInbox`), 21 | a write never lands in an account it wasn't made for |
| C-224 | C-85 gives the dialog `{name} shows its figures only in the app.` but names no intent that speaks it (21 §3.5, §7, §10.3; 25 §9.4) | `TrackerSnapshot.figuresInApp: Bool` is true when 25's `HealthGate.onGlanceSurfaces` is false for the tracker's link on this device (sensitive or device-held), set by the snapshot writer and read by the facade in or out of the app. The facade's `streak` throws `IntentFailure.figuresInApp(name)` for it, so `GetStreakIntent` and `currentStreak` give no figure; `GetTodayProgressIntent` and `TodaySnippetIntent` count it by `glanceEntriesByTracker`, as the Today widget does, naming it without a figure; the logging intents (`LogValueIntent`, `MarkHabitDoneIntent`, `RateMoodIntent`, `LogWorkoutIntent`) speak only the value said, so none speaks the line. Owners 21, 25 | only a figure read back can show what stays on the device (C-85) |
| C-225 | Idea shaping after Phase 8: web `spec.js` gained `measures:` and `unit pin:`, and New tracker gained A workout, metrics, a column's Who can see it, areas and routes (P8.1 to P8.7) (22 §0 item 11, §11.2; 05 `TrackerForm.setMeasure`, `pickSport`) | `IdeaSpec` writes a unit as free text (`unit: km`), never a `measures:` or `unit pin:` line, and nothing for `entryMode`, `sport`, metrics, a column's visibility, areas or routes; its `Kind` has no workout case (a workout is New tracker's kind A workout, its sport chosen on step 1, I-95), and it writes no `by` date, `from` or checkpoints (P9.2), a total per period being written with `current` (22 §11.2). A unit 07 recognises (`Units.recogniseUnit`) is offered in New tracker's How you log it (`Measure as distance`; mass `Measure as weight`), running `TrackerForm.setMeasure` when tapped, never applied by the model; a shaped first-run idea keeps its free-text unit, and settings offer the measure until the first entry (I-94). Owner 22 | a measured spec reads goal figures in the base unit, so the model's `reach 20` (km) would store 20 m |
| C-226 | Foundation Models' caches with several accounts (P9.1, D-29): the device caches of generated text were per device, and an account change is an in-process swap (22 §11.0 rule 9, §11.3; 02 §3.10) | every cache of generated text keys by its account: a reflection by `(did, ISO week)`, a chart reading by its tracker URI, a tag by its entry URI. A switch keeps them; signing out of an account or forgetting it removes its entries at `StoreSignOut.leaving` (`.signedOut`, `.forgotten`; nothing at `arrived`), row 6 of the hub (C-129). A generation in flight is cancelled and an unapplied proposal dropped by the shell's row 2 (every overlay closes); one applied as the swap begins goes out as its own account or not at all (C-128). N6.4's default set caches nothing, so there the rule is the cancel and the drop. Owners 22, 02 (the hub) | nothing made from one account's records is shown or written as the next |
| C-227 | Picking workout files (P8.6): UniformTypeIdentifiers has no GPX or FIT type, FIT has no published identifier, declarations can collide and grey files out, and a picked file comes as a security-scoped URL (23 §6.18; 09 §3.5; 12 §7.13) | the picked file's type never decides its format: `WorkoutFileTypes.allowed` (the imported `com.topografix.gpx`, then what the system resolves for `gpx` and `fit`) only filters what can be chosen, and 09's `WorkoutFileReader.sniffFormat` (`.FIT` at offset 8, `<?xml` or `<gpx` after a BOM or whitespace, else the extension, never the MIME type) reads every file. `PickedFiles.read(_:)` (`@concurrent`, app target) reads each URL under a balanced `startAccessingSecurityScopedResource()`, holds the bytes only in memory while 09 parses them and writes them nowhere (C-199). If the first Mac check finds files greyed out, `allowed` becomes `[.data]` (I-98). Owner 23 (12's sheet and 09's model call it) | a wrongly typed file still reads, or gets 09's `isn’t a GPX or FIT file` line; the full track lives only in memory (D-28) |
| C-228 | How a route is drawn (P8.6, D-28): MapKit's `Map` loads tiles; the web draws an SVG line with no basemap (23 §6.19; 10 §9.8; 12 §7.12) | with C-198: no MapKit. A route is a SwiftUI `Shape` (`RoutePath(points:viewBox:)`, its `path(in:)` nonisolated) over 09's `RouteProjection.points` in its `viewBox`, never its `box` (C-188), fitted and centred (trailing for `align: .end`) and stroked at one width at every size (`StrokeStyle` with round caps and joins, the web's `non-scaling-stroke`); no basemap, nothing fetched. It is one image to VoiceOver (`.accessibilityElement(children: .ignore)`, `.isImage`, a label such as `Route of the run on Saturday, 10.2 km`). Owners 23 (the API facts), 10 (`RouteLine`), 12 (`RouteFigureView`) | a map fetches tiles and names places; at most 500 points is light work for a `Shape` |
| C-229 | `SupportModel` across an account change (P9.1): its server status, App Store token, `linkedElsewhere` and purchase activity are per account, and 24 had named 11 §2.11's boot effect to reset them (24 §6.7; 02 §3.10; 13 §1.3) | row 7 of the hub (C-129): at `arrived(did)`, once `switchStores(to:)` has bound the stores, `support.accountChanged(to: did)`, then `appStore.refresh()` in a `Task`; at `leaving`, `support.forgetToken(of: did)` for `.signedOut` and `.forgotten`, never `.switched`. `accountChanged(to:)` (a no-op for the DID already active) sets `server` and `token` `.unknown`, `linkedElsewhere` false and `activity` `.idle`, stops the 3, 8 and 15 s re-checks and starts 13's status read; `offers`, `store` and `canMakePayments` are kept and read again. An answer for the account left writes nothing into the model, though a verify's outcome still decides finishing (C-92); a transaction StoreKit delivers while another account is active is posted under that account's session, answers 409 and is finished. The token cache is memory only, keyed by DID. Owners 24, 02, 11, 13 | one rule for the one per-account object 02 §3.10 leaves to its owner |
| C-230 | What a workout copy's consent covers (P8.3, P8.6, I-101): a copy confirmation agrees to copy particular things to particular places, but the person can turn a column on, make a private column public or turn routes on long after (25 §2.6, §4.4, §5.2, §9.4) | `CopyConsent.scope` is `HealthCopyScope.of(tracker:)` when the person agrees: `entry` (the on columns Health copies, `distance`, `moving`, `elevation`, `calories` and a ride's `cadence`, never `hr` or `hrMax`, that aren't A private space; in a space tracker every such column), `part` (those A private space, 08 `privateFieldKeys`) and `route: HealthCopyRoute` (`off` < `part` < `entry`). `HealthGate.publish` gives `.hold(.widened)`, after `repoChanged` in the hold order, when the receipt's scope doesn't `covers(_:)` the tracker's now (an `entry` key not agreed for the entry, a `part` key not agreed for either, a route that goes further): the figures stay in the overlay until the person agrees again (origin `.scope`, C-233). Narrowing never asks. A tracker that isn't a workout tracker has no scope; a workout tracker's receipt with none counts as widened. Owner 25 | consent covers what was shown, and anything wider waits for a new agreement |
| C-231 | Health heart rate on a row (I-81 at (a)): C-209's view adds Health's `hr` and `hrMax` to a stored workout row on this device, while every edit, export and share starts from a row (25 §2.6, §3.6, §7; 11 §4.5; 12 §7.5, §10.10; 21 §10.3) | the cells are display only: every path that writes or sends a row (the log sheet's and History's edit, the check-in card's Same again, Duplicate, Export, Your data, posts, share cards, Agent access) starts from the stored row (02 `entriesByTracker`), and the edit's heart-rate inputs say `Heart rate from Apple Health stays on this iPhone, so it isn’t filled in here.` when the view shows one; `glanceEntriesByTracker` drops those cells and the overlay's routes. Owners 02, 11, 12, 21, 25 | Health's heart rate never leaves the device, so no edit may store it |
| C-232 | Two workout trackers of one sport would each show the same Health workouts (20 §7.6; 25 §2.6, §3.2, §4.2, §5.2) | a sport's reader on this device is 20's `HealthWorkouts.reader(sport:trackers:links:)` (the earliest `linkedAt`, then URI order). A workout tracker's link is offered only while its sport has no reader here (`HealthOffer.otherReader(name:)`; the preset's card says `{Long runs} already fills in from these.`); one that isn't its sport's reader reads nothing (`HealthGate.read` → `.skip(.notReader)`, from `HealthTrackerFacts.reader`) and its section says which tracker reads (`HealthLinkState.otherReader(_:name:)`). Two readers happen only when two devices' records meet. Owner 25 (20 for `reader`) | one workout, one row |
| C-233 | A workout tracker's settings while linked (P8.3, P8.6): its columns and routes stay editable, and a Save can widen what Health copies (C-230) or need a read type not yet asked for (C-213) (25 §3.3, §4.1; 12 §10.11) | after a Save that turns a column or routes on, makes a column more visible or adds a read type, on a tracker this device reads, the link sheet opens on the saved page with origin `.scope` (`HealthLinkFlow.scopeStart(…)`): the copy confirmation when copying here and the scope is no longer covered (`Not now` leaves copying waiting, `widened`), then the explainer and Apple's sheet when Apple Health would ask, then the outcome; nothing opens when neither applies. The Save is never undone. 12's Save is the hook. Owners 12, 25 | the person agrees when they widen, and their edit stands |
| C-234 | The Join card's Apple Health checkbox (I-12): copying makes a device-only tracker count, but only some boards read stored entries (25 §3.5; 13 §7.9) | the Join card asks to copy only where a board reads stored entries: a public number, time or list challenge (`sql/025_units.sql`'s leaderboard) or any group challenge (its board reads every member's space records), through `HealthJoinConsent.card(…)`. A public form, game or project challenge, workouts included, is on-device self-progress (`challengeSelfProgress`), so its cards are 13's, with no checkbox and no Health sentence. Owners 13, 25 | a copy no board reads would publish figures for nothing |
| C-235 | Asking for a workout tracker's read types (C-213) from TrackerKit, which never names a HealthKit type (25 §4.5, §9.4; 20 §4) | `HealthWorkoutReads` (`sport`, `columns`: the on columns Health fills, `hr` and `hrMax` included, `route: Bool`), built by `HealthCopyScope.reads(tracker:)`, travels through `HealthAccess.requestStatus(read:save:workouts:)` and `HealthFlowEffect.requestAccess(read:save:workouts:)`; the app's `HealthAccessProbe` maps it to 20 §4's table. Owners 25, 20 (the mapping) | the flow stays pure and Linux-tested |
| C-236 | Apple Health with several accounts on one iPhone (P9.1, D-29): the permission is the app's, while links, receipts and `syncHere` are per tracker, and the sign-out question gained a carry-on line (25 §0 item 10, §3.7, §6, §7, §9.2, §9.4; 05 §2.31.4; 11 §11.3; 13 §12.10) | every account here shares Apple Health's permission; links, receipts, `syncHere`, `limitedFrom` and sensitive links are per tracker URI in the one `health-device.json` (C-88). Only the active account (`tokens.activeDid()`) reads, saves and copies; each account consents for its own trackers; the Apple Health screen lists, and *Stop everything* stops, only its trackers; a switch keeps every account's entries; `.signedOut` and `.forgotten` remove that DID's (C-216). The sign-out question's Health line, `This iPhone stops reading Apple Health for this account and forgets which trackers use it here.` (when `HealthDeviceState.hasLinks(did:)`), comes after the device line and before `carryOnWords(next)`, which stays last: `YouSettings.signOutMessage(_ pending: Int, _ hasDevice: Bool, hasHealth: Bool = false, next: AccountEntry? = nil)`. Signing another account out from Accounts adds no line (I-107). Owners 25, 05, 11, 13, 20 | the observers serve every account here, and a person signing out is told what this iPhone forgets |
| C-237 | A day key pace can't read (P9.2, P9.3; the web says nothing for one either since 25 December 2026, `goalPace.js#dayText`; what follows is the JS before): the JS `goalPace.js` gives `NaN` from `daysFrom` and `'NaN-NaN-NaN'` from `addDays` for a key `parseDayKey` can't read, and the NaN reaches the words: `challengePaceWords` with an `endDay` of `2026-12-31x` or `2026-13-45` (or a `startDay` of `2026-12-1` or `2026-00-01`) prints `Behind the pace, 250 km in NaN months gets you there.`; a reading dated `2026-12-1` that becomes a plan's origin gives `5.0 kg behind the pace for Dec 31.` and `5.0 kg in NaN months`; a met plan whose `reachedOn` is such a day (`junk`) makes `paceRows` throw a `TypeError` (04 §2.21.1, §2.21.6, §2.21.9, §2.21.10, §5.20; 06 §2.25, §5.15) | Such a key is off the day-key pattern (`2026-12-31x`, `2026-12-1`, `junk`) or on it with a month outside 1…12 or a day outside 1…31 (`2026-13-45`, `2026-00-01`, the only kind 06's `Groups.dayOf` lets through to a challenge's window). A day past its month's end that is still 31 or less (`2026-02-30`, `2026-11-31`) is not one: both runtimes read it as the day it rolls to. `GoalPace.daysFrom` and `addDays` return `nil` for such a key. When the plan's origin, its end or today's key is one (today's only outside the years 1000 to 9999, where the JS's `dayKey` writes a year that isn't four digits: `100-06-01`, `10000-06-01`, `-5-06-01`), `goalPlan` draws no line (no points, `t` 0) and has no pace at all, `met` and `past` included, though the JS's `met` and `past` don't read the line. The goal's own status (`GoalEngine.deriveGoalStatus`) still says whether it is met, so the head is unaffected; `canStartAgain` sees no `past`, so Start again is not offered, where the JS's `past` offers it. `paceRows` gives `[]` where `whenText` of `reachedOn` would be `''`; `challengePaceWords` returns `''`. Every other key reads as the JS does, but C-239's (a parenthesised comment or a NUL after the day): V8 reads them, and Swift reads them as no day, so `GoalPace` meets them as such keys. Owner 04 (`Util/Goals/GoalPace.swift`, built K2.2 wave 3; `GoalPaceTests`' `aTodayThatDoesNotParse` (its `canStartAgain` too), `aDeadlineOnNoDay`, `aCheckpointOnNoDay` and `anOriginOnC239sKey`); 05's pace words and 06's `ChallengeReadings.paceLine` read it and cite it | `Int` holds no NaN, a line that prints `NaN` is no reading, and a page must not crash. Only a malformed stored day, a `now` outside the years 1000 to 9999, or a stamp `stampDay` reads as a day outside them (`0050-06-15T11:00:00.000Z` is `50-06-15`, 04 §2.21.1, §2.21.6) reaches it: the store writes day keys, and a goal's own days come through `stampDay`, which keeps a noon stamp's first ten characters, so a deadline or checkpoint stamped on no day (`2026-13-45T12:00:00Z`, `2026-00-01T12:00:00Z`) reaches it too (a deadline's key stays in `end` and `deadlineDay`) |
| C-238 | A streak target under 1 (K2.2, `metrics.js`): the JS `habitStreak` meets every period when its target is below 1 (`count >= 0`), so its walk back from `now` never ends; every web caller passes `habitTarget` or `Math.max(1, …)`, so none reaches it. The other readers of a target (`successCount`, `forgivingStreak`, `periodProgress`, `lastNPeriods`, `todayState`) end whatever it is (04 §2.7, §3.4, §5.9) | `Metrics.habitStreak(_:period:target:now:)` reads a target under 1 as 1. Its walk, and `forgivingStreak`'s, also ends within the periods logged (at most `map.count` steps), so each returns where the JS's daily walk meets one day again and again (Pacific/Apia's skipped 30 December 2011). Since 25 December 2026 both walks step back with `dates.js#dayBefore` and `JSCalendar.dayBefore`, which go on past a day the calendar skipped, so neither counts that day twice. The other functions keep the JS answers for a target of 0 or below: every logged period meets it. Owner 04 (`Util/Metrics.swift`, built K2.2 wave 1; `MetricsTests`' `aTargetUnderOneReadsAsOne` and `apiaSkippedDay`) | a function that never returns is no answer, and no caller passes such a target; the readers that end lose nothing by following the JS |
| C-239 | Day keys V8's legacy parser still reads after the added time (beside C-180): K2.1's `Dates.parseDayKey` reads ECMAScript's date-only forms alone (04 §2.12.1), while V8 reads `` new Date(`${key}T00:00:00`) `` past a parenthesised comment (`2026-(10-18` is local midnight on 1 January 2026, `2026-10-18(T00:00` local midnight on 18 October) and stops at a NUL (`2026-10-18\0` is UTC midnight on 18 October) (Node 22, London and Los Angeles) | such a key reads as no day (an Invalid Date) on iOS: `Dates.esDay` takes the date-only forms and nothing else, so every reader of a day key (`parseDayKey`, `dayName`, `weekdayName`, `plusDays`, `routeDayWords`, `Metrics`' and `Analytics`' periods and buckets, `GoalPace`'s days under C-237) gives what it gives for any key it can't read. Owner 04 (`Util/Dates.swift`, built K2.1) | as C-180: one date parser, with no legacy forms; no writer makes such a key (the store writes `dayKey`s), and V8's readings are accidents of its legacy parser |
| C-240 | What strangers wrote (raised by the last review): the web drew a record's text and lists at whatever size they came, and a tracker's name of 900 KB held a page of the app for 5 to 25 s | what is read from someone else's repo, the AppView, Bluesky or a space passes `JSONValue.foreign` (`Model/JSON/JSONValue+Foreign.swift`): one line of at most 200 characters for a name or a title, 3,000 for a note, a description or a reply, 500 in a list, 32 levels, 8 marks on a letter; a line break in a name reads as a space, a name with nothing to see as none, a turned direction ends with its text, and a handle of `unknown`, the index's placeholder, is none, so the name falls to the profile's handle or the DID. An answer is read to 32 MB, a stranger's picture is drawn by `RemoteImage` at the size it takes on screen, and a kept file of ours is read to 576 levels (512 for an answer). Your own records are never cut. The web holds what it reads to the same limits since 25 December 2026 (`src/utils/foreign.js`), so the two lists of limits change together; a catalogue's search is left whole there, since what is picked is written to your own record. Owners 01, 03 | a record within the lexicon's limits is not touched, so nothing written by either app reads differently |
| C-241 | The file the outbox is kept in can't be written (a full disk): the web's queue is IndexedDB, and a write that failed there lost the change (02 §3.5, §5.3) | the queue goes on in memory, sends as before, and the log takes the lines it is owed, in order, when it can; at the end of a pass the live ops are written over the lines there (`OutboxLogFile.overwrite(with:)`). "Couldn’t queue an offline change." shows only for a change that is neither stored nor on its way, and not beside a question that has just said it (`unstoredAnswered`, until another change is queued). An outbox that can't be read is set aside and kept, never read back. The web holds such a change in memory and sends it too, since 25 December 2026 (`state/outbox.js`). Owner 02 | a full phone must not lose what was logged while online |
| C-242 | One `…timer/self` and two devices (02 §2.8, §5.17): the web's drain put or deleted the timer whatever the host had, so a stop made offline and sent late deleted the clock started elsewhere since | each clock write carries the clocks its device knew of (the op's `base`, `{"clocks": [startedAt…]}`), reads the record before writing it, and settles one it never knew as a load does: the later start runs, the earlier ends where that began. A clock is let go for want of a tracker only when the last load read that tracker's collection; a clock replaced on a tracker this device never loaded has that tracker read off the host first, so its time is kept. That is a start or a stop; a category or a note is C-260's. Both apps. Owner 02 (`TrackerStore+ClockWrites.swift`, `ClockTwoDevicesTests`) | the time on both clocks was lost without a word |
| C-243 | A goal on a private column and a post to Bluesky (02 §2.12): the web's `maybeAutoShare` posted "Hit my goal …" for a goal whose figure is a private column's | the goal trigger asks `goalOnBroadcast` (08 §2) first, and nothing latches when it says no. Both apps. Owners 02, 06, 08 | P8.3: a private value never reaches a public surface, and the web's own comment calls it a trap |
| C-244 | What a consent to copy covers (25 §9.2, §9.4, §9.5): it named the tracker and the device only, so after another device changed the link's type this one would have copied the new type on an answer given for the old | `CopyConsent` holds the `metric` it was given for, and a workout's `sport`; `publish` holds back with `.noConsentHere` when the link now names another. The new type is still read on this device, and "Copy from here too" asks again. Owner 25 | an answer about steps is not an answer about weight |
| C-245 | The face of small headings: 11 §11.1, 12 and 13 name none, and the first build drew them in Rethink Sans | Gabarito wherever the web has an `h2` or an `h3`, unless an artboard says otherwise. Owner 10 | `ui/base.css` gives every heading the display face |
| C-246 | The time beside a figure in "So far today" (05 §2.13, `soFarToday`): the web printed the latest `updatedAt`, `createdAt` or `endedAt` of the day's entries, and what a connection or an Apple Health total wrote says noon UTC, a time nothing happened at | an entry with no `startedAt` whose stamp is its own day's noon in UTC gives no time, whether it is still `auto` or was changed by hand since (which keeps the stamp), so the row is the figure alone unless something else that day has one; an imported workout, a Health workout or night, and a Health reading carry a time of their own and keep it. A friend's figure, on Home and on a card, is when the index last heard of it, while that is within its day; else it has no time there and a card says its day ("Today", "Thu"), as both did for every one until 2027-01-01 (web spec §10.75). Both apps (`dates.js#isDayStamp`, `isDayOnly`, `countedAt`; `Dates`). Owner 05 (`HomeModel+Today.swift`), 06 | noon UTC is a day, not a time |
| C-247 | A group's challenge read twice: the web kept a copy of each challenge its page read beside the group's own, and the page's copy won for the rest of the session, so a challenge renamed or deleted by its owner stayed as it was on its page after Groups had read the group again | one copy: `RemoteChallenges` answers for a challenge in a space from `GroupChallenges`, whose last read is what the page, the lists and Home show; only a whole read of the group may say one is gone, so a read some member's host didn't answer keeps the challenges it had before and couldn't read again. A public challenge is read and kept as the web does. Both apps now (`useChallengeRecord.js`, `useGroupsChallenges.js`). Owner 13 (`SocialCaches+Challenges.swift`) | two copies of one record, one of them never told, can't both be right |
| C-248 | A post to Bluesky that is due and can't go (no connection, a host that is busy): both apps marked the milestone and lost the post (02 §2.12) | it waits in the share ledger (`waiting`, the web's JSON) under the Bluesky rkey it will have, so an answer lost on the way can't post it twice. It goes after the next new log or at the end of the next resync, and by itself only on the local day it became due, since its words are about that day; after that a log's post is dropped and a milestone waits for the next log that finds it met. A milestone is marked once its post is up or the host has turned it down (`Couldn’t share {name} to Bluesky.`, once). What isn't so any more isn't posted. Owner 02 (`ShareLedger`, `TrackerStore+AutoShare.swift`) | posted days later, "1:30 of Focus today" would be untrue |
| C-249 | A read of another app's records that stops at its limit (40 pages, 4,000 records): both apps deleted every counted day it didn't reach (02 §2.11) | it proves nothing about the day it stopped in or the days before: `AutoEntryDiff.Cut(reached:firstTimesFrom:isRecount:)` leaves those alone and deletes nothing, and the days read whole are added and corrected. One exception: just after the owner changed what is counted, a day read whole with nothing left to count goes, as settings promise. A count of first times can only come down on a day already counted. An import cut short still brings in the days before that one it doesn't hold. An archived tracker isn't counted. Owner 02 | a day that wasn't read is not a day with nothing in it |
| C-250 | "No such record": a bare 404 counted, and a server in front of a host says 404 too, so a first save wrote over preferences it hadn't read (01 §1, 02 §1.17, 03, 05 §2.5.8) | absent only with the host's own word: `RecordNotFound`, or "could not locate record" or "record not found" in what it says. A bare 404 is a read that failed, unless the host's own list settles it (C-263). The backend gives a host's plain-text answer that says so the code. A write answered by a bare 404 waits (C-259). Owners 01, 03 | an absence is written over, so it has to be known |
| C-251 | Whom you blocked, before your own records are read: a tracker read "This tracker isn’t available", with no Unblock (12 §9.2) | the AppView's row of your block is said as yours there too ("You blocked …"), as on a profile and a check-in, until `ownRecords` is known; from then on only the store's blocks. Unblock forgets the row. Owners 12, 13 (`RemoteTrackerModel`) | you know whom you blocked; the app should not hide it |
| C-252 | A figure on a board that couldn't be read (06 §2.27, 13): it read "0", and on a lowest-wins board filled its own bar and emptied the rest | one `Groups.boardRows` for a challenge's page, a group's page and Home's card: such a figure has no words, no bar (`fraction` nil) and is in nobody else's bar; "km to 3rd" is to the nearest figure that was read. Owner 06, 10 (`Standings`), 13 | nothing read is not nothing logged |
| C-253 | A stored day that names no date (`2026-13-45`, `soon`): `Invalid Date`, "in NaN days", "Behind the pace for ." (04, 05, 06) | left out of the words: a challenge's rule and "Starts" line, a goal's line, its pace, "Since …", a project's pace. `fmtDate('nope')` itself still gives "Invalid Date". Owners 04, 05, 06 (`Groups.saidDay`) | a sentence without the day is true; with "Invalid Date" it is nothing |
| C-254 | A figure as it is typed: a phone whose language writes 7,5 has no point on its number pad, and a button on iOS doesn't end a field's editing, so Save and Create kept the figure before it (10 §9.4, 12 §10, §11) | a comma is read as its reader writes it (C-266: "7,5" is 7.5 everywhere, "1,500" 1500 in English and 1.5 in German); what reads a form's draft (Save, Create, Next, Discard, the question asked on leaving) ends typing first (`FirstResponder.endTyping`). Owner 10 | the figure on screen is the one to keep |
| C-255 | A settings Save over a record changed meanwhile (05 §2.3, 12 §10): a project's steps were written whole, and quick picks, the goal and targets at the form's precision though a first entry had locked the record's | each step's name, link and place goes only where it was changed here; one removed elsewhere stays gone, one added stays. Every stored figure is written at the precision and the measure the record is left with, and a form still open goes back to a setting that has locked. Owner 05 (`TrackerForm+Save.swift`, `mergeMilestones(stored:rows:opened:)`) | a Save says what the person changed, not what the page held |
| C-256 | A connection built by hand that matches a library's (12 §10.9, §12.4, 14 §11 item 3): New tracker turned into the library's form half-way | New tracker keeps From another app's form (`TrackerDraft.connectionByHand`, never saved), and refuses a private space for it as for a library. Stored, it is the library's: the record can't say which way it was made. Owners 05, 12, 14 | the form a person is in must not change under them |
| C-257 | A day logged again and its note (02 §1, 01 §4): `logNumber` and `stepCounter` wrote the day without the note it had | with none given the day keeps its note; a note given replaces it; a quick pick's own (`presetNote`) goes only on a day with none; clearing the day clears it. Siri, the widgets, the inbox and a check-in go through the same writer. Owner 02 | a tap on +1 is not an edit of the note |
| C-258 | An account whose data is being deleted (I-110, web D-32; `docs/design/account-deletion.md` §7, §14): the store, the widgets, the intents, Apple Health and reminders each write for an account by themselves | while `tracker-deleting-<did>` is there the account is the runner's alone. Whatever else reads or writes for a DID asks `DeletionFlags.mayWrite(_:)` first, at the moment it does it, and does nothing when the answer is no; the extensions ask the same App Group value. `AccountDeletionRunner` is made for one DID and sends as it (`agent(as:)`, a `SpaceService` of its own), never through `TrackerStore` or `SpaceStore`, which follow the account in use. Nothing in the background begins a deletion or goes on with one. A press answers for the account it was asked of (`AccountDeletionModel.begin(_:_:)`) and only for words that were up for 0.6 s (`AskedAgain`). A module that keeps something of an account drops it at `.erased(inUse:)` and says in `stillHolds` whether it is gone. Owner 02, the runner 03, the screens 13 | deleting while something else writes would leave behind, or delete, what nobody asked for |
| C-259 | A write with no clear answer (02 §2.4): a 404 that didn't say, or a 401, 402, 403, 405 or 410 from a page in front of the host, was taken for the host's refusal, and the change was undone with `A change couldn’t be saved and was reverted.` | only the host's own word drops a write. A 404 is its word by a name a host gives one (`RepoNotFound`, `RecordNotFound` or its words, `SpaceNotFound`, `AccountNotFound`, a takedown, suspended or deactivated name, `InvalidRequest`, `InvalidSwap`), any other 4xx by any name at all; 400, 408, 413, 414, 415, 422, 429 and 431 are about the request itself and are taken at their status. Anything else, and the backend's `HOST_UNCLEAR`, waits, with the parts that follow it, and the rest of the queue goes on. Those that wait are asked in turn, the one asked longest ago first, and three such answers in a row end the pass. On a space's write a 501, `MethodNotImplemented` or `XRPCNotSupported` is final, since that answer comes through as the host gave it. What shows is the count of changes to sync and no more. Both apps. Owners 02, 03 (`Retryable.swift`, `UnclearAnswerTests`) | nobody refused it, and a change undone is lost |
| C-260 | A clock's category and note, changed after another device stopped that clock (02 §2.8): the write found no clock on the host and put its own, running | the op says it is a change (`base["change"]`, the web's `op.over`) and is written over the version read of the clock it was chosen for (`swapRecord`, five tries), else not at all: the running clock here becomes the host's, or none, and the load that follows brings the other device's session. One chosen before its clock's start was sent goes as that start. Both apps. Owner 02 (`TrackerStore+ClockWrites.swift`, `ClockTwoDevicesTests`) | choosing Reading must not start a clock |
| C-261 | "Count it another way", ended or offline before the count ran (02 §2.11): held in memory only, so days with nothing left to count stayed for good where the collection is past a read's limit | the trackers still to be counted again are in the store's snapshot (`recount`), and go with the count, Disconnect, the tracker, and the snapshot at a sign-out. The web keeps them, with a clock on a private tracker, in a key of their own (`tracker-only-here-<did>`), since two tabs save the snapshot over each other. Both apps. Owner 02 (`StoreSnapshot.recount`) | what settings promised has to outlive the page |
| C-262 | Changes the device's storage wouldn't take (C-241), at a sign-out or a switch: only memory holds them, while the words said they stay on the device | `ChangesLeft { pending, unkept }` counts both, after a last try to send and to store (`changesLeft()`, 4 s at most; `unkeptChanges()`), and the sign-out's and the switch's questions say how many this device can't keep. A sign-out goes on over no more than its question named (`logout(losing:)`). iOS asks although leaving empties nothing here, since iOS may end the app at any time and tell nobody. On the web a trip to another site and closing the tab ask too (`useAuth.js#mayLeave`); iOS has neither. Both apps. Owners 02, 03, 11, 13 | a promise the device can't keep is worse than a question |
| C-263 | A missing record on a host with words of its own for it: C-250 believes only the known ones, so nobody there could make their first preferences, profile or check-ins (01 §1, 03 §2.3) | after a 404 that doesn't say, and only then, one page of the same collection is asked of the same host: whole (no cursor) and without the record, it is missing; anything else is a read that failed. `isRecordMissing`, for every `self` record, the Bluesky profile, a clock's tracker and a record off someone's PDS. Both apps. Owners 01, 03 | the list is the host's own word too |
| C-264 | Whether spaces are off (03 §2.8.2): any 404 or 501 said so, kept for a day | only an answer that names it (`MethodNotImplemented`, `XRPCNotSupported`, `NotImplemented`) or says so in words, never a status (`doesntKnowSpaces`). A no the host gave stays while nobody answers, for that account only. Both apps. Owner 03 | one bad answer hid someone's private spaces for a day |
| C-265 | "We couldn't find an account" for a handle whose lookup was refused (03 §5.13a): a 403 or 404 from in front of the AppView read so | only a 400 or 404 whose error is `HandleNotFound`, or that says "unable to resolve handle", "handle not found" or "valid handle" (`SignInIdentity.saysNoAccount`); any other is "couldn't look it up". Both apps. Owners 03, 11 | telling someone their account doesn't exist needs proof |
| C-266 | How a typed number is read (04 §2.12.1; it replaces C-254's comma): "1,500" was 1.5 to someone who had just read "1,500" on the screen | grouped all through as the viewer's locale groups, it is that number; any other single comma is a decimal comma; the locale's own digits and signs count; any other text is what `Number()` makes of it. "1.500" where the point groups is 1.5 only in a field of three places or more. The app itself fills a field with the plain figure (`TypedNumber.plain`), which reads back in every locale. The locale is passed in (C-31). One reader for every field, both apps, the same over 40,000 texts in ten locales. Owner 04 | the figure is read by whoever wrote it |
| C-267 | A challenge's days (I-38; 06 fact 5): Friends' strip and Home's card counted from the instants stored, Groups by the reader's calendar, and on a last afternoon one said "Ended" and the other "Ends today" | one lifecycle, `Groups.phaseOf`, and one set of words, `Groups.whenWords`, on Groups, Friends' strip, Home's card and the challenge's page; `Challenge.lifecycle` is gone. Both apps. Owner 06 | a last day is a whole day |
| C-268 | A quick pick that adds to a temperature in °F (05 §2.2.2, 07 §2.3): "+1" was stored as the temperature 1 °F and took 17.22 °C off | a pick that adds is a difference and converts from the unit's 0 (`FigureHelpers.storedZero`, `pickReading`); one that sets is a temperature. No stored pick is rewritten. Both apps. Owners 05, 07 | a degree more isn't a temperature |
| C-269 | A write over the network that then opens a page (New group, a group's delete): it opened it over wherever the person had gone meanwhile | it moves on only from the page it was pressed on: `let here = router.pageHere()` at the press, `here()` after the wait. What was made is made, and a toast says so. Both apps. Owners 11, 13 | a page that moves by itself loses someone's place |
| C-270 | Where a page goes when its record is deleted (13 §6.6, §7.8, §7.13): a challenge's and a group's put Groups in its place, wherever it was opened from | back, as its Back button would (`goBack(fallback:)`), or to the page it belongs to where nothing is under it. Both apps for a challenge and a group; a tracker's and an area's go to Trackers and leave nothing of theirs behind (the web too, `useLeaveRecord`, but after a reload it can't know what is behind it). Owners 11, 13 | the way out is the way in |
| C-271 | Something typed that can't be read, in a form's row, a workout, a past match (04 §2.9, 11 §9): it was left out and the rest was saved | it holds the save and is named; it is never left out (`DatasetSchema.unheldFigures`; `A number, like 12 or 7.5` under a match's score). A figure that is there is asked for as one, not as missing: `Weight needs a number, like 12 or 7.5.` (`rowNeeds`, `unheldWords`). Their score without yours holds it too: `Fill in your score too` (`LogSheetState.yourScoreToo`). Both apps. Owners 04, 11 | a row without its weight looks like one logged without |
| C-272 | A number field that tidies itself as it is typed in (10 §13): SwiftUI hands the field its new text a moment after the key, so digits typed quickly in Arabic were lost | the field keeps what is typed and reads it (C-266); it is written over only where a sign in it can't stay (`TypedNumber.cleaned`). iOS only. Owners 04, 10 | "١٢٣٤" kept 12 |
| C-273 | A clock started here whose start's answer was lost, and which another device stopped since (02 §2.8): the start was sent again and the clock ran again, its session already logged | a clock whose session is among the entries that load read has been stopped: it doesn't run, a waiting start goes, and its record on the host with it (`ClockResolution.resolve(…, isLogged:)`, whose answer names the clock to `drop`; the web's `resolveClock`). No read more. One cancelled elsewhere left no session to find, so it can still start again. Both apps. Owner 02 (`ClockResolutionTests.stoppedSince`) | time that was logged once is not run twice |
| C-274 | In whose signs a figure is printed (C-159, I-28): the web and iOS printed a figure at set places with a point and American commas whatever the reader's language, beside whole numbers in their own | the reader's: `JSFormat.formatNum`, `formatPlaces` (grouped) and `formatFixed` (not) in the reader's `locale`, which `UnitsViewer` carries for a measured one. What is written once for other people (a post's figures: a log's, a check-in's, a chart's) is in American English (`viewer.forOthers`), its dates the writer's; a CSV and a field that is filled in have the plain figure (a point, no commas; C-266). A clock's text (a pace, a moving time, a duration, a time of day) is in 0 to 9 everywhere. Never compare printed text for a digit from 1 to 9: it is compared with what 0 prints as. Both apps. Owners 04, 06, 07 (`ReaderSignsTests`; the web's `check-units.mjs`, which reads every screen in English, German and Arabic) | "5.90 km" beside "1.250 steps" says two things with one sign |
| C-275 | A press that lands on words nobody has read: the end of a double tap on what brought them up (13 §1.4, 11 §11.3, 25 §4) | words that ask before something is lost are answered only once they have been up for 0.6 s (`AskedAgain.reading`): both buttons of a `ConfirmSheet` (the × and Esc always count), the second press on a notice, and a row of Accounts that came up where another went. A step that takes another's place in a sheet and asks something is a `ConfirmSheet`. The web asks it of a pointer's press, and only of an answer that can't be taken back (`data-final`, `utils/readFirst.js`). Owners 11, 13 | a double tap agreed to put Apple Health's figures in a public tracker |
| C-276 | How far back Apple Health fills a tracker in (I-105, answered by the owner): 25 read the last year of every daily kind and a workout tracker's workouts from the day it was linked, and nobody was asked (20 §7.6 step 3; 25 §4; 26 §1 to §3) | the range is this device's, never the record's, and is kept in `health-device.json`: `HealthDeviceEntry.history` for days and sessions (`all`, or its first day), `picked` for workouts (the rkeys of the past ones brought in). Left alone it is what it was: today and the 364 days before it, and the link's day. An entry with no `history` reads as the year up to the day this device asked Apple Health. The link sheet asks `How far back?` after Apple's sheet and before anything is written, for the origins `newTracker`, `settings` and `takeOver`; first run doesn't ask (I-132). Owners 26, 25 (the sheet), 20 (the window). (`HealthPastTests`, `HealthLinkFlowTests`) | what a device reads is that device's business (C-88), and someone who changes nothing sees what they saw |
| C-277 | A past workout and the consent (26 §1.3, §3.4, §3.6, §4): a first day alone would let one ticked next year be copied unasked, and an `HKDeletedObject` names no row for certain (C-208) | a workout from before the window is shown only while its rkey is in the entry's `picked`, and copied only while it is in `CopyConsent.picked` too. `HealthGate.publish(…, day:, mode:, rkey: String? = nil, flags:)` lets a day from before `from` through in `.copyPast` alone, within `pastFrom` or with its rkey in `picked`; the drain's `healthHold` passes the op's rkey. The uuid of a deleted workout only suggests rows (`HealthPast.maybeGone`): Apple Health is asked for their days, and a row goes when it no longer gives it. Amends C-84. Owners 25, 26. (`HealthGateMatrixTests`, `HealthPastPicksTests`) | "Also copy the 214 runs" is about 214 runs |
| C-278 | Ten years of days are thousands of figures (26 §5): read in one pass, queued at once and sent by `flush()`, they would keep a log waiting for hours, and reading a day again could bring back a copy someone deleted | a job of its own, only while the app is in front (`TrackerStore+HealthPast`). **Reading** the past only shows it: at most 365 days at a time, newest first (`HealthOverlay.readFrom`), and never puts or deletes a copy. **Past copies** (`OutboxOp.isPastCopy`: `origin` `health` and `backfill`) are of what is shown, read again just before, 50 at a time, and only of days before `CopyConsent.pastDone` and keys outside `pastDeleted` and the ledger's `copied`. `flush()` never sends one (`DrainOrder.split`): the job does, one entry at a time between the passes, of what Apple Health still says (`readWaiting`), only as a new entry (`SwapRecord.absent`; in a space `spaceGetRecord` asks first), and not while under a tenth of what the host allows is left (the `RateLimit?` both puts give back). They are outside `SyncStatus.pending` and `changesLeft`, and go at a sign-out. Amends C-84, C-210 and C-262. Owners 02, 26. (`HealthPastPassTests`, `HealthPastDrainTests`, `HealthPastKeptTests`) | a person's own log waits for one entry at most, and nothing of theirs is written over or brought back |
| C-279 | One tracker's new figure worked every tracker's rows out again (C-81, C-209), and what had been read for a tracker went on showing after its unit or sport had changed elsewhere (26 §3.5, §5.1) | `effectiveEntriesByTracker` is made per tracker, and again only when something it came from differs: its record, its stored and overlay rows and heart rates, its link, its device entry, its ledger entry, whether it reads. An overlay's rows count only for the tracker they were read for: `HealthOverlay.readFor` (the metric with its unit, scale and dimension; or the sport, the columns and the routes) is compared after every load, after every edit and before a copy, and where it differs the rows go and the range is read again. Amends C-81. Owner 02. (`HealthPastPassTests`, `HealthOverlayTests`) | eight trackers bring ten years in as 80 slices; and a figure read in one unit isn't one in another |
| C-280 | Files of a person's were left where nothing looked: the whole account in clear in the temporary folder after every Cancel of a save, half-written files of a write cut short, and a queue set aside that outlived its account's deletion (13 §12.9, 02, account-deletion §8.2) | Every ordinary launch empties the temporary folder (`AppContainer.live`), so nothing may count on a file there outliving the process, and clears half-written files: `snapshots/`, `outbox/` and `widgets/` (`StoreFiles.prepare`), `health-*` that is neither json nor plist (`HealthEngine`), and the inbox's at the next taking (`CoordinatedInboxFile`). A deletion takes the account's changes out of a set-aside queue. The system's picker is asked by the app, not `fileExporter`. Owner 02. (`PrivacyExitsTests`, `StoreEnvironmentTests`, `HealthEngineTests`, `InboxIntentServiceTests`, `DeleteAccountTests`, `FileSaverTests`) | the system clears a temporary folder only when it needs the room |
| C-281 | A sheet's height went by the inset at its own foot. In an iPad's small window a keyboard moves the sheet by how tall it is, so each went by the other, and once the system's save sheet put its keyboard away the app laid the sheet out for ever (10) | A sheet's room at its foot goes by the window's inset, never its own (`SheetScaffold`). A toast over a sheet starts under a small window's own buttons (`ToastPlacement.Page.controls`). Owner 10. (`SheetDetentsTests`, `ToastPlacementTests`) | nothing that decides how tall a view is may follow where it then stands |
| C-282 | What a new tracker starts as (D-35, the owner on 2026-12-27): Off your profile, sensitive ideas and presets marked one by one (01, 11 §9.3, 25 §3.2) | Public, from the account's `defaultVisibility`; and nothing at all for a health tracker: linked to Apple Health, named for one of `HealthData.words` or `phrases`, or in bpm or mmHg. Whatever makes one asks (New tracker, first run, New area, Track this too, Duplicate, a workout's heart rate column), and where nobody can be asked it is Off your profile. `HealthData` copies the web's `healthData.js` word for word (`HealthDataTests`, `check-health-data`): change both. `FirstRunIdeas`' `sensitive` is gone. A copy never carries `health`, the web's too. Owners 05, 08, 11, 12 | a health tracker nobody chose to publish must not be public, and a guess either way is a choice made for someone |
| C-283 | Private spaces are on where the backend's `capabilities.spaces` is true (03 §2.8.2) | **Superseded by C-290 (2026-12-27): the gate and its words are gone.** It said: only where it also says `spacesForm: "alpha"`, the one form this app reads and writes (`BFFCapabilities.spacesForm`). The web and the network left the alpha on 2026-12-27 (#185) and production has spaces on since, naming no form: so they are off in every build but a preview, whose `PreviewTransport` names it. `listSpaces`, which `probeSupport` asks, is in both forms, so the host's own answer can't tell them apart. The gate's words are the app's own, not the web's: `This app can’t use private spaces yet, so everything you track here stays on the public network for now.` (06 §2.27, 13 §16.3). Friends' Start a challenge offers no private group (13 §2.4). Delete account says on its page, in its question and when it is done that what is in private spaces and groups on the web stays until it is deleted there, and never that it is deleting them. Goes when the app is ported. Owners 03, 06, 13 | on, every way to make, read or delete one would fail, and Delete account would have found none and said all of it was gone |
| C-284 | Who you follow and block (02, 03, 06, 11, 13: this app's own records) | Those and, once the account says so, Bluesky's own records in its repo, read live and never written (web D-36, `27-bluesky-graph.md`). Screens read the store's `graph`, `isFollowing`, `isBlocked` and `ownGraph(_:fresh:)`; the store's `follows` and `blocks` are the records, which only XP, the account's file and Delete account count. `FeedService` reads sql/032's `trackerapp_follow_edges` and `trackerapp_block_edges`, or the two tables where the AppView has no views. `SettingsRows.Inputs.ownRecords` is `ownBlocks`. Owner 27 | the owner chose live over a copy, and a block on Bluesky that hid nobody here would be worse than not offering it |
| C-285 | Web D-37 makes a tracker's colour any hex and its mark its emoji; C-23 fixed `TrackerLabel` as an enum of seven cases, and 10 to 13 draw a line glyph (`TrackerGlyph(name:)`, `icon:`) wherever a tracker is drawn | `TrackerLabel` is a **struct** (`RawRepresentable`, `Hashable`, `Codable`, `Sendable`, `CaseIterable`): its raw value a named id or `#RRGGBB` upper case; the seven are static members and `allCases`; `TrackerLabel(rawValue:)` answers nil for anything else, as `labelOf` does; `custom(_:)`, `isCustom`, `hex`; `displayName` is the hex for one. `LabelTokens.colors(_:)` answers the named table or `CustomColor.roles` (10 §3.3.1), so `.trackerLabel(_:)` and every `l.*` role work for either. Wherever a spec says a tracker's glyph, `TrackerGlyph(name:)` or `icon:` for a tracker, the port draws **its emoji** (`TrackerGlyph.emoji(for:kind:)`, 05 2.7.5) through 10 §7.1's `LeadMark`; the line glyphs stay for what is not a tracker. The primitives keep `icon:` and gain `emoji:` | one colour type through the app, a `switch` over a label no longer exhaustive by design (a hex has no case); the web is the reference, and a hex drawn as its nearest label, as the port did, showed a colour nobody picked |
| C-286 | D-37 asks for an emoji when a tracker is made; the web has no Apple Health types (25), so it says nothing of what a Health tracker starts with | A Health **workout** type brings its sport's emoji, as the workout template does (`pickHealth` through `pickSport` and `seededIcon`). Every other Health type brings none, and the person is asked, as for any new tracker (`Pick an emoji`). One the person picked stays. First run's Health picks take their idea's emoji, as every first-run idea does | the web's own rule carried over: a kind that names itself starts with its emoji, anything else is the owner's to pick; no table of an emoji per Health type to keep |
| C-287 | The web's Pick a colour is its own field (`ui/ColorField`, a hue slider, HSV state; `customColor.js#hexToHsv`, `hsvToHex`; tokens `--spectrum-track`, `--shade-fall`, `--hue-solid`) | On iOS the colour is picked in the system's `ColorPicker(supportsOpacity: false)` inside the sheet, with the web's sample, Hex field, note and seven swatches around it (12 §10.4.2). `hexToHsv`, `hsvToHex` and those three tokens are **not ported**; `ColourPick` holds a hex. The spectrum itself is ported (`NeutralTokens.spectrum`, `Palette.spectrum`) for the Any colour circle. Owner question I-135 | the platform's picker is what an iPhone owner knows (grid, spectrum, sliders, eyedropper, saved colours), is accessible as shipped, and needs no drag surface of ours; the result is the same hex in the same field of the record |
| C-288 | The widget extension compiles six design files only (23 §4.3), and D-37's emoji has to be drawn there too; snapshots written before D-37 have no emoji | `EmojiView` lives in `DesignSystem/Icons/ConceptIcon.swift`, the one icon file the extension compiles; `LeadMark` and `LeadMarkView` (app only) are in `Icons/LeadMark.swift`. `TrackerSnapshot` gains `emoji: String?` (nil in an old snapshot) and `mark`, the emoji a widget draws: its own, else its glyph's stand-in (`TrackerGlyph.emoji(glyph)`) | no new file in the extension's list, and an old snapshot still draws |
| C-289 | The web's emoji sheet uses a double click to take an emoji at once and the arrow keys to walk its grid; its sheets keep their words inline | The words and rules of both pickers are `src/utils/pickers.js` on the web (new, pure, `check-glyphs`) and `Util/Trackers/TrackerPickers.swift` here, the exporter writing the web's answers into `tracker-marks.json`. On iOS a tap chooses and the primary uses; there is **no double tap** and **no arrow-key grid walk** (a hardware keyboard reaches each cell by Tab and full keyboard access, and Return in the search still takes its first answer). The search is not focused when the sheet opens | parity by fixture needs the words in one pure module on each side; a double tap would delay every single tap in a grid, and a SwiftUI lazy grid has no roving focus of its own to port the walk onto |
| C-290 | Private spaces speak the alpha: addresses `at://{authority}/space/{type}/{skey}[/…]` (01 §3.4), told apart by a segment | The live form, as the web since #185. **The address**: `at:space/{authority}/{type}/{skey}[/{did}/{collection}/{rkey}]`, 3 or 6 parts, both DIDs DIDs; `SpaceURI` alone reads and writes it (`prefix`; `marker` is gone). It has no `at://` form, so `SpaceURI.isAtURI` is the one test for "an address of either kind", and a bare `at://` test means "public only" and stays only where the web has one. The app's own paths keep `/space/…` (`Permalinks`). A test that nothing shared says where a space is asks `namesASpace` (`Tests/…/Support/SpaceLeak.swift`), which looks for both, as they are and percent-encoded. A day key hashed from a space tracker's address is another key than the alpha's. **The calls** (03 §2.8.2, §3.5) are the web's `spaceService.js`: a space by `com.atproto.space.*` under one whole policy (`SpacePolicy`: `personal` for the personal space, `member()` for a private group), its members by `com.atproto.memberspace.*`, no member put on the personal space, and every listing by type, the personal space's by its authority too, since a host refuses one the sign-in's grants don't cover. So an account's spaces are two listings (`SpaceService.ownSpaces(did:)`), wherever they are listed, a deletion included, and one that fails fails both. **Members** (02 §1.17): a group you made asks its own host; anyone else's is read from the list it publishes, and where none came back `membersUnread` says so, never "nobody", and `membersFailed` whether the read failed: then the list there was stays, and a member is offered Try again. The web says a failed read as the owner's no (`web-faults.md` Y). **Whether spaces work** is kept for each account (`tracker-spaces-support-<did>`). A sign-out forgets it. A switch doesn't, nor on the web, where one only opens the page anew. An answer to a question asked before a sign-out is dropped. **What an earlier build kept in the alpha's form** is never carried over, there being no users: an `at://` address is dropped where it is read, in the space cache, in a deletion's flag and in the queue, there the op alone, so that a public write queued in one batch with it is still sent (`OutboxOp.isForAnAlphaSpace`). The previews' and the tests' hosts refuse what a real one does. No real host has been met: they prove the shape of the calls and nothing more. C-283's gate is gone: private spaces are on wherever `/oauth/session`'s `capabilities.spaces` is true and the account's host serves them, and the words are the web's again (06 §2.27, 13 §2.4 and §16.3, `account-deletion.md` §13). Owners 01, 02, 03, 06, 13. (`SpaceURITests`, `RecordKeyTests`, `OutboxTests`, `LeakRuleTests`, `SpacesTests`, `RepoAgentTests`, `SpaceServiceTests`, `SpaceStoreTests`, `StoreSignOutTests`, `AccountsStoreTests`, `OutboxLogTests`, `AccountDeletionTests`, `AccountDeletionRunnerTests`, `PreviewStoreTests`) | one grammar on both apps: a missed `at://` test fails no build, it opens the wrong page |
| C-291 | Signing in as an Atmosphere Group (D-34): the web leaves the page for the group's host and comes back to it with `group-signin=done`; the app has one callback address and no page (03 §2.5) | `AuthSession.signInAsGroup(_:as:)`: the sign-in's own sheet and its own callback address. The session as the group is made and kept on the server, so no consent page is asked for on the scheme kind. The login's answer names where the trip will end, and one that isn't the address sent is refused before a sheet opens. The return is a hint, read only from the sheet the app itself opened; `/groups/session`, asked as the account it was for, decides, a closed sheet's too; the return's words are shown only when that says no, and one carrying `session` and `did` signs nobody in. `GROUP_SESSION_MISSING` is about the group and never sets `needsSignIn`. Owner 03 | any page or app can open the callback address, and a session believed from it would be somebody else's |
| C-292 | Atmosphere Groups in the app (D-34): what they are called, since a private group and Apple's App Group are groups too; and who holds them, since the web's `groupStore.js` asks after a read whether the account is still the one that asked, and never after an action | Names begin `AtGroup`, `AtGroups` or `AtGrp`. One store, `AtGroupStore` (02 §2.23a, §3.8), over the network and never the outbox. After every wait it asks whether this is still the account that asked and may still be written for (C-258): if not, no state, no toast, nothing kept, no further write, but for an account's own side of a membership whose other half was sent. A test does every action with the account gone at each wait (`AtGroupLeavingTests`). Its rows are merged into `NotificationStore.items`, and one dated ahead marks nothing past now as read. `SpaceStore.refresh()` follows a group joined or confirmed and a tracker space made. Owner 02 | the web reloads its page on a switch, and here an answer would land in the next account |
| C-293 | A group's picture (D-34): it is in the group's space, read with the person's own access, and the web keeps an object URL for the page's life (03 §2.8.17) | `AtGroupPictures`, an actor, in memory only: never the app's image cache or a file. One read at a time for each picture; a failure left alone five minutes (C-53); 60 pictures and 20 MB at most; kept under the account that read it and let go when that account goes, a read still out included. Owner 03 | a space is access control: what one account may see is not left on the device for the next |
| C-294 | Atmosphere Groups' screens (D-34): where iOS doesn't copy the web, which reads "not known yet" as an answer in places and leaves a group's space without its name | **Not known is said as that.** A group of yours whose list isn't in, or couldn't be read, stands as `reading`, with nothing to press, and its page speaks as to a member (the web does too since `f77ba88c`, `countsAsMember`; before that it offered Ask to join). A look-up nobody answered is unreached, with Try again, and only a no is not found. A session as the group that couldn't be asked about says so, with Try again (the web keeps loading). The list, waiting with no signal, says it needs one. Try again on a group's page reads its challenges too, and all of it is read again when the network is back. A sheet that runs the group opens with nothing chosen until what it changes is read, and its Try again shows that it is running. New group, asked for a group of its own, waits for the host's answer and says when none came (the web shows the other form and swaps it, or leaves it there). **Nothing passes in silence.** A press with no signal says why and opens no sheet. A host that answers a request to join with neither yes nor wait is "Couldn’t ask to join.", and Ask to join stays up with its message. The people waiting are answered one at a time. **A group's space wears the group's name**: Friends' strip (its picture too), New tracker's Which space, a tracker's Sharing section, the words before one is filled in from Apple Health, and someone's tracker in it (`SpaceStore.groupName`, 13 §6.2); over Atmosphere Groups alone the strip says "Only the group’s members can open what’s in it.", not "Private groups…"; the web says "A private group", "A group" or nothing. Someone's tracker in it opens the group's page, and leaving New group's own form names the group. **The page goes as it was**: after leaving or deleting it shows the group until it is gone, and a sheet closes only when what it was for has gone. Owner 13 (§6.10, §6.7, §2.4) | a failed read is never read as none, and a space is the group's, not "a private group" (the strip's line is C-336's since web D-84) |
| C-295 | A group's invite as a push (D-34): the web registers its server for the person's inbox (`registerInviteNotify`, `POST /groups/notify`) and sends a web push | not ported: iOS has no web push and its reminders are local (03 §2.9). It never calls `/groups/notify` and doesn't read `capabilities.groupNotify`; an invite is found when the app reads the inbox. Owner 03 | a server push needs APNs, which nothing here has |
| C-296 | When the groups are read again (D-34): the web reads them when its page is loaded, and an app stays open for days (02 §2.23a) | `AtGroupStore.cameToFront()`: as the app comes to the front, at most once in 15 minutes by the store's clock, never while a read is out, and the same `refresh()`, with the profiles and rosters already in read again too: a page's own `refresh()` leaves those. Owner 02 | an invite is only found by looking (C-295) |
| C-297 | Several people may run an Atmosphere Group, and its records are written whole (D-34): a role, a membership, the details, a rule or a policy saved from what this device last read puts back what another admin changed or took away since, a permission or a member's role included. The web did, until 2027-01-01 | Read again, then written: the action takes what was shown (`from:`) beside what it is to be, reads the record as it is now, and applies only the difference (`AtGroups.merged`, `AtGroupPolicy.with(rolesTakingPart:from:)`, `DetailsDraft.patch(from:)`). What has gone meanwhile isn't made again: nothing is sent, and the store says so. A new write over a group's record follows this. Owners 02 (§2.23a), 13 (§6.10). (`AtGroupActionsTests`, `AtGroupSheetModelsTests`, `AtGroupRolesModelTests`, `AtGroupRulesModelTests`, `AtGroupPolicyTests`) | a permission taken away must not come back from a sheet that was open |
| C-298 | Reporting an Atmosphere Group (D-34): its page shows what strangers wrote (its name, picture and about, its members, who asks to join and what they say), and Apple asks for a way to report that (App Review 1.2). The web's page had none until 2027-01-01 | The group's page has More with `Report the group`, for whoever doesn't run it (13 §6.10): `ReportItems.item` over a `ReportTarget` of the kind `account`, with the group's DID, handle and name. The sheet, what is sent and who reads it are those of a person's profile: nothing new. A private group's page has none: each member's own page does. Owner 13 | the web does the same since 2027-01-01; a report to the group's own host is left to that host's tools |
| C-299 | Reading an Atmosphere Group again before each write (C-297) asked every member's host too, so one that was slow held up the write, and what was read had grown old by the time it went; and what the web's `groupStore.js` does around a write and a read, seen again (D-34): the fields another app keeps in a group's record go, a person whose handle was looked up counts as a group from then on, a list closed to this account goes on being shown, and an app ended while a host lets it in never hears of it | **Around a group's write**: only the group's own repo is read again (`AtGroupService.ownRoster`), and nothing slow stands between that and the write: a picture goes up first. Who has confirmed stays as last read. What the app doesn't know in a record is kept beside what it does (`others`, never on the device), and written back as it was. What can't be meant any more is refused, with nothing sent: a role someone has by now, a request that went, a policy that would leave nobody taking part, details that are gone. **Around a read**: a DID is a group once something of one was read under it (`isKnown`), never for having been asked about. A roster that is closed takes the members and the tracker space's address with it. That this account asks to join is kept on the device before the request goes. Many groups are read eight at a time, and kept once. Owners 02 (§2.23a), 03 (§2.8.17). (`AtGroupMeanwhileTests`, `AtGroupStoreTests`, `AtGroupSpacesTests`, `AtGroupRecordsTests`) | the write must not depend on who is slow, nor undo what this app can't see; an account's own private groups never disappear because of what was typed in a field |
| C-300 | Where VoiceOver goes in a sheet, once a press has taken its own button away or the sheet has turned to another page: `.accessibilityFocused` moves it on a page and does nothing in a sheet, not even in a bare SwiftUI one of a text and a button (iOS 27.2's simulator, heard on 28 December 2026), and `AccessibilityNotification.ScreenChanged()` alone lands on the grabber | **`.takesVoiceOver(turn)`** (`DesignSystem/Foundations/VoiceOverLanding.swift`), which looks the element up by its place and asks UIKit; a sheet's title through `SheetTitleFocus`. A page keeps `RouteFocus` and `.accessibilityFocused`. New sheets use it. The sheets that run an Atmosphere Group do; the others are in README's "Known and left". Owner 10 (§9.7). | nobody who can't see the sheet should be left at its top edge |
| C-301 | A challenge in an Atmosphere Group (D-34): the web's page says "Private group · 3 people" over a lock for a challenge in any space, a group's among them, though anyone may be able to join that group (13 §7.4, 06 §2.8) | Its page's eyebrow says **"Group · 3 people"**, with no icon, as its card has none on Friends' strip. `Groups.eyebrowFor` takes `atGroup:`, from `ChallengePage.Facts.inAtGroup`, which `AtGroupStore.group(ofSpace:)` answers. A private group's keeps the lock and its words. Owner 13. (`GroupsTests`, `AtGroupSpacesTests`) | C-294's rule, which the page missed: a space is the group's, not "a private group". The web says the same since D-84, and a circle's page Circle (C-336) |
| C-302 | Delete account and Atmosphere Groups (D-32, D-34): the web says "You stay on the member list of groups you’re in until their owners remove you." to someone in one, who can leave it, and nothing of the group they started, which a deletion leaves standing (`account-deletion.md` §13.1) | That line is for someone else's **private** group alone. In an Atmosphere Group, or when their groups couldn't be read, **This stays** has one more: "Atmosphere Groups you started or joined, and your place in them. Leave or delete a group on its page first." What is deleted is the same on both apps. Owner 13. (`AccountDeletionTests`, `DeleteAccountTests`) | what a deletion leaves is said before it, and the person can still do something about this one. The web's too since D-84, its first line of circles (C-336) |
| C-303 | The web's landing has a second section of words under How your data works, `Coming soon to iPhone and iPad` (an h2, a lede and three cards: Apple Health, Shortcuts and Siri, Widgets; `screens/landing/IosSoon.jsx`, 2026-12-31) | The app's landing doesn't draw it: after `How your data works` come the legal links, as before. Owner 11 (§10). | it tells a visitor on the web that the app is coming; someone reading it in the app has it |
| C-304 | The free limits (web D-43, plan Phase 18): without supporting the app, so many active trackers and custom boards are in use at once, the oldest first, and the rest are read only. What the web says beside each is a button that opens its Support sheet, with Stripe's prices | **The web's rules and words**, in `Util/Limits/Limits.swift` and `LimitsWords.swift`, held to `src/utils/limits.js` by `Fixtures/limits.json`. The store marks what is past a limit (`RepoRecord.overLimit`, never in the record) and refuses (`StoreRefusal.readOnly`, `.trackersFull`, `.boardReadOnly`, `.boardsFull`); a screen asks `isReadOnly` where it means "takes no log" and `isArchived` only where it means archived. The numbers and the end of support come with the status answer and are kept on the device (`tracker-support-<did>`), read at sign-in and again on coming back after ten minutes (`LimitsWatcher`). Siri, Shortcuts, the widgets, the Control Center controls and Apple Health go by the same mark: Health waits as it does for an archived tracker (`HoldReason.pastLimit`, "Paused while read only") and carries on when the limit goes. **Different here**: the button opens the App Store's sheet (24 §8), and isn't drawn where nothing can be bought or managed from this device, the sentence staying; no price and no other way to pay is named (C-91); a subscription this phone holds for the account lifts the limits at once, before the server has heard (`keepSupportHere`). `LimitNote` and `SupportButton` (`Screens/Shared/LimitNote.swift`) open the sheet from where they stand, so one works inside another sheet. | one account is under one limit on both apps, and what was paid for never waits |
| C-305 | What a tracker reached (web D-46, P21.3) is written into its record, which is public for a public tracker, by the watcher that celebrates (`GoalWatcher.jsx`) | `ReachedRecorder` (02 §2.24) is a class of its own in TrackerKit, followed by the app container for as long as the app runs, and it reads the stored entries only (`entriesByTracker`), never the ones Apple Health adds to a page (`effectiveEntriesByTracker`). Owner 02. | the app's own watcher runs only while there is a window, and a log made by Siri or a widget can reach a goal with none. A figure that stays on this device must not be told by saying that a goal over it was reached; a figure copied into the account is a stored entry and counts |
| C-306 | The sheet of someone else's tracker's tile, on Discover and on a profile (web spec §10.46; 13 §2.10): on the web the tile's button is named with its kind ("Run by @jonasberg.bsky.social, An amount. See what it tracks"), since a name there replaces the words under it, and a press in the sheet closes it and acts at once | The tile's button is named "Run by @jonasberg.bsky.social. See what it tracks" and its kind and whose it is are its value ("An amount, @jonasberg.bsky.social"), as every tile's words are (10 §9.9). What a press in the sheet leads to (your copy made, the copy you have, its owner's profile) is done once the sheet has closed: the copy's toast belongs on the page, the sheet that asks who can see a health tracker can't come up while this one is going, and a page can't open under a sheet. A held Track this too toasts at once and the sheet stays, as on the web. |
| C-307 | Which view Trackers opens on (web D-39, 2026-12-31; I-137): on the web the tab and every plain way to Trackers is a link to `/trackers/board`, so a press of the tab always shows the board | `TrackersViewState()` starts on **the board**, at a new scene and after an account change, and `Paths.trackersPath` is `Paths.boardPath` (the list is `Paths.listPath`, `/trackers`), so what falls back to Trackers (a record with no address, a flow left, `openTrackers()`: All trackers on Home, Your trackers, a tracker deleted) lands on the board as the web's does. **The tab still shows the view its scene last showed** (12 §1.3): the switch is state here and not an address, so someone who prefers the list keeps it. What only the list does names it: a link to `/trackers`, search (Spotlight, the intent), See archived trackers (`openArchivedTrackers`), an area that can't be opened (`openAreas`), `/folder/*`. Owner 12 (§1.3). (`TrackersViewStateTests`, `PathsTests`, `PageTransitionTests`, `AppRouterTests`) | the same first sight on both apps; a native tab keeps its state |
| C-308 | The boot screen's chrome (web P16.1, 2026-12-31; I-138): the web's `bootChrome` answers `'side'`, the sidebar from 1000px and no tab bar under it, for someone signed in before first run is known to be done, and for a sign-in that has just come back (`signingIn`, read from the address at page load) | `GatePhase.bootChrome(authReady:storeIdle:onboardedAt:offline:hadSession:signingIn:)` is the web's rule with its three answers. **`.side`** draws `BootingShell(hasTabs: false)`: where the layout has a sidebar, the sidebar beside the page's shapes; on a phone the shapes alone, as `.bare`, since a phone's only chrome is its tab bar. `hadSession` is `AuthSession.hadSessionAtLaunch`, read once in `init`, as the web reads it once at page load (it was read live, which a sign-in would have changed under the boot screen). **Nothing passes `signingIn`**: the app's sign-in comes back into the running app, whose session check is over, so there is no page load to draw a boot for. Owner 11 (§2.1). (`GatePhaseTests`, the web's `check-shell.mjs` vectors) | the page's shapes are the app's already, and would move by the sidebar's width when it landed |
| C-309 | A tracker's own widget and the Log widget (the app's own, 2026-12-31; nothing of the web's to follow) | **What a tracker's widget says is its page's head**, 12's `TrackerPage.heroModel` and nothing worked out anew (`GlanceFigure(hero)`): the label, the figure, the unit, the note and the goal's bar with its plan's mark (D-30). The app works it out when it writes the snapshot, for now and for the start of each of the next 7 days, of next month and of next year (`GlanceFigure.turns`), keeping only the ones that differ, so a widget not opened for days still says "0 of 8 glasses" on the morning and never yesterday's figure; past the last one it says what it last knew. **No figure** for a tracker whose figures show only in the app (C-85): its widget says "Its figures show in the app." **Private columns**: the head is the owner's, read whole on the owner's device, as the page is; while the parts aren't read the head is the page's waiting one. **The last seven days** on a medium widget, beside the words: which have something logged (`WidgetSnapshot.loggedDays`; for a yes or no a yes), a filled round or a ring, never a colour alone; none for a project or a tracker whose figures show only in the app, none on a small widget, and none at text sizes above `xxLarge`. **A tap**: the widget has one button, the board tile's round one (12 §1.3). A yes or no is ticked where it stands (`MarkHabitDoneIntent`); anything else has a plus that opens its log sheet (`OpenLogSheetIntent`, a foreground intent, not in Shortcuts). The actions are buttons with an intent, never a `Link`, which a small widget ignores. A press anywhere else opens the tracker's log sheet (`…/log`), or its page when the widget is set up to Open its page; a project, a connected or an archived tracker has no log sheet, no button, and opens its page. A note is drawn whole or not at all, never cut short. **The Log widget** shows the trackers chosen, in the order chosen, or with none chosen every tracker logged by hand, the ones not done today first (4 on a small widget, 8 on a medium, fewer at larger text). A widget set up with a tracker that is archived, deleted or another account's says "This tracker is archived or gone. Edit the widget to choose another." and opens the list. While the phone is locked the name, the emoji and every figure are hidden (`privacySensitive`), as on the other widgets. No metric (I-92) and no route. Owner 21 (§10.4, §10.5). (`GlanceFigureTests`, `WidgetSnapshotTests`, `WidgetGlanceTests`) | one fact, one place: the widget and the page can never disagree |
| C-310 | The web's landing takes presses (P7.6): `useLandingPlay.js` holds the presses, ticks once a second on the page's clock, and says what a press changed in a polite status; Water's tile has a plus that is the tile's own button | **The same rules and words** (`LandingPlayRules`, 05 §2.32.3), with four things the platform's way. (1) The reading clock reads the device's real clock (`Date()`, a `TimelineView`'s tick), never the store's clock or a Debug build's `-now`, which fix the sample's moment only. (2) What a press changed is posted as a VoiceOver announcement, since there is no live region. (3) The whole tile is the one button (10 §9.9), so Water's plus is a drawing beside the ring, not a second control. (4) Run and Stretch, on or off, are a toggle that is selected when on, where the web has `aria-pressed`; Reading's running note is read as `Running for …` and the tile says it updates often | I-136's option (b), the owner's. 11 §10.1a, 10 §9.9. |
| C-311 | Accepting the terms and the account's email (web D-40, D-41, P17): every account is asked once for each `TERMS_VERSION` to accept the terms and the privacy policy, and, where the server keeps an address, Settings has its newsletter and its email notifications | **The web's step and words** (`Terms`, held to `src/utils/terms.js` and `constants/legal.js` by `Fixtures/terms.json`), at the gate's new phase `.terms` (11 §2.19): after `.deleting`, before the account's records are waited for. Due only on what this launch's session check said, so offline, a read that failed or a server that says nothing of it asks nobody. **Different here**: (1) the version asked for is the one the build holds, so raising `TERMS_VERSION` reaches this app only with a new build. (2) What is asked is fixed when the account is opened (`AuthSession.termsAccepted`), so a session read again never brings the step up over a page being used. (3) The gate is the app's own window alone: Siri, widgets and Apple Health go on for an account that is asked, since this is a record of agreement and not a lock. (4) An address and the kept places wait through the step, and the two legal pages open over it. The email rows are 13 §11.2's. Owners 03, 11, 13. (`TermsTests`, `GatePhaseTests`, `AppRouterTests`) | the same agreement on both apps; nobody is put out of a page they are on |
| C-312 | The web's splash (web P7.8; I-142 settled as (b)): the mark in motion and the app's name wherever the app loads for nobody known, drawn after 600 ms and dissolved into the page that follows; its words are the update gate's | **`BootSplash`** over the gate at `BootScreen.splash`, which stands in for `bootChrome == .bare` while online and for `flowBootShape == .neutral` (`GatePhase.bootScreen`, one answer for the whole window). The drawing and its timing are TrackerKit's (`SplashMark`, `SplashMotion`, held to `ui/brandMark.js` and `ui/splash.css` by `Fixtures/splash.json`), a frame worked out from the time since the wait began and drawn in one `Canvas`. Under Reduce Motion the mark stands finished and only fades in, and nothing dissolves. **No words**: there is no update gate. The line the web keeps for them is left empty, so the mark stands where the web's does. Hidden from VoiceOver, as the page under it says that it is loading. Offline with the session known to be over is as it was: the page, saying so. Owners 10, 11 (§2.1a). (`SplashMarkTests`, `GatePhaseTests`) | the same first sight; the app's wait is short, so most launches never draw it |
| C-313 | The web's landing under its board (I-139 settled as (c)): a second line, `What else it does`, and How your data works as rows | **All three, in the web's words** (`LandingFeatures`, held to `utils/landingFeatures.js` by `Fixtures/landing-features.json`; 11 §10.1, §10.1b, §10.2). The cards stand in the board's own columns on iPad and one under another on a phone. Where a sample row's source doesn't fit beside its words (a phone, the largest text) it goes under them. A sample row is one element, read "Posts, 12 posts this week, from app.bsky.feed.post". `Coming soon to iPhone and iPad` stays out (C-303). Owner 11 | every item is something this app has too |
| C-314 | Trackers suggested from the account's other apps (web D-45; I-140 settled as (b)) | **The web's catalogue, rules and words** (`AppSuggestions`, held to `utils/appSuggestions.js` by `Fixtures/first-run.json`), in first run's ideas and at the top of New tracker's From another app. `AppSuggestionsModel` reads through `TrackerStore.readOtherApps`, which keeps what it read in memory for five minutes by the store's clock and nowhere else; a read that failed, or being offline, offers nothing and is asked again once back online. In first run a section that arrives after picking has begun goes under the idea field and not over the ideas, so nothing moves under a finger. The web's `importPastFrom` is `importPastFrom(_:_:)`, whose rows are `AutoEntryDiff`'s `.history(cut:from:)`. Owners 02, 05, 11, 12, 14. (`AppSuggestionsTests`, `OtherAppsTests`) | the two apps' first runs offer the same |
| C-315 | A private space on first run's last step (I-143 settled as (b)) | **The web's rules and words** (`FirstRun.whoChoices`, `visibilityFor`, `spaceOffered`, `spaceMeans`, `planCheckins`' `inSpace`): the third word in each menu where spaces work, one lock line with the not-encrypted sentence, and Finish making the personal space before it writes anything, staying on the step when it can't. What Apple Health fills (25 §3.1) is left out of the check-ins for its own reason, and its sentence comes before this one's. The choice is a type of its own, `IdeaVisibility`, since a space is a destination and not a visibility. Owners 05, 09, 11. (`FirstRunTests`) | a health tracker can be private from its first entry |
| C-316 | Log in words and the weekly reflection (22 §11.1, §11.3; I-17, I-18, I-20 and I-96): specified as a flow with an artboard of its own, a tool that looks trackers up, and a reflection streamed onto a tracker's page | **Log in your own words** is a step of the log sheet (11 §8.1a), reached from its picker, so what logs is the sheet's own calls and its one Undo rule. One pass over a catalogue of the trackers that can be logged to; where they are too many for the model, the ones the rules found in the note go first. **Nothing is written until the person presses Log**, each line is ticked, can be changed, and is read again as the log sheet reads typing (`LogWordsState`), and what matched nothing is listed. Without Apple Intelligence the same step reads by rules (`QuickParse`), and says nothing of a model. **Your week** is on You (13 §13.2a): last Monday to Sunday, every figure worked out by the app (`WeekFacts`); with Apple Intelligence two to four sentences over them, each refused if it holds a figure the facts don't, and a question. Kept in a file on this device, out of backups, until the next week or until the week's own figures change; never a record (I-20). The label is `Written by Apple Intelligence on this iPhone.` (I-18). Another unit said for a free-text tracker is asked about, never converted (I-96 (a)). Note starters, chart readings, alt text, journal tags and the Log in words intent (22 §11.5 to §11.9) stay for later. Owners 22, 11, 13. (`LogWordsTests`, `WeekFactsTests`, `WeekStoreTests`, `IntelligenceServiceTests`) | a model may propose, and never writes or works out a figure |
| C-317 | The outbox sends again by itself (02 §2.3, "Trying again"): the web's timer runs while the tab is visible and online | `TrackerStore.retryLater` over `StoreTimers`, which the app's clock drives and a test's is moved by hand: three seconds doubling to two minutes, or as long as a 429 asks, a quarter over at random. On screen is the scene's (`setOnScreen`, `AppEffects`); coming back into view sends at once. Never after a refusal that only signing in again mends. Owner 02. (`RetryTests`) | the web's rule, on a clock a test can hold |
| C-318 | The web's Search and commands and its fuller keys (web D-49, 2027-01-01; I-147): the web's key layer takes `⌘K` or `Ctrl K`, `G` then a letter, `L`, `?`, and `E` and `H` on a tracker's page, and its Keyboard shortcuts choices name them | **The app's keys are the ones it had** (11's `ShortcutLayer`: Space on Home, `N`, `/`, the check-in's, Esc), and `YouSettings.shortcutChoices()` keeps the words 13 §12.6 quotes (`Space starts a check-in on Home, N makes a tracker, / searches, and a check-in answers to 1 to 5, N and L.`; `No single-key shortcuts. Tab and Enter still reach everything.`), since the web's new words would name keys the app doesn't answer to. No palette, no list of keys, no `See every shortcut`. `KeyboardRules` is unchanged: what the web added is a chord and a sequence, and a single key is gated as it was. If I-147 is answered (b) or (c), the choices' words are written for the keys the app then has, not copied from the web |
| C-319 | Once the web has moved the five settings nobody else needs into the private space (D-50), the public preferences say `inPrivateSpace: true` and hold none of them | **The app reads that as "not known here", never as the defaults**: nothing is posted to Bluesky by itself (`PreferencesValue.effectiveAutoShareEnabled`), and a new tracker starts Off your profile (`HealthData.startsAs`), until the account sets either one here, which writes the public field again and the web then moves. A chart is kept where its board is (`LeakRule.inferSpace` goes by `dashboard`), so one of a private tracker on a public board is refused, never sent to the space | The web's own rule for a device that can't read them (`trackerStore.settingsSettled`). The rest is I-148. |
| C-320 | Which grouping Trackers opens in (web D-53, 2027-01-01): on the web the list and the board are by area unless the address says `?group=checkin`, and the choice is a word on the address that nothing else keeps | `TrackersViewState.Grouping.start` is **by area** (`.folder`): a new scene, another account, a stored word the app doesn't know, `openList()`, `openBoard(key:)` and an address that names no grouping. `Grouping(address:)` and `query` are the web's `groupFrom` and `groupQuery`: only `checkin` is by check-in, `?group=folder` and any other value are by area, and the default writes nothing. Group by lists `Grouping.choices`, Area first, in the web's words (`Area`, `Check-in`; in the toolbar `Grouped by area`, `Grouped by check-in`). **A scene still keeps the grouping it last showed** (`trackers.group`, 12 §1.3), as it keeps its view (C-307): the select is state here and not an address, so someone who picks By check-in keeps it, and an address still goes over what was kept. Owner 12 (§1.2, §1.3). (`TrackersViewStateTests` over `Fixtures/trackers-grouping.json`; `DeepLinkTests`, `AppRouterTests`, `TrackersViewModelTests`, which were only parsed) | the same first sight on both apps; a native scene keeps its state |
| C-321 | The line about what others see of check-ins on first run's last step, and Books' reason (web spec §10.48, 2027-01-01; 11 §9.3): the web says the line in the words of the check-ins the step makes, some of which may be private there (`checkinsLine` over `listPrivacyLine`), and 11 said it "when either is on" | **`FirstRun.checkinsLine(plan)` is `CheckinSetup.privacyLine` while the plan has a check-in, and nothing with none**: the app's check-ins are all public (I-148), so the web's other two answers (nothing when every one is private, the public ones alone when mixed) can't arise, and the fixture's rows, made without `privateOk`, hold exactly these two. **`FirstRun.libraryLockLine(ideas, spaces:)` is the web's**, under the rows and before How far back. No row for the check-in itself (I-153). Owners 05, 11. (`AppSuggestionsTests.whoJoinsWhat`, `whyNoPrivateSpace`) | a line about check-ins is said only where one is made |
| C-322 | Someone who has what supporters have and doesn't pay (web D-55, 2027-01-01): the status answers `source` and `sources` with `anisota` (an Anisota membership) or `grant` (given by an admin), which 24 §8.3 read as support on the web | The Support sheet is state `web` with no reading and no action, its description the web's `thanksWords`, word for word (`SupportWords.thanks(_:)`), and Settings' row reads `Anisota member` or `Full access`, as the web's; where Stripe, Patreon or Apple counts too, that one is named, as before. `SupportReading.via` keeps which it is (only those two words), so once it has ended `LimitsWords.without` says `Your Anisota membership has ended.` or `Your full access has ended.` where it said `Your support has ended.` (`limits.json`). No plan is offered to either, as to any supporter. Their badge, limits and 30 days are any supporter's. |
| C-323 | The heading over the trackers no check-in asks (web spec §10.68, 2027-01-01; 12 §1.3): the web's `checkinGroups` titled them `Not in a check-in` whenever there were check-ins, and 05 §`checkinGroups` quotes that line | **`BoardGroups.checkinGroups` titles that group only under another group**: where it is the one group (check-ins that ask no live tracker) its `title` is `nil`, as with no check-ins, and the list and the board draw it with no heading. Owner 05 (the algorithm), 12 (§1.3). (`BoardGroupsTests.theRestAloneIsUntitled`) | a heading over everything says nothing; the web's rule, and Home's list already had it |
| C-324 | The ideas (web D-60, 2027-01-01): the web rewrote the catalogue (159 presets in 23 groups), gave 35 of them a goal for the year, put a second line on first run's chips, made More ideas the groups as chips, said under each pick on the last step what it will be, and listed the ideas of the kind picked in New tracker | Carried whole, and the same in both apps. The rules are 05 §2.33.0 (`YearGoal`, `PresetGoal`, `PresetNotes`, `TrackerForm.ideaLine`, `ideasForKind`), held to the web by `ideas.json`. How the app draws it: a chip with a second line is 48pt high (`ChipToggle`'s `sub`; one beside it without is as tall), and More ideas' groups are `ChipRadio`s in a row that scrolls sideways on iPhone and wraps on iPad, each spoken with how many of its ideas are picked ("Fitness, 2 picked"). Every detail of D-60 is a default the owner hasn't reviewed, so a change to the web's lists or figures is carried by running the exporter. Written on Linux: the screens were parsed, never built. |
| C-325 | The page gate for a moderator (28 §4; web D-66, `src/hooks/useModerated.js`). **Both apps go by one rule since the review of 1 January 2027**: (1) what stands in this moderator's own list is taken down without asking; (2) an answer ASKED before this moderator last acted on the account that owns the key is stale and asked for again (the store's `touched`; an answer is stamped with when it was asked, not when it landed); (3) otherwise an answer is good for ten minutes. As first written the two apps differed, the web going by the older of two answers (web-faults.md, AZ, mended), and the app keeping a moderator's own action as the newest answer | The web's rule, in `ModeratedReads` (`stands`, `fresh`, `said`, `missing`) over `ModeratorStore.touched`, which `take(_:)` stamps for the account acted on; what is asked is `Moderator.probeKeys`'. The app's own part is only how it notices: nothing re-renders a model when ten minutes pass, so an answer that aged out is asked for again when whoever shows the page next reads `TakenDownModel.state` (or `TakenDownList.down`), never after a failure, which waits for Try again or the connection; and two askers of one question at once share one read | One rule is the point: a moderator sees what everyone sees except for what they did themselves, at once. What a moderator did may reach further than the one record (a hidden tracker's check-ins), so everything of that account is asked about again rather than worked out here. Change `useModerated.js#useAnswers` and `ModeratedReads` together; `ModeratorStoreTests.aModeratorsOwnActionsAreLaidOverAtOnce` holds it |
| C-326 | Where the gate is (28 §5): the web composes `useModerated` into each screen and draws `TakenDown` there | The gate is in the page models: `RemoteTrackerPage.State`, `ActivityPage.State` and `ChallengePageModel.State` each gain `.takenDown(stopped:)`, and `ProfilePage.Blocks` gains `down` (with `ProfileModel.isNameless`, `takenTarget`, `standingLine`). The models ask `TakenDownModel`, never about your own things, never about a tracker in a space. A challenge whose gate failed to answer is `.unavailable` with "This challenge didn’t load" and Try again | A `switch` over a page's state is exhaustive, so a screen that forgets the state doesn't compile; and the rule "a failed answer is never not hidden" is tested once, in the package, where it can run on Linux |
| C-327 | The confirm before Keep off feeds and Stop showing (28 §6; the web's `overlays.js#openModerate`) | An app overlay: `OverlayQueue.Kind.moderate` (needs an account, like `report`), `OverlayPayload.moderate(ReportTarget, ModeratorChoice)`, `OverlayCenter.openModerate(_:_:)`, drawn by `ModerateSheet` as a `ConfirmSheet` sized by its content. The Moderation page's group sheet closes itself first, so one sheet is up at a time. A failure keeps the sheet and says why in a toast | The web's shape; the overlay queue already orders a sheet over a menu's close, and keeps it from a signed-out visitor |
| C-328 | Who is a moderator inside TrackerKit, and Settings' row (28 §4, §7) | **The app decides**: `ModeratorHandle.isModerator(auth:backendConfigured:)` is `capabilities.moderator` for a signed-in account on a build with a backend, and only then does `AppEffects`' `ModeratorQueueLoader` call `ModeratorStore.ensure(as:)`, which binds the queue to the account. **TrackerKit asks the queue**: `SocialContext.staff` is the store when it holds the viewer's account, nil otherwise, so a page model never reads `AuthSession`. Settings' row is `SettingsRows.RowID.moderation` (group `.account`, after Blocked accounts, `Inputs.moderation: Staff?`, nil for everyone else), its value nothing until the queue is read, then "No reports" or "4 reports" | Page models have no session (02's `SocialContext` carries the store's account alone); the row's words are the package's, so `SettingsRowsTests` holds them on Linux |
| C-329 | The challenges you joined that a moderator took down (28 §5; web D-66, `useModerated.js#useTakenDown` in `useChallengeList`, `useJoinedChallenge` and `useFriendsGroups`, `Challenge.jsx#OffYourList`) | Ported whole, in the three list models rather than in screens: `ChallengeListModel` (an item's `state` is `.down` and it carries no challenge; the row's words are `GroupPage.unread(gone:down:online:)`), `JoinedChallengeModel` (never the one picked) and `FriendsGroupsModel` (left out), each over a `TakenDownList`; the challenge's taken-down page has Remove it from your list for someone who joined it (`ChallengePageModel.hasPlace`, `removeTakenDown()`; `TakenDownView`'s `extra`), which goes back as a gone challenge's Remove does, to Groups where there is nowhere to go back to. **So the app's own surfaces go by it with no code of their own**: an area's page, the Challenge widget and Home's glance (`GlanceSurfaces`), Siri's challenge intents (`IntentServiceAdapter.joined()`, where a taken-down one is not found) and the free limits' watcher, which like the web's `challengesOver` doesn't read a taken-down challenge as over. As the web: a challenge the index can't say about stays in the list, since its page asks again before it draws | A widget or an intent that named a hidden challenge would be the one place it still showed; putting the question in the models every one of them reads is the only way none can forget it |
| C-330 | When an account is read, and from where (02 §2.5, §2.10; 03 §3.5a): the web asks the account's own host for its public records, reads the two long lists in ranges, and reads the account once a load | **The same reads and the same rules** (`OwnRepoReader`, `BFFClient.ownReads`, `OwnReadCuts`): the host itself for the own public repo, the backend for anything that isn't a plain answer and for the rest of that load, never for a write, a space or a part. Two things are the app's. The second read, for spaces that changed after the merge began, is the same resync's (`Resyncs`), so what follows a resync follows it too. And **the app coming back to the front begins no read beside one that is out**: that one's answer is as new, and when it brings nothing another begins then. A resync out for two minutes (`StoreLimits.resyncStands`) is taken for lost, since iOS may never answer a request a sleeping phone left open. Owners 02, 03. (`OwnRepoReaderTests`, `OwnReadsTests`, `OwnReadsOnADeviceTests`, `ResyncTests`) | an app is brought to the front far more often than a page |
| C-331 | Who is in an Atmosphere Group, and whether they confirmed (D-34; web `c8fe5884`): that is in each member's own repo, and every launch asked every member's host, for a list most launches never show | **The web's**: a launch reads the group's own repo and this account's confirmation (`AtGroupStore.loadOwnRoster`), everyone's is read by the screens that show who is in a group or how many, and a member's `isConfirmed` is true, false or not known: "Haven’t confirmed yet" is said on false alone. The count last read is kept on the device (`lastCount`), never who. **Its own** (the app stays open for days, C-296): reading again in front reads everyone again only in the groups a screen had read them in; Friends' strip says how many are in each, so it asks for them as Groups does; and one read that was out while everyone was read isn't held over it. Owners 02 (§1.17, §2.23a), 03 (§2.8.17), 13 (§6.10). (`AtGroupMembersTests`, `AtGroupServiceTests`) | as many hosts as the groups have members, one of them slow, for a launch that shows none of it |
| C-332 | A launch waited for the session's check, 8 s at most, though the account and its copy are on the phone; the web opens ahead of it since `c8fe5884` (`useAuth.js#opensAhead`) | **The web's conditions and rules** (03 §2.2 "Opening ahead"), in one pure rule, `LaunchAhead` (`Util/Shell/`), that the app target knows nothing of: `AuthSession.start()` gives it what the client kept of the session, the deletion's notes and flags and `OnboardingFacts` of this device's copy. Every call waits for the answer in the one place the client hands out the token, so a call added later can't leave early; a token taken from the Keychain for a request of its own must be `settledToken(as:)` instead. A saved profile from before this has no terms in it, which is unknown, so **the first launch after the update that brings this still waits**. Widgets, intents and a Health wake in the app's process go through the same client and wait the same way. Owners 03, 02, 11, 12. (`LaunchAheadTests`, `LaunchAheadClientTests`, `LaunchAheadOnADeviceTests`) | the app is up as soon as its copy is read, and nothing is sent that wouldn't have been |
| C-333 | A change in Apple Health may start the app in the background, for about thirty seconds, and each such start read the whole account, 100 rows a request: with years of entries it ends before they are in, the change is never done with, and the next wake starts over (20 §5.4; the web has nothing like it) | **A start for Apple Health binds the account and paints this phone's copy, and doesn't read it** (`TrackerStore.initialize(did:handle:reading:)`, `readIfUnread()`; 02 §3.9), nor does a scene made in the background, nor what its spaces answer. The app coming into view reads it, and so do a widget's or an intent's start and the background refreshes, as before. **A change that only goes on this phone is done with once the overlay's file holds it** (`healthNeedsAccount`), which is when no tracker of those types here is agreed to be copied from this phone, by its receipt. What is copied still waits for a whole load (rule 9), or a run logged by hand on another device would be copied beside it. Reading only the days that changed, for those, was left out: an account holds no other proof that a row isn't there, and a space's row has no swap to refuse a second one. Owners 20, 02. (`HealthWakeTests`) | the wake does what it was for, and the account's records aren't asked for when it has no use for them |
| C-334 | The web counts records in other people's repos that name the tracker's owner, new Bluesky followers (web D-69): a connection with a `linkPath`, which the app doesn't count (I-172). New followers and New follows name the same collection, so an app that read the collection alone would write the accounts you follow over the people who follow you, in the account, and the web would write them back | **Such a tracker is left alone** (`Connections.isLinked`): no sync, no Bring in past history, no preview, no Change it; its days show as they are, and its settings say where it counts ("It catches up when you open Ethogram in a browser, not here."). It can be disconnected, renamed, given a goal, duplicated. `linkPath` is read and kept, its source and unit are worded as on the web (`sourceName(connection:)`, `knownSource(of:)`, `unitFor`), and the two ideas that make one aren't in the app's catalogue (`presetsHere()` in the exporter). A `linkPath` of any shape counts as one. Owners 01, 02, 05. (`LinkedConnectionTests`) | two apps never write the same day two ways |
| C-335 | The web's tab bar has a plus in its middle (D-76; 11 §2.3, §2.20): a button in a bar the web draws itself. The system's bar holds tabs, and draws a tab's symbol at the size of the others' whatever size it is asked for | **The plus is a tab that is never selected.** The bar holds `BarItem`, the four places with `.add` between the second and the third; `TabPressGuard` answers a press on it before the bar moves, opens the sheet and says no, and the selection's own setter does the same where the guard isn't asked. Its disc is `plus.circle.fill` drawn once at 36 pt into a template picture, which the bar colours as it colours the symbols, with no word; VoiceOver reads `Log or start something`. While the app loads it is there and does nothing. The web draws it quiet then, and this app can't say that of one tab without the system's disabled look, which wasn't tried. What else differs from the web's sheet: a tracker Apple Health fills in is no tile, as one another app fills in isn't (C-8); Invite friends opens the system's share sheet over it, since a `ShareLink` needs its button; the tiles are two to a row and the starts one at the accessibility text sizes. iPad keeps its sidebar, New tracker in it and Home's `Log something`. Owner 11. (`AddSheetTests`, `AddSheetStoreTests`, `WindowSizeTests`, `AddSheetUITests`) | the system's bar, with the one thing it has no word for |
| C-336 | The two kinds of group have two names (web D-84, 2027-01-02): an Atmosphere Group is a **group**, and what the code, the records and these specs call a private group is a **circle** | **The web's words and rule.** `GroupKind` (`Util/Social/Spaces/`) is `groupKind.js`, and `AtGroupStore.kind(ofSpace:)` says which a space is: a group only where its account is one the store knows. The words that name one take the kind: `Groups.eyebrowFor(kind:)`, `ChallengeEntry.spaceKind`, `GroupPage`'s, `RemoteTrackerWords.membersOnly`, `HomeChallengeCard`, `qualifyWords`. Where no group can be started the ways in say `New circle`, else `New group or circle` (`AtGroupStore.canStart`). Apple Health's words, which the web hasn't got, say neither: `the private space Runners`, `the challenge’s private space`. Type names, files, launch arguments and accessibility identifiers keep the older words. Where a spec here still says private group about what is read on screen, read circle. Owner 13. (`GroupsTests`, `AtGroupSpacesTests`, `GroupPageTests`, `SpacesViewTests`) | one word for two things is what the owner found confusing |
| C-338 | Someone who earned what supporters have by bringing friends (web D-78, 2027-01-02): the status answers `source` and `sources` with `invites`, which the app read as support on the web ("You support the app on the web. You can change it there.") | As C-322 has the other two that don't pay: `SupportReading.Via.invites`, the sheet's description the web's `thanksWords` (`You’re a supporter because you brought friends here. Thank you.`) with no reading and no action, Settings' row `Supporter`, and once it has ended `The time you earned as a supporter has ended.` (`limits.json`). Where more than one of the three counts, an Anisota membership is named first, then full access given, then this. The web's sheet also says until when (`utils/invites.js#earnedWords`), which comes with the rest (I-180). |
| C-339 | On the web a tracker of your articles can count only the publications you pick (web D-79): a condition with more values than one, `orEquals`. An app that read `equals` alone would count the first publication only, write those days into the account, and the web would write them back | **The app counts by every value** (`Connections.values(of:)`, `passes`), keeps `orEquals` through every edit (`cleanFilter`, a `ConditionRow`'s), and says the pick in a tracker's settings as how many, "Only in · 2 publications" (`Publications.words`), with no read of their names. Change it shows the pick as the condition it is, its other values under the field ("Or …"). Track this too leaves it behind (`Publications.without`) and Duplicate keeps it; a challenge's template carries no connection here (I-158). No picker (I-182). Owners 01, 02, 05, 12. (`PublicationsTests`, `TrackerCopyTests`) | two apps never write the same day two ways |

---

## 8. Owner decisions still open

Each item: the question, the options, the **RECOMMENDED default the build
proceeds on**, and the specs it touches. D-numbers are
`docs/design/decisions.md`. Questions that were implementation details are
answered in §7 and not repeated here.

**Decided on 2026-10-20 by the owner: I-6 (supporters, specified in
`24-supporters-storekit.md`) and I-12 (Apple Health consent, specified in
`25-health-opt-in.md`).** Both keep their numbers so every reference still
resolves; their entries now state the decision. The questions the two specs
raised are I-42 to I-46 (25) and I-47 to I-49 (24).

**Settled since by the owner's web decisions (2026-10-20), carried into the
port on 2026-11-22: I-1 (D-8), I-3 (D-22), I-4 (D-23), I-34 (the web
shipped its words), I-35 and I-36 (the web's P6.18 changed both screens) and
I-37 (recorded in `trackerPageLog.js`); I-39's default changed because the
web now has the screen. The update raised I-50 to I-53.** The owner decided these for the web app; the port
follows each one so the two apps stay the same, and each entry says what that
means on iOS. I-3 is the one where iOS adds something of its own (how a
signed-out visitor reaches a page), so the owner may still rule differently
for iOS.

**Raised by the 2026-12-16 and 2026-12-17 updates (web ddecb23 and 2ac5180:
Phase 8, P9.1, and what the build found): I-54 to I-108.** Six are settled
already: I-58 (09's second pass took 02's `ImportWorkout`), I-60 (#176's
book and film sheets ask, 14), I-76 (23 §6.18), I-77 (C-177), I-79 (11
and 03 took its default, C-197) and I-105 (the owner's word, 26). I-62 was
withdrawn by 04's own verification, and I-65, I-67, I-69 and I-72 name no
question (a log's "the next would be …"); they keep their numbers so every
reference resolves. The rest are open, each with its default, under the
headings below; the store's questions and the workout import's have
headings of their own. Four are the web's questions too (I-54, I-64, I-68,
I-71; I-78 was a fifth, answered by D-35, and I-80 a sixth, closed on
2026-12-31): an answer other than the default changes both apps
together.

**Raised by the 2026-12-17 update (web `7ad3c23`: #177's rest and #176):
I-109**, under Lexicon and web-parity fixes. It is the web's question too.

**Settled by the fixes of 25 and 26 December 2026, in both apps: I-38 (one
lifecycle for a challenge), I-51 (one tagline), I-122 (`swapRecord`) and I-41
(a) (128 entries).**

**Raised by the build (2026-12-22 to 25): I-110 to I-129**, under "Raised by
the build" at the end. I-110 (Delete account, chosen by the owner on 25
December 2026) and I-122 are settled. I-119 and I-127 are the web's questions
too.

**Raised by 26 (2026-12-26): I-130 to I-134**, under "Apple Health's past" at
the end. I-105, which 26 answers, is decided.

**Raised by emoji and any colour (2026-12-28): I-135**, under "Emoji and any
colour" at the end.

**Raised by the web's pressable landing (2026-12-31): I-136**, under "The
landing" at the end; settled the same day as (b), C-310.

**Raised by the web's D-39 and its boot screen (2026-12-31): I-137 and I-138**,
under "Trackers and the boot screen" at the end; both settled the same day.

**Raised by the tracker and Log widgets (2026-12-31): I-141**, under "Widgets"
at the end.

**Raised by the web's landing recut (2026-12-31): I-139**, under "The
landing" at the end; settled as (c), C-313.

**Raised by the web's D-45 (2026-12-31): I-140**, under "First run and From
another app" at the end; settled as (b), C-314.

**Raised by the web's splash (2027-01-01): I-142**, under "The loading
screen" at the end; settled the same day as (b), C-312.

**Raised by a private space in the web's first run (2027-01-01): I-143**,
under "First run and From another app" at the end; settled the same day as
(b), C-315.

**Raised by the badge beside your name on the web (2027-01-01): I-144**,
under "You" at the end.

**Raised by the web's pages under You going back to where they were opened
(2027-01-01): I-145**, under "Pages under You" at the end.

**Raised by the web's Support card, priced sheet and supporter badge
(2027-01-01): I-146**, under "Support the app" at the end.

**Raised by the web's Search and commands (2027-01-01): I-147**, under
"Search and the keyboard" at the end.

**Raised by the web's D-50 (2027-01-01): I-148**, under "The private space"
at the end.

**Raised by the web's Trends and Insights (2027-01-01): I-149**, under
"Trends and Insights" at the end.

**Raised by the web's consistency pass (2027-01-01): I-150**, under "The
consistency pass" at the end.

**Raised by the web's This year in a goal's Counts (2027-01-01): I-151**,
under "A yearly goal" at the end.

**Raised by the web's Home with trackers and none to log day by day
(2027-01-01): I-152**, under "Home with none to log by hand" at the end.

**Raised by the web's first run asking who can see a check-in
(2027-01-01): I-153**, under "First run's check-ins" at the end.

**Raised by a card leaving the web's feed (2027-01-01): I-154**, under "A
card that leaves the feed" at the end.

**Raised by the web's how precise (2027-01-01): I-155**, under "How precise
a measured tracker is" at the end.

**Raised by full access without paying (2027-01-01): I-156**, under "People
with full access" at the end.

**Raised by the web's Friends and Bluesky follows (2027-01-01): I-157**,
under "Friends and Bluesky follows" at the end.

**Raised by the web's challenges of nearly any kind (2027-01-01): I-158**,
under "Challenges of nearly any kind" at the end.

**Raised by the web's tiles (2027-01-01): I-159**, under "How a tile is
drawn" at the end.

**Raised by the web's consistency pass's Low findings (2027-01-01):
I-160**, under "The consistency pass's Low findings" at the end.

**Raised by the web's feedback board (2027-01-01): I-161**, under
"Feedback" at the end.

**Raised by the web's sheet of what a friend logged (2027-01-01): I-162**,
under "What a friend logged, as a sheet" at the end.

**Raised by the web's 12-hour times (2027-01-01): I-163**, under "Times of
day" at the end.

**Raised by the web's You as your profile (2027-01-01): I-166**, under "You is
your profile" at the end.

**Raised by the web's Friends opening on All (2027-01-02): I-167**, under
"Friends opens on All" at the end.

**Raised by the web's New artists and New albums (2027-01-01): I-200**,
under "New artists and New albums" at the end.

**Raised by a group's members on the web (2027-01-02): I-169**, under "A
group's members" at the end.

**Copy, identity, accounts**

- **I-1 (D-8) The not-encrypted sentence. SETTLED (D-8 decided 2026-10-20):**
  `SpaceCopy.notEncrypted` is "A space limits who can ask for the data. It
  isn’t encrypted: the server that hosts your account, and any app you sign
  in to, can still read it." (byte for byte `src/constants/spaces.js`, curly
  apostrophe), one constant every surface reads. Touches 01, 10, 11, 12, 13,
  20 §8, 25.
- **I-2 (D-14) App name. SETTLED (D-14 decided 2026-12-27): Ethogram, at
  ethogram.app.** The web names the app in one file, `src/constants/app.js`
  (`APP_NAME`, `APP_SHORT_NAME`, `APP_TAGLINE`, `APP_DESCRIPTION`), and the
  port mirrors it in one enum, `AppInfo` (01, `Model/AppInfo.swift`): every
  string that names the app, the share text and the link cards read
  `AppInfo.name`, so they match the web byte for byte. `CFBundleDisplayName`,
  the label under the icon and what Siri phrases say
  (`\(.applicationName)`), is `$(TRACKER_DISPLAY_NAME)`, the same name. All
  four places say it: `app.js`, the backend's `client_name`
  (`backend/lib/config.js`, the name an account's host may show at sign-in),
  `AppInfo.swift` and `TRACKER_DISPLAY_NAME`. **Apple's identities
  follow it** (the owner, the same day): the bundle ids, the App Group, the URL
  scheme and the product ids are `app.ethogram…`, and can't change once a build
  is uploaded.
  Touches 01, 06, 10, 11, 13, 21 §16.4, 23.
- **I-3 (D-22) Signed-out visitors on a shared link. SETTLED for the web
  (D-22 decided 2026-10-20: read-only public pages, built in P6.19); the port
  follows it.** Signed out, a profile and its tabs, a tracker and its
  history, a challenge and a check-in render read only under the `PublicBar`
  (Sign in, Create an account), with nothing that writes: the store refuses
  every mutation with no account (02, `noAccount`) and each screen drops its
  controls on `\.isSignedOut` (11). Everything else shows the sign-in, which
  returns to the page. On iOS a signed-out visitor reaches these pages only
  through a link the app receives, so they matter once universal links exist
  (I-7); they are built after the signed-in screens (README A5.16). If the
  owner would rather iOS stay sign-in-first, drop A5.16: nothing else depends
  on it. Touches 02, 06, 11, 12, 13.
- **I-4 (D-23) What referral rewards promise. SETTLED (D-23 decided
  2026-10-20): only what exists** (referral XP, the recruiter, evangelist and
  ambassador badges, the tier name); no scheme or perk rungs until something
  real is behind them. Touches 03, 06, 13.
- **I-5 Reminder copy on iOS.** Options for the privacy sentence: 11's
  "Reminders are set on this device. Their times stay here." or the web's
  server sentence; for the notification: the web push copy (title "Time for
  your {name} check-in", empty body) or 11's ("{Evening check-in}" + hero
  words). **Default: 11's privacy sentence; title from
  `Reminders.notificationTitle` (web parity); empty body; actions Start and
  Later.** Touches 03, 04, 11.
- **I-6 Supporting the app on iOS. DECIDED 2026-10-20 (owner): people
  subscribe in the app through Apple's system, StoreKit
  (`24-supporters-storekit.md`).** Two auto-renewable plans in the
  `Supporter` group (monthly, yearly; level 1; Family Sharing off; Billing
  Grace Period 16 days; no offers or trials) feed `trackerapp_supporters`,
  now a public view over private entitlements (the union of Stripe, App Store
  and Patreon), through App Store Server Notifications V2 and a verify
  endpoint; a purchase is tied to the DID by an app account token the backend
  issues behind the BFF session. Supporters get the badge, and since D-43 no free
  limits (C-304). No Stripe,
  Patreon or web link on iOS (C-91); existing Stripe and Patreon supporters
  see a read-only line and are never offered a second payment (C-90). Until
  N6.5, the build behaves as the old default (status read-only, C-93). Still
  open: I-47 to I-49. Touches 03, 13, 24.
- **I-7 Production web origin and universal links.** Options: name the origin
  and claim `/s`, `/profile/*`, `/challenge/*`, `/space/*` with an AASA file plus
  `applinks:` (links open the app), or links always open Safari. **Default:
  origin from `TRACKER_WEB_APP_URL`; no `applinks:` until the origin and
  AASA exist; `?ref=` capture works for any link the app does receive.**
  The https OAuth callback needs an associated domain before this does
  (`webcredentials:<host>`, I-61, I-100); when `applinks:` comes, its AASA
  never lists the callback's path: a callback on the web app's own host is
  safe only while that path is never `applinks` and the page there never
  takes `?session=` without the nonce (backend O1, 03 §2.5).
  Touches 03, 06, 11, 13, 23.
- **I-8 Sign-out scope.** `/oauth/logout` ends every session of the DID, web
  included. Options: keep; add a this-device-only logout. **Default: keep.**
  Touches 03, 13.
- **I-9 BFF session lifetime.** Tokens expire 30 days after creation and never
  renew. Options: keep; sliding expiry; a renew endpoint. **Default: keep; the
  existing `SignInPrompt` handles expiry.** Touches 03, 11.
- **I-10 Callback hardening.** Options: `?session=&did=` in the native
  redirect, the https callback or the scheme (ASWebAuthenticationSession
  hands it only to the app); a one-time `code` exchanged at `POST
  /oauth/native/exchange`. **Default: `?session=` for v1; the exchange is a
  later backend change.** S0.5 (2026-12-16) built the native redirect
  without it: the exchange is not built (03 §2.5). Since P6.19 the web takes
  a returned session only with a one-time `?signin=` nonce the browser wrote
  before it left (`oauth-client-backend.js#claimPendingSignIn`), because a
  shared link carrying `?session=&did=` used to sign its visitor into that
  account. The port needs no nonce for the same protection: it registers no
  URL type (C-15), so only the `ASWebAuthenticationSession` that started the
  sign-in receives the callback, and every other URL the app receives (a
  universal link, a user activity) has `session`, `did`, `signin` and
  `error` stripped unread (03 §2.5, C-96). The backend lists each native
  redirect with no query (`nativeRedirectKind` matches the exact string),
  so a nonce could not ride it without a backend change. What neither covers is the token in a redirect log, which
  is what the `code` exchange is for. Touches 03.
- **I-11 Custom AppView and PLC overrides in iOS Settings.** Options: expose;
  keep them KV-only. **Default: not exposed (keys honoured for debugging).**
  Touches 03, 13.
- **I-60 Write access to another app's records on iOS. SETTLED (#176, P10,
  D-31: the web gave the API a caller):** (#166.) The web's book and film
  sheets ask for write access to every collection their library writes
  (`useLibrarySheet`'s `useWriteAccess(lib.collections)`: Bookhive's
  `buzz.bookhive.book`; Popfeed's diary, review, list item and list
  together), so the port follows the web, option (b) for Books and Films:
  14's sheets call `AuthSession.requestAccess(_:)` and `hasWriteAccess`
  with that list, as C-132 shapes them, and stay open on the outcome (14
  §2.11, §3.10, §9.4). No other screen asks (a From another app tracker
  only reads, on the base grant). (The other options were (a) the API and
  its tests with no caller, the earlier default, and (c) leaving it out.)
  S0.5's native return already covers `step-up.js`, so nothing more is
  asked of the backend. Touches 03, 12, 14.
- **I-61 The https callback's address.** S0.5 built a claimed https address
  (`NATIVE_HTTPS_REDIRECTS`) as the one to use (C-135); its host and path,
  its `apple-app-site-association` file and the Team ID are the owner's.
  Options: (a) a path on the web app's own host, e.g.
  `https://<frontend>/oauth/native`, safe only while the path is never an
  `applinks` path and the web page there never takes `?session=` without
  its nonce (03 §2.5); (b) another host the app claims
  (`https://login.example/oauth/native` in `check-native-auth.mjs`), where
  nothing else is a redirect. Either needs a check on a Mac (S0.6) that an
  `.https` callback needs the `webcredentials:` service, which the
  backend's notes take from Apple's error text, not its docs. **Default:
  (a), under those two conditions; until it is set, every build uses the
  scheme fallback `app.ethogram://oauth/callback` with its forced
  consent page (C-15). The release xcconfig then sets
  `TrackerOAuthCallbackURL` to the address, character for character the
  backend's entry.** The one-time code exchange stays I-10's. Touches 03,
  23.
- **I-74 How iOS shows the legal pages** (refines I-48). Options: (a) the
  web pages (`/privacy`, `/terms`, `/contact`) in an in-app Safari sheet;
  (b) a native rendering of `legal.js` ported as TrackerKit data (works
  offline, but needs an App Store release for every policy change and its
  own iOS-true text); (c) the Safari app (leaves the app). **Default: (a),
  as C-194 builds it (`openLegal`).** Either way, before submission the web
  policy must say what the iOS app keeps and where (the HealthKit opt-in,
  local reminders rather than push, the session in the Keychain, App Store
  purchases, and the accounts this iPhone has signed in with: the same
  public fields in the app's storage, a Keychain token per account, until
  one is forgotten in Accounts), with `POLICY_DATE` moved on (I-48).
  Touches 11, 13, 24, 25.
- **I-75 Which Terms of use iOS links** (refines I-48's terms half). The web
  has its own `/terms` (#168), written for Stripe supporters; S0.7's
  `legal.js` adds App Store support, cancelling in the Apple Account's
  subscription settings, and Apple's refunds under its own terms. Options:
  (a) Apple's standard EULA, `TRACKER_TERMS_URL`'s default; (b)
  `{webAppURL}/terms` once that text is live on the web, set through
  `TRACKER_TERMS_URL`, with App Store Connect's License Agreement to match.
  **Default: (a) until the owner sets `TRACKER_TERMS_URL`.** Touches 11,
  13, 24.
- **I-79 An account change over a tracker's settings with unsaved changes.
  SETTLED (C-197: 11 and 03 took its default (b), 2026-12-17):** on iOS the
  settings page stays alive in its tab while the Accounts sheet (from You
  or Settings) switches, adds or signs out, and the change empties every
  tab's path, so the draft would go unasked; the web never has the page
  open behind its Accounts row, and its `beforeunload` asks before any
  reload over unsaved changes. Before 03's switch or sign-out runs, 11 asks
  each tab's top screen `canLeave()`; a settings page with unsaved changes
  selects its tab and runs its leave question: `Keep editing` stops the
  change, `Discard` or a Save lets it go on. (The other option was (a), the
  change drops the draft unasked.) It is the one case: 11's check-in setup
  asks on a tab switch (11 §7.1), and signing another account out or
  forgetting it leaves nothing you're in and asks nothing (web
  `signOutOther`). Touches 03, 11, 12.
- **I-100 The callback's associated domain in the project** (follows I-61;
  23 §6.9). Options: (a) the callback on the web app's own host:
  `webcredentials:$(TRACKER_WEB_HOST)` (§1.4 already has the setting), its
  `apple-app-site-association` file served by the web project; (b) another
  host: a new `TRACKER_OAUTH_CALLBACK_HOST` setting and `webcredentials:` on
  it, its file there. Either way the entitlement is added only once S0.6's
  Mac check confirms the service, and `TRACKER_OAUTH_CALLBACK_URL` in the
  release xcconfig is the https address, character for character the
  backend's entry; when I-7 adds `applinks:`, its file lists only I-7's
  paths, never the callback's. **Default: (a), with I-61's default; until
  S0.6 confirms the service and this is answered, §2's "Associated
  domains" row stays none.** Touches 00 §1.3, §1.4, §2; 03, 23.

**Supporters** (raised by 24, after I-6's decision)

- **I-47 Plan B if App Review rejects the badge-only subscription under
  3.1.2(a).** Options: a non-renewing `Supporter for a year`
  (`app.ethogram.supporter.oneyear`, the badge for 365 days, stacking);
  consumable tips with no badge; argue the case with App Review only.
  **Default: submit the auto-renewable pair; keep the non-renewing product
  configured but unsubmitted, and switch to it if rejected (24 §3.4).**
  Touches 24.
- **I-48 Terms of use and Privacy policy.** Options: Apple's standard EULA
  and a privacy policy page on the web app's origin; the owner's own terms.
  One policy at one URL also carries 25 §10.5's Apple Health section and 24
  §9.5's supporter lines. **Default: Apple's standard EULA
  (`TRACKER_TERMS_URL`'s default); a privacy policy page the owner
  publishes, at `{TRACKER_WEB_APP_URL}/privacy` once it exists; the Release
  build fails until `TRACKER_PRIVACY_POLICY_URL` is set (§1.3 edit 8).**
  The page exists on the web since `ddecb23` (`/privacy`, from
  `src/constants/legal.js`; `POLICY_DATE` December 17, 2026 at `7ad3c23`,
  as since #174), with S0.7's App Store supporter lines and #176's Books
  and films lines (the books and films kept as Bookhive and Popfeed
  records, public whatever the tracker's setting; the words typed into
  Bookhive's or Wikidata's search and the covers' hosts; the terms' Other
  services naming Bookhive and Popfeed), waiting for the owner's review;
  the question stays open. Before submission it must also carry 25 §10.5's Apple Health
  section (in `src/constants/legal.js` since 27 December 2026, live with the
  web's next release) and the accounts this iPhone has
  signed in with (the same public fields in the app's storage, a Keychain
  token per account, kept until forgotten in Accounts; I-74). For that
  review: the policy said the random ID is given "when you open its
  support options", while 24 §6.7 also asks for it when StoreKit reports a
  subscription; PR #174's review widened it to "when you open its support
  options, or when it finds an App Store subscription on your device". I-74 (how iOS shows the pages) and I-75 (which Terms iOS
  links) refine it, both defaults agreeing with this one. Touches 11, 13,
  14, 24, 25.
- **I-49 A US-only Patreon or web link.** 3.1.1(a) and 3.1.3 allow outside
  purchase links on the US storefront without an entitlement; the commission
  on them is unclear **[unverified]**. **Default: no link anywhere in v1
  (C-91).** Touches 24.

**Apple Health**

- **I-12 Publishing Health-derived values. DECIDED 2026-10-20 (owner): a
  clear opt-in flow, so people understand what is happening
  (`25-health-opt-in.md`).** Figures from Apple Health stay on the device by
  default. A tracker's figures are copied into the account only after the
  per-tracker, per-device confirmation (25 §4.4), kept as a receipt and
  enforced by `HealthGate` before every publish (C-84); copied entries are
  written Off your profile; copying earlier days is opt-in. Sensitive types
  (25 §2.3) are read-only, never copied and never saved, and their link stays
  on the device (C-83). Stopping keeps data unless the person deletes it,
  with counts. The Apple Health screen lists every link and points to
  Settings for the permission. `FeatureFlags.healthCopying` is the App Review
  fallback. The label declares Health and Fitness (25 §10.4, C-80). This
  replaces the old default (20 §8.2's sentence, sensitive types into a
  personal space, "not collected" until a tracker publishes). Two
  confirmations wait on the owner, each with a default: the privacy label
  also declares User ID, Name, Photos or Videos and Other User Content from
  the first release (**default: declare them**, ideally confirmed with
  counsel); and if App Review objects to copying under the third-party rule,
  ship with `FeatureFlags.healthCopying = false` (**default: submit with
  copying on and 25 §10.3's notes**). A third waits with them: whether 14's
  catalogue searches (a book's or film's title typed here and sent from the
  device to Bookhive's or Wikidata's search, P10) count as Search History
  on the label and in the app's privacy manifest (**default: declare
  Search History with the other four, not linked to the person: the app
  sends the words with no account**). Follow-ups: I-42 to I-46. Touches
  01, 02, 05, 06, 10, 11, 12, 13, 14, 20, 21, 24, 25.
- **I-13 Where the Health link lives.** Options: the off-lexicon `health` key
  on the tracker record (reveals "fed from Apple Health"; the web would need a
  change to show the tracker read-only); a new optional `#healthLink` lexicon
  def; device-local only (the web keeps manual logging open). **Default: the
  off-lexicon `health` key (C-8) for everyday types (+ `publishFrom`),
  config only, no lexicon edit yet; device-local only for sensitive types
  (25 §9.3); the web change to honour it is a follow-up.** Touches 01, 02,
  05, 12, 20, 25.
- **I-14 An optional `updatedAt` on entries.** Options: add it (deterministic
  Health sync versions across devices); keep wall-clock versions (clock-skew
  risk). **Default: no lexicon change; wall-clock versions plus the
  device-local content-hash map.** Touches 01, 20.
- **I-15 A sample deleted in Apple Health for a `write` mirror.** Options: keep
  the tracker entry (tombstone the sample); delete the entry too. **Default:
  keep the entry.** 25 §4.3 keeps the same rule when a link stops: copied
  entries and saved samples stay unless the person picks *Delete them* or
  ticks *Also remove*. Touches 20, 25.
- **I-16 Health-read trackers in check-ins, and the type mapping.** Options:
  never asked (like connected trackers) or asked; the 20 §9 mapping table as
  proposed or trimmed. **Default: never asked (`logsItself`); 20 §9 table as
  proposed, without the R-only Apple-computed ring metrics for writing, and
  with the sensitive rows direction R only (C-94).** 11 §14's `From Health`
  check-in pick is dropped (25 §7). Touches 11, 12, 20.
- **I-42 Which Apple Health types are sensitive** (read-only, figures never
  leave the device, never copied or saved). Options: 25 §2.3's tiers
  (reproductive health, state of mind, heart and blood-pressure readings,
  alcohol, and anything not on the everyday list); only I-12's and 20 §8's
  lists (reproductive health, medications, sexual activity, state of mind,
  assessments); move heart, blood pressure or alcohol to everyday; or let
  sensitive figures be copied into a personal space only (I-12's earlier
  default, where Spaces work, with `notEncrypted` beside it). **Default: 25
  §2.3, device only, no space.** Touches 20, 25.
- **I-43 XP for copied Health figures.** Copied entries are `auto` entries,
  which score XP like connection entries in `utils/leveling.js` and
  `trackerapp_levels`; device-only figures score nothing. Options: keep
  parity; exclude Health-derived entries in both (a SQL and JS change).
  **Default: keep parity, and never mention XP, levels or badges where
  consent is asked.** Touches 04, 25.
- **I-44 Copied figures always Off your profile.** Options: write copied
  entries `unlisted` whatever the tracker's visibility; follow the tracker's
  visibility. **Default: always `unlisted`** (a Public Health tracker's
  profile tile then shows no figures). Touches 20, 25.
- **I-45 Saving state of mind to Apple Health.** Options: never in v1; allow
  a mood rating logged here to be saved as `HKStateOfMind`, knowing the
  rating is first a record in the account. **Default: never in v1.**
  Touches 20, 25.
- **I-46 A sensitive tracker's public shape.** Its link and figures stay on
  the device, but its record (name, unit, choice words, columns) is public
  data unless it is in a space, and 20 §9's shapes can name what it is.
  Options: 25 §3.2's default (no seeded name, one note, and who can see it
  picked by its owner, D-35); offer sensitive presets only as A private space where Spaces
  work; generic shapes (no words or columns in the record, the device
  supplying them). **Default: 25 §3.2's.** Touches 12, 20, 25.
- **I-81 Heart rate from Apple Health on workout rows.** 25 treats heart
  rate as sensitive (device only, never saved), while a workout's `hr` column
  is as its owner picked (D-35; I-78). Options: (a) Health heart rate
  never leaves the device, whatever the column's visibility, and shows on
  this device through the overlay; (b) it goes only into the row's part
  when the column is A private space (the option I-42 lists for sensitive
  types); (c) it follows the column's visibility, as a file import does.
  **Default: (a): a copy is built from `HealthWorkouts.copySummary`, which
  removes `hr` and `hrMax`, and the overlay's heart rate is display only
  (C-231).** A heart rate typed by hand into a copied row is the person's
  input and is stored as the column says. Touches 09, 20, 25.
- **I-82 Visibility of a copied workout.** Options: (a) `"unlisted"`, as
  every Health copy (I-44); (b) the tracker's, as
  `docs/design/companion-app.md` and the web's file import write it.
  **Default: (a).** Touches 20, 25.
- **I-83 A workout tracker linked to Health, in check-ins and by hand.**
  Options: (a) it stays loggable by hand and is asked in check-ins; only a
  copied, stored row answers that day's card (D-19's `importedRowsOn`), and
  a hand answer pairs with the Health run by the 2 % rule; (b) I-16's rule,
  never asked and hand logs refused. **Default: (a)** (C-214: a workout's
  Health link never makes `Connections.logsItself` true), since rows are
  events and a run without a watch is still a run. Touches 05, 11, 20, 25.
- **I-84 Other Health activity types** (elliptical, wheelchair, strength,
  HIIT and the rest). Options: (a) ignored in v1; (b) "place or skip" per
  type in the link's settings, as `docs/design/companion-app.md` has it.
  **Default: (a).** Touches 20.
- **I-85 A workout deleted in Apple Health after it was copied.**
  `HKDeletedObject` can't name its row (C-208). Options: (a) the row stays
  (it may carry a note or photos, and the tracker's page deletes it); (b)
  the row is deleted too, which needs a device-local uuid → rkey map.
  **Default: (a).** Touches 20.
- **I-86 A Public route from Apple Health.** Options: (a) it follows the
  tracker's routes setting, with the copy's consent words naming the route
  when routes are Public; (b) a route read from Health is only ever kept in
  A private space. **Default: (a)**, since the trim is the file import's
  and the person chose Public in the routes setting (App Review 5.1.3:
  disclosure with express permission); Health adds no routes toggle of its
  own (25 §2.6). Touches 20, 25.
- **I-101 What a copy consent covers on a workout tracker** (25 §2.6). A
  Health link copies every later workout unattended, while the person can
  turn a column on, make a private column public or turn routes on long
  after agreeing. Options: (a) the receipt records the copy scope, and a
  setting that would put more into the account holds copying on that
  device (`widened`) until the person agrees again; (b) re-ask only when
  routes change; (c) no binding: the column and routes settings carry their
  own words, so saving them is the consent. **Default: (a) (C-230, C-233)**,
  since App Review 5.1.2(i) asks for permission before each new kind of
  sharing. Touches 12, 25.
- **I-102 Where a workout tracker links to Apple Health.** Options: (a) the
  six per-sport presets in New tracker's *From Apple Health*, and the Apple
  Health section of any workout tracker; (b) the section only, after New
  tracker's *A workout*. **Default: (a).** Touches 12, 25.
- **I-103 A linked workout tracker's sport.** Options: (a) locked while it
  fills in from Apple Health (`Fixed while it fills in from Apple
  Health.`, 05's `HealthFormLocks.sport`), since a new sport would read
  other workouts and could meet another tracker's reader (C-232); (b)
  editable, re-pointing what it reads and which tracker is the reader.
  **Default: (a).** Its columns and routes stay editable either way.
  Touches 05, 12, 25.
- **I-104 Metric tiles show copied figures to visitors** (25 §2.2, §7).
  Since web P8.2 a tracker's page shows its metrics to anyone, signed in or
  out, worked out from all its entries, Off your profile ones included
  (`RemoteTracker.jsx` over `useRemoteEntries`), and a workout tracker
  starts with metrics. Options: (a) accept it and say so in the copy
  confirmation (`Anyone who opens {Water} sees the metrics worked out from
  them.`) and the privacy page; (b) a web change so a visitor's tiles read
  only `visibility: public` entries (it would also hide Off your profile
  entries logged by hand); (c) copy a workout tracker's figures only into a
  private space. **Default: (a).** Touches 25 (08 and 12 under (b)).
- **I-105 How far back a workout tracker shows and copies. Decided 2026-12-26
  (owner): (b), and a list of past workouts to tick; `26-health-history.md`**
  (C-276, C-277). The options were: (a)
  from the day it was linked on this device (20 §7.6 plan step 3), the copy
  confirmation's box copying only those; (b) a history choice when linking
  (`From today`, `The last 12 months`, `Everything Apple Health shares`),
  kept per device as the window's start (a new `HealthDeviceEntry` field
  and a change to 20's step 3), with copying history in the foreground.
  Touches 20, 25, 26.
- **I-106 Precise Location on the privacy label** once a build can write
  a workout's route: Import from a file (12 §7.13, README A5.8), which ships
  first, or copying from Apple Health (25 §2.2). As built it is
  declared (25 §10.4). A public route reaches the AppView
  (`sql/026_routes.sql` keeps the polyline), its points at five decimal
  places. Options: (a) declare it: Data Linked to You, App Functionality,
  not used for tracking; (b) not declared, reading a five-decimal polyline
  as less than precise. **Default: (a)**, with one more entry in
  `PrivacyInfo.xcprivacy`, `NSPrivacyCollectedDataTypePreciseLocation`. Touches 25.
- **I-107 Signing another account out from Accounts when it uses Apple
  Health here** (P9.1). Options: (a) as the web: one press, no question;
  that account's device entries (`syncHere`, receipts, sensitive links) are
  forgotten on this iPhone, its record links stay, so signing back in
  offers `Use Apple Health on this iPhone` and copying asks again; (b) a
  confirm when `hasLinks(did:)` is true, with 25 §7's Health line naming
  the account. **Default: (a)**: nothing leaves the device and nothing is
  published, and the web forgets that account's check-in times the same
  way. 11 §11.3 says so, and Sign out of another adds no Health line
  (C-236). Touches 11, 25.
- **I-108 Stop everything's toast with several accounts** (P9.1, 25 §6).
  Stop everything stops only the active account's trackers and keeps the
  observers other accounts here need, so `Nothing uses Apple Health now.`
  is false while another account here still links. Options: (a) `None of
  your trackers use Apple Health now.` in every case; (b) the old words
  when no account here links any more (the observers stopped), else (a)'s.
  **Default: (a)**, one string, true either way; 25 §6 applies it. Touches
  25.

**Apple Intelligence**

- **I-17 Which Foundation Models features ship in v1, and where. SETTLED
  (2027-01-01): C-316.** The owner asked for logging in words and the weekly
  reflection; both are built beside Shape it and Suggest a question. Note
  starters, chart readings, alt text and journal tags stay for later.
  Candidates:
  Log in words (Home row, Trackers search, inside the check-in), New tracker
  idea shaping, a suggested check-in question, challenge and group name
  suggestions, a week summary on a tracker's page, alt text. Languages:
  English prompts only, features shown only where `supportsLocale` is true.
  **Default: ship none that needs an artboard (Log in words waits for one);
  ship only opt-in suggestions the person taps (idea shaping in New tracker
  and first run, the check-in question suggestion), English only, hidden when
  the model is unavailable; never auto-write a record.** Touches 11, 12, 13, 22.
- **I-18 The AI disclosure line. SETTLED on its default (C-316), with the
  week's own words.** Options: exact words; once per surface or
  once per session. **Default: once per surface, words per 22 §14, pending
  approval.** Touches 22.
- **I-19 Private Cloud Compute and Image Playground.** **Default: neither in v1
  (both need a network and send content off the device; Image Playground runs
  on PCC in iOS 27).** Touches 22, 13.
- **I-20 Weekly reflection "Keep as a note", and journal tags. SETTLED on its
  default (C-316): on the device alone, and no tags.** Options: device
  only; keep as a public (or space) list entry; tags wanted or not. **Default:
  reflection is device-only; no journal tags.** Touches 22, 12.
- **I-94 A shaped idea's unit.** Options: (a) free text, with New tracker's
  `Measure as …` offer (05 `TrackerForm.setMeasure`); first run keeps it
  free, measurable from the tracker's settings until the first entry; (b)
  when 07 `Units.recogniseUnit` names a dimension, `IdeaSpec` writes
  `measures:` and converts the goal's figures to the base unit in code, in
  first run and New tracker alike. **Default: (a) (C-225): the web never
  measures a typed unit silently.** Touches 05, 07, 22.
- **I-95 A workout from a sentence.** Options: (a) not in v1: `Kind` has no
  workout case, the web's typed idea search leaves the workout templates
  out (`onboardingPresets.js#SEARCH_PRESETS`), and A workout is chosen on
  New tracker's step 1 with its sport; (b) a `workout(sport)` kind that
  opens New tracker through 05 `TrackerForm.pickSport` instead of spec
  text. **Default: (a) (C-225).** Touches 05, 22.
- **I-96 Another unit said for a free-text tracker** (Log in words). **SETTLED
  on its default, (a) (C-316).** Options: (a) the row reads `Check the unit: you said mugs, Coffee
  counts cups.` with its switch off, as the MCP's `log` refuses; (b) when
  both words are units 07 knows in one dimension (a free `km` tracker,
  "miles" said), convert through 07 anyway. **Default: (a): D-24 converts
  only a measured tracker; the old design converted through
  `Measurement`.** Touches 22.

**App Intents and Siri**

- **I-21 Space trackers in Siri and Spotlight.** Options: index and expose them
  like any tracker; keep them out (`hideInSpotlight`, excluded from suggested
  entities). **Default: expose (voice logging works); copy never says
  encrypted.** Touches 21, 06.
- **I-22 Widget and Live Activity content for space trackers.** Options: show
  like any tracker; show a neutral label; omit. **Default: follows I-21 (shown
  like any tracker; the lock screen is the owner's device).** Touches 21, 11, 13.
- **I-23 List trackers as `.notes` schema entities.** **Default: no; App
  Shortcut only.** Touches 21.
- **I-24 The public-record sentence for voice.** Options: once in each
  Shortcuts action description; also spoken. **Default: once in the action
  description, never spoken.** Touches 21.
- **I-87 A unit in a spoken log.** Options: (a) optional; with none the
  figure is read in the unit the reader reads (the web's log sheet, which
  types in `figureUnit` with no picker); one 19-case `IntentUnit` enum for
  every dimension, a wrong one refused in `perform()`; (b) required on a
  measured tracker, as the MCP's `log` requires it; (c) as (a), but the
  unit parameter's options come from a `DynamicOptionsProvider` over the
  chosen tracker's dimension (a tighter picker; whether Siri resolves a
  dynamic option in one utterance is unverified). **Default: (a).**
  Touches 07, 21.
- **I-88 New Siri and Shortcuts copy for Phase 8** (the web has no
  intents): `{Tracker} takes kilometres, miles, metres or yards.`,
  `{Tracker} counts glasses and doesn’t convert units.` / `{Tracker} has no
  unit and doesn’t convert units.`, `{Column} is kept in your private
  space, which isn’t available here.` (08's `PRIVATE_LOCK_WORDS.unavailable`
  with the column named), `{Tracker} doesn’t keep {column}.` (the column's
  label lower-cased: `Swimming doesn’t keep elevation gain.`), `Say a
  distance or a time to log.`, `Open the app to log this.`, `Logged
  {figure} to {Tracker}.` (unchanged shape, now in the unit said), `Logged
  the {noun} to {Tracker}: {line}.`, the action `Log a Workout` and its
  description. **Default: as written.** Touches 21.
- **I-89 A private column's value where the personal space can't take it.**
  Options: (a) refuse the whole request before any write, naming the
  column, as the MCP's `log_row` does; (b) write the row without it and say
  so in the dialog (the store's `addRow` writes the rest and toasts
  `{Column} wasn’t saved: it’s kept in your private space, which isn’t
  available here.`, 02's port of `trackerStore.js#unsavedPrivateWords`).
  **Default: (a): a voice user can't see a lock, and nothing half-written
  needs undoing.** Touches 02, 08, 21.
- **I-90 A workout's App Shortcut.** Options: (a) none in v1: `Log a
  Workout` is a Shortcuts action, which a person's own shortcut can give
  Siri; (b) take the 10th App Shortcut ("Log \(\.$tracker) in …", one per
  workout tracker). **Default: (a): the 10th slot is contested (13
  proposes three; 21 picks, C-67), and the action works without it.**
  Touches 13, 21.
- **I-91 Areas in Spotlight.** Options: (a) no: only trackers are indexed,
  as the web's search covers trackers only; (b) index areas too, with an
  `OpenAreaIntent` (`.system.open`) to the area's page. **Default: (a).**
  `FolderQuery` still lists areas for the Focus filter and the Today
  widget (C-221). Touches 21.
- **I-92 Metrics on glance surfaces or in Siri.** Options: (a) none: the
  web's Home, check-ins, challenges and auto-share read only the main goal
  (D-26); (b) a metric as a widget figure, or a "What's my weekly distance"
  intent. **Default: (a).** Touches 21.
- **I-93 Siri's words for another account's tracker** (P9.1). New copy:
  `That’s in another account on this device. Switch to it in the app
  first.` (`IntentFailure.otherAccount`, for an id of another account on
  this device; it names no account, since it can speak on the Lock Screen;
  C-222). **Default: as written.** Touches 21.

**Native look and layout**

- **I-25 Tab bar and Liquid Glass.** Options: the native iOS 26/27 glass tab
  bar, toolbars and partial-detent sheets with flat Concept D content; redraw
  the 60×30 pill and force a flat look. **Default: native chrome, flat
  content.** Touches 10, 11, 23.
- **I-26 iPad portrait as the sidebar layout.** Options: regular width =
  sidebar (overrides spec §4's 1000px); width-based. **Default: regular width =
  sidebar.** Touches 10, 11, 12, 13.
- **I-27 Icons.** Options: custom tracker glyphs (template assets from
  `icons.jsx`) + SF Symbols for UI glyphs; all custom. **Default: the
  former.** Touches 10.
- **I-28 Number display.** Options: the web's mix exactly (locale grouping
  through `formatNum`, fixed "." from `toFixed` paths); locale decimals
  everywhere. Plus the `fmtShort` bug in "." grouping locales (de-DE: 1000 →
  "1"). **Default: the web's mix, typed input accepts "," and "."; fix the
  `fmtShort` strip to act only after the locale's decimal separator (record
  the deviation and port the fix to the web).** Touches 04, 05, 10. **Since
  26 December 2026 both apps print the reader's signs everywhere (C-274).**
  What is left to ask is the digits: in a region with its own, whole numbers
  and figures are in those and clocks in 0 to 9; every figure in 0 to 9 with
  the region's comma and point would be one set, and changes what those
  readers have always seen (web-faults.md §1).
- **I-29 Dates, times and English-only words.** Options: web parity (device
  locale where the JS passes `undefined`; English-only tables and hard-coded
  24-hour English on cards stay); localize clock times on cards and
  notifications (13 Q4); pin en-GB ordering for artboard parity. **Default: web
  parity; copy stays English; tests pin locales.** Touches 04, 05, 06, 11, 12, 13.
- **I-30 Accessibility gaps carried from the web.** Segmented's selected
  segment at 1.13–1.29:1; Ledger row-name targets at 37pt; Dynamic Type caps on
  the 96/84/76pt display numbers. Options: add a 2pt ink ring or underline /
  accept; 44pt rows / accept; caps at `.xxxLarge` with scale-down / uncapped.
  **Default: add the 2pt ink underline on the selected segment; 44pt Ledger
  rows; keep the caps.** Where the web stands at 71efad6 (10 §12): the
  Segmented contrast is still open there (spec §10.20, §10.25); the owner
  kept the web's ledger rows at 37px on 2026-10-20 because the ledger is a
  pointer-first desktop list (spec §10.12), which does not hold on a touch
  iPad, so the port's 44pt default stands; nothing was decided on Dynamic
  Type caps. Touches 10, 11.
- **I-31 Keyboard-shortcuts row on iPhone.** Options: hidden unless a hardware
  keyboard is attached; always shown. **Default: hidden on iPhone without a
  hardware keyboard; always shown on iPad.** Touches 11, 13.
- **I-63 Should the iOS app draw its own share card?** The web's `api/og.js`
  draws the card, a summary's route included (06 §2.21); the app only
  builds the `/api/og` and `/s` URLs, sending `route` and `color`. Options:
  (a) the web draws every card, the app only builds URLs (nothing to
  port); (b) the app renders a card image itself for the share sheet
  (06 §2.21's drawing ported to SwiftUI's `ImageRenderer`, a second
  implementation to keep in step). **Default: (a).** Touches 06.
- **I-66 Honour iOS's Measurement System setting?** iOS has a Measurement
  System setting (Metric, US, UK) apart from the Region; the web cannot see
  it and reads its region table (C-158). Options: (a) the region table
  only, the web's behaviour; (b) `Locale.measurementSystem`, `.us` →
  imperial, else metric (follows the setting, but Myanmar and the US
  territories then read differently from the web); (c) the setting when it
  differs from the region's default, else the table. **Default: (a).** The
  account's Units setting overrides all three either way. Touches 02, 07,
  13.
- **I-73 How the done check draws in** (10 §5.5). The web reveals the check
  left to right with a clip (`doneTick`, `--dur-step` 300ms ease-out); the
  port's check is the SF Symbol `checkmark`. Options: (a) a left-to-right
  mask over 300ms ease-out, matching the web frame for frame; (b) the
  system's `.symbolEffect(.drawOn)` on `checkmark` (its own timing;
  unverified on the iOS 27 SDK). Reduce Motion is an opacity fade of 120ms
  either way. **Default: (a).** Touches 10.

**Copy and behaviour carried from the build**

- **I-32 Artboard vs build copy** (D6 "Log a run" vs "Log {name}", "7 runs" vs
  "7 days", Arrange on the default board, D10's "Leave both off…" line).
  **Default: the build's words.** Partly settled: the owner chose `Log
  {name}` for the main action (2026-10-20, recorded in spec.md); the rest
  keep the default. Touches 12.
- **I-33 Straight vs curly apostrophes** in a few build strings. **Default: as
  the web ships them (tests compare text); normalise both apps together.**
  Touches 10, 11, 12, 13.
- **I-34 Proposed copy for p618 fixes. SETTLED: the web shipped its words
  in P6.18 (PR #158), and 05, 11, 12 and 13 now quote them.** Where the
  shipped words differ from the proposals (13's update log has each): the
  blocked-you message names "trackers, check-ins or replies"; the profile's
  More is `More for {person}: report, block, invite to a challenge or open on
  Bluesky`; the leaderboard failure is "The social feed didn’t answer just
  now. Your own level is below."; an older page that failed is the line
  `Couldn’t load older check-ins.` with `Try again`; the "Use it for all"
  toasts end in "now."; the worn badge is "The badge you wear is public. It
  shows beside your name wherever your level does."; the leave wording is a
  checkbox description, `It also counts for …`. The end-date hint and the XP
  note shipped as proposed. Touches 05, 11, 12, 13.
- **I-35 Profile field vocabulary. SETTLED by the web:** Edit profile now
  uses first run's words (P6.18), and 11 and 13 quote them. Touches 11, 13.
- **I-36 First-run "How your data works" disclosure and the DataLevels space
  card.** Options: keep as the web; drop the repeated disclosure; hide the space
  card where spaces are unsupported. **SETTLED by the web (P6.18): first
  run's repeated disclosure is gone, and the space card always shows, with
  "Spaces are new, so you may not be able to make one yet." The port does
  the same (11 §9, §10); the card is no longer hidden.** Touches 11.
- **I-37 The sum-goal rule. SETTLED (owner, 2026-10-20, recorded in
  `utils/trackerPageLog.js`):** the check-in amount card sets the day's total;
  the log sheet adds to the day for sum goals; both behind one TrackerKit
  function, as the web does (05 fact 4). Touches 04, 05, 11.
- **I-38 Friends strip vs Groups at a day's edge. SETTLED (26 December 2026, in
  both apps):** the strip and Home's card say Groups' own words, from `phaseOf`
  and `whenWords` (C-267). Touches 05, 06, 11, 13.
- **I-39 Agent instructions (SKILL.md export) in iOS v1.** The old default
  ("not in v1: no web screen uses it") no longer holds: the web's Settings
  has had Agent access since P6.18 (`screens/settings/AgentSheet.jsx`).
  **Default now: build it in v1, in Settings only, as 13 §12.11 specifies
  (copy the instructions, share `SKILL.md`; space trackers left out, 05
  §2.34).** Touches 05, 13.

**Raised by the 2026-11-22 update**

- **I-50 The launch screen's colour** (10 §12 Q11). The web's splash is the
  check-in ink because a manifest takes one colour. **Default: the page
  colour in each appearance (iOS can follow light and dark).** Touches 10, 23.
- **I-51 Two taglines on the web. SETTLED (25 December 2026):** a board's
  shared card ends on `APP_TAGLINE` (since 31 December 2026 "Track anything
  in your life, alone or with friends.") as every other surface does, in
  both apps. `shareBoard.js`'
  own line, "Track your habits and goals in the Atmosphere.", and 06's
  `ShareBoard.tagline` are gone. Touches 06.
- **I-52 Which fields a tap opens with focus.** The web is uneven (a board's
  name field takes focus, a folder's doesn't, the Trackers search has no
  marker). **Default: a field that a tap opens takes focus; a sheet's first
  field the web does not mark does not.** Touches 10, 12.
- **I-53 iOS-only signed-out words for Siri and Shortcuts.** "Open the app
  and sign in first." (21 §7, `IntentFailure.signedOut`). **Default: ship
  it, in the spirit of I-18 and I-24.** Touches 21.

**Lexicon and web-parity fixes (both apps, or keep)**

- **I-40 Lexicon amendments.** (a) Declare `#share` (with `trigger`) on the
  number, list and dataset lexicons, which the web already writes. (b) Game
  challenges: `isChallengeEligible(game)` is true but the challenge lexicons
  cannot carry a game. **Default: mirror the web, no lexicon edits; games stay
  out of new challenges.** Touches 01, 06, 12.
- **I-41 Parity quirks to fix in both apps or keep.** (a) The occurrence merge
  caps `entries` at 64 while the lexicon and store allow 128 (silent loss on a
  merged write). (b) `joinChallengeByClone` writes `done: false` on linked
  template milestones. (c) The descriptor folder's 3000-unit description cut
  exceeds the lexicon's 2000 bytes / 1000 graphemes. (d)
  `firstRun.checkinWrites` pushes `added: 0`. (e) Any composer post naming a
  tracker marks it shared, silencing its first-run preview. (f) The log
  sheet's session edit toasts "Saved the session" without checking the write.
  (g) The JS quirks of 06 Q9 (`dayAfter('2026-13-01')`, "a day", "of 1 steps",
  `asc` boards' 0 bars). **Default: keep parity for all. (a) is settled: the
  port capped `entries` at 128 in the merge, and the web does too since 25
  December 2026.** Touches 01, 02, 04, 05, 06, 11.
- **I-54 The challenge `#field`'s `unitOverride`** (extends I-40). The
  challenge lexicon's `#field` declares `unitOverride`, which no writer puts
  there (`challenge.js` strips a pin from a template). Options: (a) keep
  the declaration; (b) drop it from `challenge.json` (lexicon only, no
  behaviour change). **Default: (a), the web's.** I-40 (a), `share` on
  number, list and dataset, is still open at 2ac5180: Phase 8 did not
  declare it. Touches 01.
- **I-64 Editing a form challenge bound to a free-text column.** Since
  ddecb23 every reading of a dataset challenge whose goal names a free-text
  column or total shows that column (`Reach 5,000.5 kcal`), but the owner's
  edit (`challengeEdit.js#targetField`, `targetToStored`) still offers a
  whole count of rows (`{ count, 50005, rows, 1 }`) and truncates what is
  typed (12.5 stores 12) (06 §2.24, §6 item 12). Options: (a) port
  as the web does; (b) the web gives such a column the amount branch at
  its scale, as a measured one has, and the port follows. **Default: (a)
  until the web changes.** Touches 06, 13.
- **I-68 Can a challenge count an off-your-profile column?** The web counts
  it (08 `FieldPrivacy.challengeCountProblem`): its values are in the
  public record anyway, D-26 says only that a challenge can't count a
  private field, and the web's bench calls it "the owner’s open question".
  Options: (a) count it, as the web does; (b) refuse it as a private one is
  refused, with its own words. **Default: (a), the web's behaviour.**
  Touches 06, 08.
- **I-71 A workout figure that rounds to nothing.** `Workout.importFields`
  tests `> 0` on the real figure before rounding (09 §2.5), so a heart rate
  of 0.4 bpm stores `hr 0` and a distance of 0.0004 m stores `distance 0`,
  cells no hand-logged row would hold (a moving time of 0.4 s already
  drops: it rounds to 0). Options: (a) as the web; (b) leave out a cell
  that rounds to 0, elevation excepted (0 m is a real elevation).
  **Default: (a).** (b) would be a web change in `workout.js#importValue`
  and the same in Swift, since a file and a Health import on either
  platform must store the same integers. Touches 09, 20.
- **I-78 Heart rate's starting visibility in a new workout's columns**
  (`hr`, `hrMax`). **Answered by the owner on 2026-12-27 (D-35): none.** It
  was Public, as every column's is. Now its card opens with nothing chosen and
  the step waits for a pick, on both platforms (05's `pickSport` and
  `setWorkoutColumn`). Heart rate read from Apple Health is I-81's. Touches
  05, 12.
- **I-80 A workout's count goal in Discover.** Discover's line for a
  workout with a count goal read `A workout · 3 entries a week` (the web's
  goal phrase counted a dataset's rows as entries), while its profile tile
  reads `3 runs` and its challenge `Reach 12 runs` (13 §19.1 item 27).
  Options were: (a) keep the web's line; (b) the sport's nouns, `A workout ·
  3 runs a week`. **Closed on 2026-12-31: the owner took the goal off
  Discover's tiles**, which say only `A workout` now, on both platforms, so
  neither wording is printed (06 §2.5's `discoverTile`). Touched 06, 13.
- **I-109 What a goal's spec text keeps** (P9.2, D-30; 05 §2.8.4, §5.4).
  The web's `goalLine` (`goalText.js`, 04 §2.10.1) writes a reach's
  `overall` but never `current`, and none of `countFrom`, `startDate` or
  `checkpoints`, while `spec.js#parseGoal` reads `current`. So a total over
  a period with `scope: 'current'` (what New tracker's goal form writes)
  is written `goal: reach 20 sum per week` and comes back with no scope: it
  counts every entry, builds over time, and its Goal row reads `20 km in
  all` where it read `20 km a week`. A goal counting from its start comes
  back counting everything, without its checkpoints, its deadline at local
  midnight. `spec.js`' header promises a paste builds "the same one again";
  its Known lossy list doesn't name this, and its grammar comment lists
  `[overall]` alone (computed with Node 22, London). Options: (a) keep the
  web's behaviour: the port's `goalLine` and `parseGoal` write and read
  what the JS does (spec text is a format both apps share, and the web's
  `spec.js` has no screen caller, data-map §7.1); (b) a change in both
  apps: `goalLine` writes `current` after a total over a period and words
  for the D-30 keys, and the header's lossy list and grammar say what is
  still lost. **Default: (a).** 22's `IdeaSpec` writes `current` on a
  total over a period (22 §11.2), so its drafts keep the scope either way.
  Touches 04, 05, 22.

**The store on the device**

- **I-55 The write ledger across a relaunch.** The JS keeps `_sent`,
  `_tried`, `_queuedHere`, `_ambiguous`, `_landed` and `_refusedSince` per
  page, so after a reload every queued op reads as "may have landed" and a
  refusal keeps more versions (02 §2.26 point 7's accepted cost). Options:
  (a) keep the `WriteLedger` in memory only, as the JS; (b) persist it
  beside the outbox, so a relaunch knows what this device sent. (b) would
  change outcomes the web never produces, and its file could outlive the
  outbox it describes. **Default: (a); every probe of 02 §5.32 then holds
  as computed.** Touches 02.
- **I-56 A part's own put refused for good.** `docs/SPACES.md` names it as
  one of the three ways a value can still be lost: a space write answered
  4xx is dropped like any 4xx, said by the dropped-write toast. Options:
  (a) parity, dropped as the web drops it; (b) on iOS, keep a refused part
  put in a local file and offer it again after the next whole read (no web
  counterpart and no copy). **Default: (a).** Touches 02.
- **I-57 File protection for the store's files.** Since P8.3 the snapshot
  (joined rows and `entryParts`) and the outbox (part ops' records and
  `versions`) hold private-space values in clear on the device, as the
  web's `localStorage` and IndexedDB do. Options: (a)
  `.completeUntilFirstUserAuthentication` set explicitly on both (the
  system default, stated so a later change is deliberate; a background
  drain can still read the outbox while the phone is locked); (b)
  `.complete` for the snapshot only (it can't be read while the phone is
  locked, so a background refresh or an intent run then has no cold paint
  and no widget data). **Default: (a).** Either way no copy calls this
  encryption of the data. Touches 02, 21.
- **I-58 Who declares an import's input. SETTLED (09's second pass took
  02's type, 2026-12-17):** 02 declares `ImportWorkout` in
  `Store/Core/StoreTypes.swift` (`rkey`, `startedAt`, `endedAt`, `fields:
  [JSONValue]`, `route`, and 20's `backfill`), and 09's
  `WorkoutImport.importRows` returns it (C-184), so the full track never
  reaches a type the store holds. (The other option was 09's row type
  taken as is.) 09's Swift names replaced 02's provisional `Workout.*` and
  `Route.*` calls (`WorkoutRoute.importTimes(startedAt:endedAt:nowMs:cal:)`,
  `WorkoutRoute.isRouteShape`,
  `Workout.defaultMetrics(Workout.sportEntry(_:))`). Touches 02, 09, 20.
- **I-59 The device's region in a running session.** The JS store resolves
  the viewer's system once per change of `preferences.units|did` (02 §2.25
  quirk 36), so with Units following the device a region change is read
  only at the next Units change or sign-in. Options: (a) re-read it on
  `NSLocale.currentLocaleDidChangeNotification` (C-156, C-122): an iPhone's
  region changes in Settings while the app lives on, and a stale system
  would print wrong figures until a relaunch; (b) parity, resolved only on
  a Units or account change. **Default: (a).** Either way no stored figure
  changes: only printing and typing convert (D-24). Touches 02, 07.

**Workouts and the file import**

- **I-62 A moving time that rounds to 0 seconds. WITHDRAWN (04's
  verification, 2026-12-16):** the draft said a moving time of `'0.004'`
  minutes was written as 0 seconds. Nothing writes 0 seconds: 09's
  `Workout.parseMoving` refuses anything `<= 0`, so the value is left out
  and `movingError` gives `MOVING_ERROR` (04 §2.12.2, §2.17, §5.16).
  Nothing is left for the owner. Touches 04, 09.
- **I-70 A size limit for workout files on iOS. The build sets 100 MB
  (2026-12-25, C-177): a larger file reads as damaged.** The web's worker reads a
  file of any size, and so does iOS (C-177), holding the file and its
  points in memory while one file is read (its bytes, its decoded text and
  its points; not measured). Options: (a) no limit, as the web's worker;
  (b) refuse a file over 200 MB with `Couldn’t read {file}: it’s too big
  to read on this device.` **Default: (a).** How large a file an iPhone
  takes is unverified (23 §6.18). Touches 09, 12, 23.
- **I-76 How the import's file types are declared. SETTLED (23 §6.18,
  2026-12-17):** `WorkoutFileTypes.allowed` is the imported GPX declaration
  (`UTType(importedAs: "com.topografix.gpx")` in the app's Info.plist, the
  §1.3 edit 11 that 23 proposes), then the types the system resolves for
  `gpx` and `fit`;
  FIT gets no declaration of its own (I-97), and `[.data]` is the fallback
  if a Mac check finds files greyed out (I-98). The type never decides the
  format: 09's sniff reads the bytes (C-227). 12's options were (a)
  extensions resolved at run time with a `.data` fallback (its default),
  (b) Info.plist declarations, (c) `.data` and `.xml`; 23's answer is (a)
  plus (b)'s GPX declaration. Touches 12, 23.
- **I-77 The too-big line on iOS. SETTLED (C-177, 2026-12-17):** the web
  prints `…: it’s too big to read in this browser.` past
  `MAIN_THREAD_MAX_BYTES` (6 MB for GPX, 1 MB for FIT), only where a
  browser has no Web Worker. iOS never reads on the main actor, so it never
  prints the line and has no size cap: 12's default (a). Whether to refuse
  a very large file anyway is I-70. Touches 09, 12, 23.
- **I-97 FIT's file type.** FIT has no published type identifier (a web
  search on 2026-12-16 found none), and Apple says not to invent one for
  another party's format. Options: (a) no declaration,
  `UTType(filenameExtension: "fit")` (a dynamic type when nothing declares
  FIT); (b) an imported declaration under an identifier some other app may
  use. **Default: (a).** Whether a dynamic type lets a `.fit` file be
  picked, with and without a FIT-declaring app installed, is a first Mac
  build check (23 §8 item 10). Touches 12, 23.
- **I-98 If workout files are greyed out in the picker.** Options: (a) keep
  the declared and extension-resolved types (`WorkoutFileTypes.allowed`);
  (b) accept any file (`[.data]`) and let 09's sniff refuse the rest with
  `Couldn’t read {file}: it isn’t a GPX or FIT file.` **Default: (a),
  switching to (b) if the first Mac check (23 §8 items 10 and 11)
  fails.** Touches 09, 12, 23.
- **I-99 Opening a GPX or FIT file from Files or the share sheet.**
  Options: (a) no: import starts on a workout's page, as on the web (no
  `CFBundleDocumentTypes`, no `LSSupportsOpeningDocumentsInPlace`); (b)
  register the types and route an opened file to a workout picker, then
  the import sheet. **Default: (a).** Touches 12, 23.

**Raised by the build (2026-12-22 to 25)**

- **I-110 Deleting an account (App Review 5.1.1(v)). SETTLED: (a), chosen by
  the owner on 25 December 2026** (web D-32): one Delete account page in
  Settings, on the web and here, that deletes everything this app keeps (the
  records too, not only our server's part) and opens the host's own page for
  the account itself. Built on 25 and 26 December; the binding contract is
  `docs/design/account-deletion.md`, whose §14 is iOS's part, and C-258 has the
  rule for the rest of the app. Not chosen: (b) no Create an account in the iOS
  app; (c) submitting as it was and arguing. What is left of the risk is in
  `docs/ios/app-review.md`, what is the owner's in the contract's §19. Touches
  03, 11, 13, 24, 25.
- **I-111 Sign-in tokens kept on our server (5.1.1(v)).** Apple forbids
  keeping "credentials or tokens to social networks off of the device"; the
  backend holds the host's OAuth tokens and the phone a session of ours.
  Options: (a) keep, with the answer written in `app-review.md`; (b) a
  sign-in held on the device, which is another architecture. **Default:
  (a).** Touches 03.
- **I-112 Contacts on the privacy label.** Apple's definition names a "social
  graph", and our AppView keeps who follows, blocks and invites whom.
  Options: (a) declare it, linked; (b) leave it out, since the app never
  opens the phone's address book. **Default: (a), in the build.** Touches
  25 §10.4.
- **I-113 The age rating.** The terms and the policy say 18 or older. Options:
  (a) choose 18+ in App Store Connect; (b) the rating Apple works out, and
  other terms. **Default: (a).** Touches 24 §9.1.
- **I-114 A deleted app and the Keychain.** A Keychain item outlives the app,
  so a reinstall comes back signed in. Options: (a) keep; (b) forget the
  tokens at the first launch after an install. **Default: (a).** Touches 03.
- **I-115 The app switcher's picture** shows whatever page was open, a private
  tracker's among them. Options: (a) nothing; (b) a cover when the app leaves
  the front; (c) a cover for private pages alone. **Default: (a).** Touches 11.
- **I-116 The export shortcut and a locked phone.** `ExportDataIntent` runs
  without asking for the phone to be unlocked, in a shortcut its owner made.
  Options: (a) keep, so an export on a schedule works; (b) ask. **Default:
  (a).** Touches 21.
- **I-117 A sign-in another host ended.** The app checks the callback's exact
  address and asks the server whose session it is before keeping it. A
  hostile host can still end its own sign-in with a session of another
  account, which the app then shows under that account's name. Closing it
  needs a one-time value from the backend (I-10's code exchange). Options:
  (a) as it is; (b) I-10's exchange before the first release. **Default:
  (a).** Touches 03 §2.5.
- **I-118 Back from a page opened out of Notifications.** It opens on the
  place that owns it, so Back there goes to Friends and You still holds
  Notifications; the web's Back returns to Notifications. Options: (a) keep;
  (b) open it on top of Notifications. **Default: (a).** Touches 11 §1.2.
- **I-119 A press outside a half-typed log sheet** drops what was typed, as on
  the web. Options: (a) keep; (b) ask, or hold the sheet, once something is
  typed. **Default: (a).** Touches 11 §8, 12.
- **I-120 A half-typed sheet when iOS ends the app.** The place is kept
  between launches; a sheet's words are not, but for a report. Options: (a)
  keep; (b) keep each sheet's draft on the device. **Default: (a).** Touches
  11 §2.8.
- **I-121 Home's week on an upright iPad.** The last column (a streak, "14.1
  of 20") is cut by the edge and reached by scrolling sideways, as 11 has it:
  572 pt are needed and about 497 are there. Options: (a) keep; (b) hold the
  week's column still and scroll the days under it. **Default: (a).** Touches
  11.
- **I-122 Two devices answering one check-in at the same moment. SETTLED (25
  December 2026, the owner's word to mend the shared faults): (b),
  `swapRecord` in both apps.** Each wrote the occurrence it merged and the
  later write won, so one answer could go from the check-in's record. A put
  now names the version it was merged from (`SwapRecord.version`, or `.absent`
  where the host has none); refused, it reads, merges and writes again, five
  tries, then stays queued. Touches 02, 03, 04.
- **I-123 A heart rate Apple's sheet refused.** Someone who allows Workouts
  and refuses Heart Rate still sees a run's own average heart rate while that
  column is on: it comes with the workout, and iOS never says what was
  refused. It stays on the device. Options: (a) keep, since the column is
  the choice; (b) leave the column empty until Heart Rate gives something.
  **Default: (a).** Touches 20, 25.
- **I-124 Three of 25's sentences.** "Each day’s steps becomes an entry in the
  tracker." has a plural noun; "The day shows Apple Health’s total." is said
  of Weight too, whose day is its latest figure; and the export's note leaves
  out figures kept on this device when the record copies and this device
  doesn't. Options: (a) as written; (b) new words. **Default: (a).** Touches
  25.
- **I-125 A preset's colour in From Apple Health.** The web has two lists that
  disagree (`PRESETS`: steps plum, water plum; first run's `IDEAS`: steps
  brick, water slate). Options: (a) first run's where it has one, else the
  preset's; (b) one list in both apps. **Default: (a).** Touches 25, 05.
- **I-126 Water without a goal** reads "Latest 1,000 ml", as any amount does,
  though the day's figure from Apple Health is a total. Options: (a) keep;
  (b) "Today 1,000 ml" for a figure that sums. **Default: (a).** Touches 05,
  25.
- **I-127 A clock started by a device whose time is ahead** and stopped here
  before that start is dropped as under a second, as on the web. Options: (a)
  keep; (b) count it from when this device saw it. **Default: (a).** Touches
  02.
- **I-128 A plan button's name.** It shows "£2.99 a month" and is named
  "Support monthly, £2.99 a month" (24 §8.6), where 10 §8 asks for a name
  that starts with the visible words. Voice Control is given the price too.
  Options: (a) keep; (b) "£2.99 a month, support monthly". **Default: (a).**
  Touches 24.
- **I-129 A check-in's card on a phone's side** has its question beside its
  answer, where the web stacks them.
  Options: (a) keep; (b) stack them. **Default: (a).** Touches 11.

**Apple Health's past** (26 §8, 2026-12-26)

- **I-130 Thousands of past copies.** Whoever ticks the box can put ten years of
  a tracker into their account. Each copy is public for good once written, and
  every load reads them all, here and on the web: one such tracker adds 37
  requests to it, and eight take about 292 where eight of one year take 30 (26
  §5.4). Options: (a) allowed, with the box off; (b) the box for the last 12
  months only. **Default: (a).** Touches 25, 26.
- **I-131 A past workout that reaches Apple Health later**, from a Watch still
  syncing, say. Options: (a) it waits in the list, unticked; (b) a range takes
  what comes, which would copy runs nobody ticked. **Default: (a).** Touches 26.
- **I-132 How far back, in first run.** Options: (a) no step: 12 months for each,
  changed in the tracker's settings; (b) the step for each. **Default: (a).**
  Touches 25, 26.
- **I-133 Past copies and the sync words.** Options: (a) they aren't among the
  changes left and don't hold up a sign-out, which ends them; the tracker's Apple
  Health settings say how many are left; (b) they count as a person's own.
  **Default: (a).** Touches 02, 26.
- **I-134 Goals and streaks from more days.** Older figures can finish a goal or
  lengthen a streak on this device, as the first year always could. Options: (a)
  left so; (b) goals and streaks read only the days since the link. **Default:
  (a).** Touches 04, 26.

**Emoji and any colour** (web D-37, 2026-12-28)

- **I-135 The colour picker.** Pick a colour on iOS opens the system's colour
  picker from a row in our sheet (C-287), where the web draws its own field
  and hue slider. Options: (a) the system's picker, as built; (b) a field of
  our own like the web's, so the two apps look alike and the colour moves
  under the finger inside the sheet (a new primitive with its own drag,
  VoiceOver and keyboard work, and `hexToHsv`/`hsvToHex` ported). **Default:
  (a).** Touches 10, 12.

**The landing** (web P7.6, 2026-12-31)

- **I-136 A landing that takes presses.** On the web six of the sample
  board's tiles log when pressed (Run, Water, Stretch, Mood, Kitchen reno,
  and Reading, whose clock is running when the page opens), nothing saved.
  The iOS landing is the board as it was, read only. Options: (a) left so;
  (b) the same presses on iOS (`landingPlay.js` ported to TrackerKit with a
  fixture from an exporter, `Tile` pressable on the landing, a
  `TimelineView` for the clock, VoiceOver names as the web's). **SETTLED
  2026-12-31: (b)**, built and seen on a Mac (both simulators, light and
  dark, the largest text). The ruling is C-310; 05 §2.32.3, 10 §9.9, 11
  §10.1a.
- **I-139 The landing's second line and What else it does. SETTLED
  (2027-01-01): (c), C-313** (2026-12-31).
  On the web the headline has a second line (`You own the data. Other apps
  can use it too.`), a section follows the board (`What else it does`: trackers that
  log themselves, challenges and groups as cards with sample rows, then
  check-ins, books and films, workouts and routes and agent access in a
  sentence or two each), and How your data works is three rows in one panel
  beside its heading where it was three cards. The iOS landing has none of
  the three. Options: (a) left so; (b) the second line alone (its two
  sentences under the h1 in the headline cell, breaking between them); (c) all three (`landingFeatures.js`
  ported to TrackerKit with a fixture from an exporter, a features view
  from 10's rows, `DataLevelsView` as rows, each item's words checked
  against what the app itself has). **Default: (a)**, until it can be built
  and seen on a Mac. Touches 05, 10, 11.

**Trackers and the boot screen** (web D-39 and P16.1, 2026-12-31)

- **I-137 Which view Trackers opens on. SETTLED (2026-12-31): (b), C-307.**
  On the web the Trackers tab and every plain way to Trackers open the board
  since D-39; the list is one press on the switch away, at the address it
  had. Here the switch is state kept per scene (12 §1.3), so the tab shows
  the view the scene last showed, and only a new scene, or the shell starting
  over after an account change, starts fresh: on the board now, where it was
  the list. The options were (a) left so and (b) start on the board; the
  owner asked for the web's changes to be carried once a Mac could build and
  run them. Touches 12.
- **I-138 The boot screen beside the sidebar. SETTLED (2026-12-31): (b),
  C-308.** On the web, someone signed in whose first run isn't known to be
  done yet sees the loading shapes beside the sidebar from 1000px, with no
  tab bar under it, where the page was bare at both sizes: bare, the shapes
  spanned the window and moved aside when the app landed.
  `GatePhase.bootChrome` answered `.bare` there, and answers `.side` now.
  Nobody looked at whether the old boot moved on an iPad: the rule is the
  web's, ported with its vectors. Touches 11.

**First run and From another app** (web D-45, plan Phase 20, 2026-12-31)

- **I-140 Trackers suggested from the account's other apps. SETTLED
  (2027-01-01): (b), C-314.** On the web,
  first run's first step has a section, `From your other apps`, and New
  tracker's From another app opens with the same rows: trackers that count
  what teal.fm, Rocksky, Bookhive, Popfeed, Semble or standard.site already
  keep in the account, each with a figure from the records' own dates, none
  ticked. One made in first run starts with its last 30 days (everything for
  Books and Films), and the setup step says so. The iOS app has none of it,
  and its first run, connection form and settings rows read as before D-45
  (the four differences are in the front matter). Options: (a) left so; (b)
  the port: `appSuggestions.js` to TrackerKit with a fixture from an
  exporter, `readOtherApps` and `importPastFrom` in the store,
  `joinSentence`'s new sentence, the two known sources and `pastFromOf`,
  then the section in `IdeasStep` and the rows in the connection form, with
  09's and 14's rules for what a library tracker is. **Default: (a)**, until
  it can be built and seen on a Mac; the owner asked for the web first.
  Touches 02, 04, 05, 11, 12, 14.
- **I-143 A private space on first run's last step. SETTLED (2027-01-01):
  (b), C-315.** On the web since
  2027-01-01 (the owner asked for it there, from a phone shot of the step),
  a pick can be kept in the account's private space as it is made: the third
  word in each menu where spaces work, one lock line with the not-encrypted
  sentence, the personal space made at Finish before anything is written,
  and no check-in asking about such a pick, said in the step's sentence. The
  app's first run offers `Public` and `Off your profile`, as the web's did;
  a tracker can be made in the private space from New tracker (12). Options:
  (a) left so; (b) the port: `whoChoices`, `visibilityFor`, `spaceOffered`
  and `SPACE_MEANS` to `FirstRun`, `planCheckins`' `inSpace` and `apart`
  and `joinSentence`'s last sentence beside its `healthFilled` (05, 25
  §3.1), `seedItems`' `space`, with fixtures from the exporter; then the
  third choice in `WhoRow`, the lock line in `SetupStepView`, and the
  facade's finish making the personal space first (09's
  `ensurePersonalSpace`), staying on the step offline or when it can't.
  **Default: (a)**, until it can be built and seen on a Mac; once it is,
  (b), so the two apps' first runs offer the same. Touches 05, 09, 11.

**Widgets** (the app's own, 2026-12-31)

- **I-141 A count logged from a widget without opening the app.** A yes or
  no is ticked where it stands on every widget (`MarkHabitDoneIntent`).
  Anything else opens its log sheet: a counter's +1, a rating and an amount
  need the app. Options: (a) left so; (b) a counter adds one in place, by an
  intent of its own over `stepCounter` (a widget's button runs in the
  extension's process, so it needs the facade's write path there, as
  `MarkHabitDoneIntent` has); (c) (b) and the last amount again ("Same
  again") for an amount. **Default: (a)**: a tap that writes should say what
  it wrote, and a count's +1 on a small target is easy to press by mistake
  with no Undo on a widget. Touches 21.

**The loading screen** (the web's splash, plan P7.8, 2027-01-01)

- **I-142 The mark, moving, while the app loads for nobody known. SETTLED
  (2027-01-01): (b), C-312.** On the
  web a visitor's loading screen (and anyone's before the app knows them) is
  the splash since 2027-01-01: the mark on its tile with its sheets fanning
  out and the E's days ticked one after another, the app's name under it,
  whatever the address. Here that wait is `BootView` with no chrome, in the
  address's shape (11 §2.1), after the system's launch screen, a plain page
  in `page` (I-50). Options: (a) left so; (b) the port: a splash view at
  `bootChrome == .bare` (online) and `flowBootShape == .neutral`, the mark
  drawn from `BrandMarkShape`'s geometry with the web's motion and timings
  (`ui/splash.css`), still under Reduce Motion, giving way to the landing or
  the sign-in with a crossfade; nothing of the update's words, which the
  app has no gate for. **Default: (a)**, until it can be built and seen on a
  Mac: the app's launch is short (no code to fetch), so the wait it would
  fill is the session check alone. Touches 10, 11.

**You** (the badge beside your name, web spec §10.49, 2027-01-01)

- **I-144 The badge you wear, under a name that fills its lines.** On the
  web the badge sat beside the name as a wrapping flex item, so under a name
  that filled the column (two lines on a phone) it took a line of its own
  between the name and the handle; since 2027-01-01 it is text with the
  name, a no-break space and the badge kept with the name's last word, so
  it ends the last line and wearing one moves nothing else. The app's
  `YouHead` lays the name and the badge out in a `FlowLayout` (13 §13.2),
  which has the same fault: a name as wide as its column leaves the badge
  alone on the next line. Options: (a) left so; (b) the port: the badge
  inside the name's text (an attachment after a no-break space in one
  `Text`, drawn from `BadgeIcon` at the name's size, with the name still
  the heading and the badge still read as `Wearing {On fire}`), or a layout
  that places the badge after the name's last line's end; then the head
  looked at with a one-line name, a two-line one and the largest text
  sizes. **Default: (a)**, until it can be built and seen on a Mac: either
  way of doing it changes how the head's first line is measured, which a
  parse can't show; once it is, (b), so both heads hold the badge to the
  name. Touches 13.

**Pages under You** (the web's plan P7.9, 2027-01-01)

- **I-145 Notifications from Home's bell goes back to Home.** The owner
  found the web's Notifications weird to check: the bell on Home opened it
  as a page of the You tab, and Back went to You. On the web since
  2027-01-01 a page under You goes back to where it was opened, and one
  opened from Home's own page stays in Home with the Home tab lit (web spec
  §10.51). Here `openNotifications()` is `go(.notifications)`, whose place
  is `tabForPath`'s, You: the tab changes to You, the page goes on You's
  stack, and the system's back button shows You; the Home tab then shows
  Home as it was left. The same holds for Check-ins from Home's `Check-ins
  are paused` row and for Achievements from the level toast. Options: (a)
  left so; (b) the port: a page under You opened while Home's own page
  shows (Home selected, its stack empty, no flow up) is pushed on Home's
  stack and Home stays selected, so the system's back button returns to
  Home by itself; `go` and `stacks(goingTo:)` take the place to push in,
  `AppRoute.place(me:)` stays the address's for a link, a restored scene
  and the sidebar, and every lookup that asks which place holds a route
  goes by the stacks; a test for each of the three ways in, and a UI test
  of the bell and back. Nothing of `useYouBack`'s words ports: the system's
  back title names the page underneath. **Default: (a)**, until it can be
  built and run on a Mac: the router's stacks, the kept scene and the
  leave-guards all ask a route's place, and none of that can be compiled
  here; once it can, (b), so a press on the bell comes back to where it
  was made in both apps. Touches 11, 13.

**Support the app** (the web's plan P18.8 and D-47, 2027-01-01)

- **I-146 The Support card, the sheet's pitch and a badge that is a mark.**
  The owner found the web's way to support buried in Settings and its sheet
  plain and without a price, and asked for the badge to be a badge with no
  word, which says what it is when pressed. On the web since 2027-01-01
  (web spec §6 "Free limits and Support the app", §10.52) someone who isn't
  a supporter has a card on You and Settings and a link in the sidebar, the
  sheet shows what is free, what support gives and the two prices, and the
  supporter badge is a seal-shaped mark after the name that opens a short
  sheet. Here the way in is the `Support the app` row (24 §8.1), the sheet
  is the reading and two plan buttons priced by StoreKit (24 §8.2), and the
  badge is the heart chip with its word (13 §10.4). Options: (a) left so;
  (b) the port, in three parts that can be taken apart: the mark and its
  sheet (`SupporterBadge` drawn from the web's path, a button where it is
  not inside a row that is itself a link, `supporterSheetWords` to
  TrackerKit with a fixture; in a list row VoiceOver keeps `Mira Okafor ·
  Supporter`); the card on You and Settings with the slots
  (`supportPitch.js`'s `usageOf`, `usageWords`, `supportCard`,
  `supportPlaces` to TrackerKit with fixtures, the card's price from
  StoreKit's products, not the server's `prices`, which are Stripe's); and
  the sheet's pitch over 24 §8.2's actions (the first words, the Free and
  With support card, the plans as a choice with the saving worked out from
  the two StoreKit prices). An iPad's sidebar would take the link.
  **Default: (a)**, until it can be built and seen on a Mac: the badge is
  in every feed row, reply, profile and You, none of which a parse can
  show, and what App Review expects of a purchase sheet (the price, the
  period and the renewal sentence beside the button) has to be looked at
  with the pitch round it; once it can, (b), the badge first, so a
  supporter reads the same in both apps. Touches 13, 24.

**Search and the keyboard** (the web's Search and commands, plan P24,
2027-01-01)

- **I-147 A palette, and keys, on iPad and a hardware keyboard.** On the
  web since 2027-01-01 (D-49): Search and commands over the signed-in app,
  a sheet of every key, and keys for the places, logging and a tracker's
  page. The app has none: on iOS a tracker is found from Spotlight, logged
  from Siri, Shortcuts, a widget or a control (21), and the app's own
  screens have their search fields (11, 12). Options: (a) left so; (b) the
  keys alone, for an iPad with a keyboard: `.keyboardShortcut` on the
  places (`⌘1` to `⌘4`, the system's convention for tabs, rather than the
  web's `G` then a letter), `⌘N` New tracker, `⌘L` Log something, `⌘F` the
  screen's search, which the system then lists when `⌘` is held; (c) (b)
  and a palette of its own, a `.searchable` sheet over `paletteItems`
  ported to TrackerKit with fixtures from a new exporter. **Default: (a)**,
  until it can be built and seen on a Mac; then (b), which costs little and
  is what an iPad's keyboard expects. (c) only if the owner wants the two
  apps to match: Spotlight already does the finding. Touches 11, 12, 13,
  21.

**The private space** (web D-50, 2027-01-01)

- **I-148 What else the private space keeps.** On the web since 2027-01-01 the
  personal space also keeps the times set for check-ins, five settings
  (theme, haptics, what new trackers start as, who can like and reply, Post
  to Bluesky as you log) in `app.ethogram.privateSettings`, private check-ins,
  the running clock of a private tracker, boards, and photos on private
  entries (`docs/SPACES.md`, "Check-ins, boards, the clock and settings"). The
  app reads and writes none of it: a private check-in or board made on the web
  isn't here, its times don't come, and the five settings read as unset once the
  web has moved them. What it does instead is C-319's. Options: (a) left so;
  (b) the port: the joins (`utils/privateSettings.js`, `privateCheckins.js`)
  in the store's load, the writes behind the same question (`personalKeeps`),
  Who can see it in a check-in's setup, the boards' move, and photos through
  `GET /spaces/blob`. **Default: (b)**, as its own piece of work on a Mac:
  the store's load, the outbox's moves and three screens change together.
  Until then (a). Touches 01, 02, 03, 04, 11, 12, 13.

**Trends and Insights** (web D-51, plan Phase 26, 2027-01-01)

- **I-149 Trends on a tracker, Insights, and a challenge's lines.** On the
  web since 2027-01-01 (the owner asked for it there, from a mock-up): a
  chart with an axis and ranges on every tracker's page, a month shaded by
  amount, the days of the week, Insights as a third view in Trackers, and
  everyone's running totals against the pace on a challenge. The app has
  the board's tiles, a tracker's ticked month and the standings, as the web
  had. Options: (a) left so; (b) the port: `trend.js`, `insights.js` and
  `challengeLines.js` to TrackerKit with fixtures from an exporter (the
  cases of `scripts/check-insights.mjs`), then the charts in Swift Charts
  (a bar or line mark with a rule mark for the goal, a selection the
  readout follows; the shaded month and the week grid as grids of
  rectangles), a third segment in Trackers' switch with its scene state
  (C-307), the Trends sections on `TrackerScreen` and the remote tracker,
  and the lines on `ChallengeScreen`; the widgets unchanged. **Default:
  (a)**, until it can be built and seen on a Mac; once it is, (b), so a
  tracker's page says the same in both apps. Until then `/insights` goes
  to the board in the app, as it did on the web (`Paths.redirect`), and
  what the app opens for `/trackers/insights`, an address it has no view
  for, has not been run: it is under Trackers by `tabForPath`, and should
  open the board. Touches 05, 10, 11, 12, 13.

**The consistency pass** (web spec §10.56, 2027-01-01)

- **I-150 What the web's consistency pass changed in how things are
  drawn.** The web was audited screen by screen and mended where two
  screens drew the same thing two ways. What follows is the web's since
  2027-01-01 and not the app's; each is a drawing, none changes a record,
  a rule or a word the two apps share (those were carried: the front
  matter). (1) **A yes/no's row button**: not done it is the tracker's tint
  with its check, as every other row action, and done it fills with the
  tracker's solid; the app's `OneTapButton` still draws the outlined pill
  and the tint. (2) **The tracker's emoji** leads Home's hero chips, the
  week ledger's rows, the iPad check-in's queue, first run's picks and a
  board tile's name; the app draws the label's dot in the first three, a
  colour square in first run's picks as the web did, and no mark on a board
  tile. (3) **Titles by how far in a page is**: a
  flow's step takes the page title, a record's page and a profile's name
  the sub-page title; the app's titles are the system's and 10's, unchanged.
  (4) **A sunken card's hairline** where its fill is as pale as its ground
  (`--sunken-edge`): dark, and the iPad's canvas. (5) **One label per
  button size**: a secondary's and an outline's label are the primary's
  size and weight. (6) **Minus and plus** 48pt off a check-in card and 56pt
  on it; **a quick pick** the height and corner of the control beside it.
  (7) **Filled and outlined cards**: You's badges row is filled as the
  level card is, and New tracker's From another app as the other kinds
  are. (8) **The running clock's strip** on a page with its own foot is at
  the bottom on a phone, over the foot, where the app puts it at the top
  under the status bar (11 §2.7). (9) **The scroll arrow** is a tab on the
  bar's top edge and shows on a tracker's and a challenge's page too; the
  app draws none (10 §6.5). (10) **Someone else's tracker's head** says
  what its tile on their profile says ("This week", "32.1 km";
  `friendsProfile.js#trackerHead` over the tile's own model, which the app
  has as `FriendsProfile.trackerTile`); the app's page still says only how
  the tracker is set up. (11) **The not-encrypted sentence** is a press
  away, under its lead-in, on the three screens that only show something
  from a space (Friends' groups strip, Home's challenge card, the list of
  private groups); the app prints it whole there. I-1's sentence is
  unchanged and still follows every offer of a space in both apps. (12)
  **Past the free limit** every board tile says Read only, a phone's half
  tile under its figure, and Trackers says why once over its trackers
  (`LimitsWords.pastLimit`, in the package). Options: (a) left so; (b) the
  port, item by item, on a Mac where each can be seen in both appearances
  and on iPad. **Default: (a)** for all twelve until they can be built and
  seen: each is a view's drawing, and a session on Linux can only parse
  the app. Recommended order once it can: (10) and (12), which say
  something the app doesn't; (1) and (2), which a person meets on every
  screen; (8); then the rest. (11) is the owner's to confirm on the web
  first (web spec §10.56 says how to take it back). Touches 10, 11, 12, 13.

**A yearly goal** (web plan P9.4, D-30's 14, 2027-01-01)

- **I-151 This year in a goal's Counts.** On the web since 2027-01-01 (the
  owner, from a phone shot of New tracker's goal step for Films with both
  date pickers on 1 January: a yearly goal should be easy to set without
  picking dates): Counts has a third choice, `This year`, which counts
  from 1 January to reach by 31 December with neither date shown, and
  Books' and Films' Reach starts on it, at 12. The app's Counts is
  `Everything` · `From a date`, so a year's goal there is From a date with
  its two dates picked, and one the web made with This year reads that way
  in the app. Options: (a) left so; (b) the port: `yearDays`, `yearGoal`,
  `formIsYearly`, `formCounts` and `countsPatch` to 04's `GoalFormModel`,
  with `yearly` and `yearPrev` on `GoalFormDraft` and a `now` into
  `formFrom(_:_:)`, fixtures from an exporter (the `This year:` cases of
  `scripts/check-goal-pace.mjs`, which are worked by hand), a third
  segment in the Goal section's Counts with From and By when not drawn
  while it is picked (12 §10.6), and `GoalFormState.startGoal` for Books
  and Films. **Default: (a)**, until it can be built and seen on a Mac
  (three segments in a phone's width, at the larger text sizes); once it
  is, (b), so a goal is set the same way in both apps. Touches 04, 12.

**Home with none to log by hand** (web plan P7.12, web spec §10.57,
2027-01-01)

- **I-152 Home with trackers and none to log day by day.** On the web since
  2027-01-01 (the owner, from a phone shot of Home for an account whose one
  tracker is Books: a greeting and nothing else; should there be an empty
  state that says so and leads to making a tracker or logging): Home lists
  such an account's trackers under `Your trackers`, each with its own
  button, over a card, `Nothing to log each day yet`, with `New tracker`,
  and the `Your projects` row is gone. The app is as 11 §3.2 says: today's
  lists leave those trackers out, so an account with Books alone gets the
  header and the friends strip, and one with only projects the `Your
  projects` row. Options: (a) left so; (b) the port: `nothingByHand` and
  `NOTHING_BY_HAND` to `HomeDay` (the rule is `todayTrackers`' own, said
  once: live, not a project, not connected, not read only), fixtures from
  an exporter (the `trackers and none to log day by day` cases of
  `scripts/check-home.mjs`, over `only:<names>` accounts), the rows through
  `HomeTodaySections` under the new heading with `OneTapButton`, the card
  as an `EmptyState`, `Set up a check-in` held back while it shows, and
  `projectsLine` with its row removed. **Default: (a)**, until it can be
  built and seen on a Mac; once it is, (b): the blank Home is the same
  fault in both apps. Touches 05, 11.

**First run's check-ins** (web spec §10.48, 2027-01-01)

- **I-153 Who can see the check-in first run makes.** On the web since
  2027-01-01, where a private check-in can be kept (D-50), first run's last
  step has a row for each check-in it makes, first under `Who can see each
  one`: `Evening check-in`, Public or A private space, Public to start; a
  private pick fixes it to A private space, with a lock. The app's check-ins
  are all public records (I-148), so it has no such row, and a private pick
  joins no check-in (C-315). Options: (a) left so; (b) with I-148's (b) or
  (c), the port: `planCheckins`' `privateOk`, `config` and `chosen`, each
  planned check-in's `who` and `choices`, `checkinRows`, `checkinsToPick`
  and `spaceMeans`' three forms, fixtures from the exporter
  (`scripts/check-welcome.mjs`'s "who can see each check-in it makes"
  cases), and the row in `SetupStepView`. **Default: (a)**: it can't be
  built before private check-ins are. The row itself is a default on the
  web the owner hasn't reviewed (web D-50, "First run asks too"); if it is
  taken out there, this question goes with it. Touches 05, 11.

**A card that leaves the feed** (web plan P7.13, web spec §10.59, 2027-01-01)

- **I-154 Your own check-in deleted, or taken off your profile, in the
  feed.** On the web since 2027-01-01 (the owner, with two shots of
  Friends' All: "When I delete an item in a feed like this, the item
  doesn't optimistically go away. It should animate away, and the feed
  should reorder nicely"): the AppView's row of an entry of yours yields to
  the store, so one deleted on this device, or taken off your profile,
  leaves the feed at once; its card closes up and the cards under it move
  up; Undo (on both toasts now) opens its place again. The app drops the
  page's rows of a tracker that is gone or off your profile
  (`FriendsFeedModel.goneFromProfile`) and nothing for a deleted entry, so
  its card should stand there, without its More, until the feed is read
  again, as the web's did (not run); a check-in taken off by itself keeps
  its card and its `Make it public`, by that model's own note, and its
  toast has no Undo. Options: (a) left so; (b) the port: a set of the
  public records the store's enqueue saw deleted this session and not put
  back (the web's `state/deletedHere.js`), `FeedItem.ownRowGone` held to
  the web's by a fixture from `scripts/check-friends.mjs`'s cases, asked in
  `FriendsFeedModel.merged` in place of `goneFromProfile`'s filter (which
  it contains), `Undo` on the off-your-profile toast, and the feed's
  `ForEach` animated on removal and insertion (a card's identity its
  entries, so one that loses its first entry stays the same card), still
  under Reduce Motion; (c) (b) without the entry's own visibility, so a
  check-in taken off by itself keeps its card as now. **Default: (a)**,
  until it can be built and seen on a Mac; then (b), so a delete reads the
  same in both apps. The rule alone could be ported and tested on Linux,
  and was left with the drawing so the two arrive together. Touches 06, 13.

**How precise a measured tracker is** (web D-54, plan P8.8, 2027-01-01)

- **I-155 How precise, on a tracker that measures.** On the web since
  2027-01-01 (the owner, from a phone shot of Water in fl oz reading "0.0":
  "I also need to be able to like control precision of logging entries"):
  Unit has How precise beside it, 5, 5.2 or 5.25, kept in the record as
  `precision: { unit, places }`, for reading and typing alone, open once
  logged. The app reads such a tracker at its unit's own places, so a day of
  13 whole fl oz reads "13.0" there, and editing a form's columns there
  should drop a column's (by reading `TrackerForm+Settings.swift` and the
  draft's rows; not run). Options: (a) left so; (b) the port: the rules to
  `Units`, `Measure` and `FigureHelpers`, `setPlaces` and `setColumnPlaces`
  to `TrackerForm`, `precision` through the draft, `settingsPatch` and the
  number and dataset fixtures, and the segmented control beside Unit in
  `UnitPrecision` and the column card; (c) only the reading, and keeping a
  column's through a save, both in the core and testable on Linux.
  **Default: (a)** until a session takes it up; then (b), and (c) first if
  there is no Mac, since it stops the app losing what the web wrote. Touches
  04, 05, 12.

**People with full access**

- **I-156 The list an admin keeps.** On the web since 2027-01-01 (web D-55, web
  spec §10.62) an admin has a row in Settings, People with full access, and a
  page that adds, changes and removes the people who have everything supporters
  have without paying. The app has neither: the status's `admin` is not read,
  and its Settings shows nothing of it. Options: (a) left so, since an admin has
  the web; (b) the port: `GET` and `POST /api/admin/access` in the BFF client,
  the row where `admin` is true, and the page over the people search the
  invites use. **Default: (a).** Touches 05, 13, 24.

**Friends and Bluesky follows** (web plan P29.1 to P29.3, D-56, 2027-01-01)

- **I-157 The people you follow on Bluesky, from Friends, and a profile
  that isn't here yet.** On the web since 2027-01-01 (the owner asked for
  an easier way, from Friends, to bring in your Bluesky follows or find who
  of them is here, and for a sign on the profile of an account that has
  never used the app). The app's card is 13 §2.11's: iPad rail only, the
  newest 200 follows, at most three people, each needing a public tracker,
  and no way to follow them all; a profile of someone who has never used
  the app draws three empty tabs. Options: (a) left so; (b) the port:
  `blueskyHere`, the words (`namesLine`, `seeAllLabel`, `moreLine`,
  `followAllWords`, `noneHereLine`, `notHere`, `notHereWords`) and
  `blueskySuggestions`' `here` to `FriendsBluesky.swift`, with fixtures
  from an exporter (the D-56 cases of `scripts/check-friends.mjs`, worked
  by hand); the card over `BskyGraphService` (27) in place of
  `loadBskyFollows`; a row over the Following feed on iPhone with its
  sheet; `Follow all` through 27's `setBskyGraph`; `loadAccountHere` in 03
  and the profile's state in 13. **Default: (a)**, until it can be built
  and seen on a Mac; once it is, (b), so Friends offers the same people in
  both apps. Touches 03, 13, 27.

**Challenges of nearly any kind** (web D-57, web plan Phase 31, 2027-01-01)

- **I-158 More kinds of challenge, and which tracker counts.** On the web
  since 2027-01-01 (the owner's ask): Start something together offers every
  kind but a game, a challenge can say what it counts from another app so a
  joiner's new tracker fills itself in, and you pick which of your trackers
  counts, in a group your public ones too, changing it later from More. In
  the app New challenge has the five kinds it had and the trackers of yours
  that can start one; a challenge made on the web opens, and joins as the
  front matter says. Options: (a) left so; (b) the port: `groups.js`'
  draft and `challengeMake.js` into `Util/Social/Groups/` over the trackers'
  own draft, `templateConnection` and the connected clone in the store,
  `memberTrackers.js` for a group's board, and the editors New tracker has
  on step 1; (c) first only what a web-made challenge needs: the connected
  clone, and a member's public tracker on a group's board. **Default: (a)**
  until a Mac session, then (c), then (b). Touches 01, 02, 06, 13.

**How a tile is drawn** (web D-58, plan P32.3, 2027-01-01)

- **I-159 Picking how a tile is drawn.** On the web since 2027-01-01 (the
  owner, from a phone shot of Films and Books at "0 of 24" over seven empty
  bars: "you should be able to edit what the default tracker visualization
  is"): a goal longer than a week starts as its progress, and Edit on the
  board offers each tracker's pictures, kept as `tile` on its record. The app
  draws the week's bars for such a goal and doesn't read the field. Options:
  (a) left so; (b) the better start alone (`tileModel`'s progress tile, in
  the core and testable on Linux, with the bar in the tile's view); (c) both,
  with the edit mode and its sheet. Meanwhile an edit made in the app keeps the
  web's pick: `updateTracker` lays a patch over the record as it was read (by
  reading it; not run), and Track this too leaves someone else's out (02 §2.15). **Default: (a)** until a session takes it
  up; then (c), and (b) first if there is no Mac. Touches 05, 10, 12.

**The consistency pass's Low findings** (web plan P7.11, web spec §10.66,
2027-01-01)

- **I-160 What the consistency pass's Low findings changed in how things
  are drawn.** The 22 Low findings of I-150's audit, mended on the web
  since 2027-01-01 and not in the app; each is a drawing. (1) **First run
  on a phone**: the top row carries the segmented progress and the count as
  New tracker's does, the sync words have their own line, and the foot is
  one full-width button; the app's `FirstRunBar` and foot are 11 §9's. (2)
  **A session's category** in the log sheet ends with `No category`, as on
  the page's foot; the app's sheet lists the categories alone. (3) **A
  tracker foot's second action** is always a pick in the tracker's colour
  (`Add past`, `Log a past one`); the app draws those two as secondary
  buttons. (4) **Track this too** is in the page's foot on a phone, full
  width in the tracker's colour under one line saying what it makes; the
  app's is where its spec puts it. (5) **No tab bar on a phone on pages further
  in** from a page with its own foot. (6) **The check-in hero's edge in
  dark**, and **an ink dot on a notification not seen yet**. (7) **An empty
  state's secondary button** is outlined on its sunken card, and every
  empty state has an icon. (8) **Labels, hints and errors of a form** start
  6pt in, on one edge. (9) **A line of parts joined by a middle dot** wraps
  between its parts with no dot left at a line's end, and a row's title on
  two lines breaks evenly. (10) **Trackers' board** draws a later half tile
  in the gap a wide one would leave. (11) **A profile's Share** is the size
  and corner of Following beside it. (12) **Achievements**: a bar under
  every badge still to earn that counts toward a number. (13) **Outlines**:
  every outlined control wears the button's outline. The rest are the
  web's own widths (320pt, 1000 to 1250pt) and its landing and legal pages.
  Options: (a) left so; (b) taken one by one where the app has the same
  thing, each built and seen on a Mac: (2) and (12) are the two that change
  what a screen offers or says, and (2) is a small change: the core's
  `LogSheetState.categories` over `TimeTracking.categoryChoices`, which
  it already has, and the sheet's picks. **Default: (a)**, until they can be built and seen on a Mac.
  Touches 10, 11, 12, 13.

**Feedback** (web plan P35, web D-61, web spec §10.71, 2027-01-01)

- **I-161 The feedback board.** On the web since 2027-01-01 (the owner: "a
  user feedback and bug reporting area and suggestions box … similar to
  what we have in Anisota"): Settings' `Feedback` row opens a public board
  where people send a bug, a suggestion or a question, vote and reply, in
  userinput.app's records in their own repos, and the owner and the
  moderators set a status, pin, hide and close replies. The app has no
  such row and no such screen; someone using only the app can write to the
  contact address on the legal pages. Options: (a) left so; (b) a
  `Feedback` row in Settings that opens the web's board in the browser
  (`https://ethogram.app/feedback`, which asks for a sign-in there); (c)
  the port: `Feedback` as a util held to `utils/feedback.js` by fixtures
  from `scripts/check-feedback.mjs`'s cases (the records, who moderates,
  the board's views, a thread, the words), a service over the same two
  public hosts and the BFF's proxy, the step-up for the nine collections
  (the native sign-in would have to run it: 02 has no step-up today), and
  three screens. **Default: (a)**, since (b) sends someone out of the app
  to sign in a second time, and (c) wants the web's to have met real use
  first: every detail of D-61 is a default the owner hasn't reviewed.
  App review: a place to report what other people wrote is already the
  app's own report sheet. Touches 02, 06, 12.

**What a friend logged, as a sheet** (web plan P36.1, D-62, web spec §6 and
§10.72, 2027-01-01)

- **I-162 A press on what a friend logged.** On the web it opens a sheet with
  the log in full, the tracker's details, the like and replies, and Track this
  too. In the app a friend's card answers only its name, the like, Replies and
  More. Options: (a) left so; (b) the same sheet, over the app's own friend
  card and its Discover sheet, built and seen on a Mac. **Default: (a)**, until
  it can be. Touches 06, 13.

**Times of day** (web D-64, plan P38.2, 2027-01-01)

- **I-163 12-hour times, and the setting.** On the web since 2027-01-01 (the
  owner: "i think time should default to be formatted in 12 hour time rather
  than 24 … and a setting to change this optionally"). The app prints 24-hour
  everywhere but its time pickers, whatever the iPhone's own 24-Hour Time
  says, and doesn't act on `timeFormat`. Options: (a) left so; (b) the web's:
  12-hour until the account picks, with the `Time format` row, one choice
  across every device; (c) the iPhone's own setting, as the system's apps do,
  the account's pick laid over it where there is one. In each of (b) and (c)
  the core's `hhmm` family becomes one function that is given the format, and
  the widgets, the Live Activity and Siri's words go through it. **Default:
  (a)** until a session takes it up; then (b), which is what was asked for.
  Touches 01, 02, 04, 05, 06, 11, 12, 13, 21.

**You is your profile** (web D-63, web spec §10.73, 2027-01-01)

- **I-166 You as your profile.** The owner found the web's You "mostly
  settings", with nowhere to see your own profile and feed. On the web it is
  now your profile as others see it: a profile's head with Edit profile and
  Share, then your public trackers as tiles, your public check-ins as cards
  and your badges, with Settings and Notifications as two buttons beside the
  picture and every settings row on Settings alone. The app's You is still
  D16's (13 §13.2), and has Your week too, which the web hasn't. Options: (a)
  left so; (b) the port: `YouView` over the profile's own views, its rows
  moved to `SettingsView`, Your week kept (on Trackers, or over the tabs).
  The pieces are in the app already, and its own items are in the store.
  **Default: (a)**, until it can be built and seen on a Mac; (b) is what the
  owner asked of the web. Touches 13 §5, §13.2, §13.3, 22. I-162 to I-165
  were left to the web's branches open that day.

**Friends opens on All** (web D-65, web spec §10.76, 2027-01-02)

- **I-167 Friends where Following has nothing new, and the Invite button.** The
  owner, of the web's Friends on a phone: the button at the top right "doesn't
  make any sense", and where Following is empty or has nothing new "maybe it
  defaults to showing All?". The web does both now (the front matter). The app
  has the same two: `InviteMenu` behind a person and a plus, and `FriendsView`
  opening on the scope it kept. Options: (a) left so; (b) the port: `Invite` as
  one labelled button that presents the share sheet, and the stand-in with its
  line, `quietFollowing` and its words in TrackerKit beside `FriendsFeed`, held
  by a fixture. **Default: (a)**, until it can be built and seen on a Mac; (b)
  is what the owner asked of the web. Touches 13 §2.1 to §2.3, §2.5, 06.

**New artists and New albums** (web D-45's 11, web plan P20.7, 2027-01-01)

- **I-200 The web suggests New artists and New albums, and the app
  doesn't.** Two more rows under From your other apps on the web, in first
  run and in New tracker, for an account with recent teal.fm plays or
  Rocksky scrobbles: each makes a number tracker counting the names in those
  plays the first time each shows up (the front matter has the fields).
  Options: (a) carry it: two entries in `AppSuggestions.catalogue`, a
  metric on `Entry` and a field on `Source`, two more cases of
  `AppSuggestion.Key` (and every `switch` over it), a reading that counts
  different names through `Connections`' own counting, `unitFor` over a count
  of new values with `artists` and `albums` in the three sources' `units` (the
  web reads "1 artist" since it has them; the app "1 artists"), `tracked` by the way
  of counting and the field, the web's `sameIdea` where `FirstRunState`
  filters More ideas, and, in `export-trackerkit-data.mjs`'s first-run
  scenarios, plays that name artists and albums, so `Fixtures/first-run.json`
  holds the web's answers for them; (b) leave the app with six. **Default:
  (a)** when a session next carries the web's changes, built and seen on a
  Mac; (b) until then. Touches 05, 11, 12.

**A group's members** (web spec §10.77, 2027-01-02)

- **I-169 A long list of members.** In a group of 168 the web's page put
  everyone over its rules and Run the group; it now shows five, whoever runs
  the group first, and See all opens the whole list with a search. The app's
  two pages (`AtGroupParts.swift`, `GroupPageView.swift`) list everyone, so
  they have the same fault. Options: (a) left so; (b) the port: five rows, See
  all, and a `Members` screen with the system's search field over the same
  rows, its rules from the web's `utils/groupMembers.js`; and Waiting to join
  the same way, three rows and a screen of everyone. **Default: (a)**,
  until it can be built and seen on a Mac; (b) is what the owner asked of the
  web. Touches 13. I-167 and I-168 were left to the web's branches open that
  day.

**Won by the longest streak** (web D-67, web spec §10.79, 2027-01-02)

- **I-170 A challenge won by the longest streak, or by the weeks that count**
  (web D-67, spec §10.79, `sql/039`). On the web a challenge with a streak goal
  says how it is won (`winBy`, `run` or `periods`, new and optional on the
  challenge lexicon) over days, weeks or months, scored by
  `utils/challengeStreaks.js`; a yes or no won that way counts with any
  tracker; an ended one says who won and can be done again. The app's port
  (06) still ranks a streak by the days logged, a No among them, keeps `winBy`
  without acting on it, and now that `sql/039` is in shows that view's `days_logged` on a public
  board beside the web's longest run: the same challenge, two different
  standings. Options: (a) left so; (b) the port: `ChallengeStreaks.swift` in
  TrackerKit, held to the web's file by a fixture, read by `Groups`,
  `ChallengeView` and the boards, then the create step, the Join sheet's last
  card and Do it again. **Default: (a)**, until it can be built and seen on a
  Mac; (b)'s rules, without the screens, should go first, since they decide
  who is ahead. Touches 03, 06 §3, 13. I-168 was left to the web's branch open
  that day.

**Updates** (web plan P42, web D-68, web spec §6 and §10.80, 2027-01-02)

- **I-171 The news about the app.** On the web since 2027-01-02 (the owner:
  "some sort of system … by which I'm able to send out announcements about new
  features and things added to the app … in everyone's notifications"): a page
  at `/updates`, each update a public record in the app's own account, a row in
  everyone's Notifications, and writing them for whoever has that account signed
  in on their device. The app has none of it: someone using only the app hears
  of nothing. Options: (a) left so; (b) reading them: `News` in TrackerKit held
  to `utils/news.js` and `utils/markdown.js` by fixtures, the page, one update and
  the row in Notifications, with writing left to the web; (c) writing them too,
  which needs the step-up the app doesn't have (I-161 says the same of
  feedback). **Default: (a)** until the web's has met real use, then (b): the
  records are public and the read needs no sign-in, so it is small. An update
  about the web alone would then show here too, so each would have to say which
  app it is about. Touches 02, 06, 12, 13.
- **I-174 The app's own side, and how much the app is used.** On the web since
  2027-01-02 (the owner: "improve the admin side of the app … a little dashboard of
  trackers that are basically like internal trackers"): one Admin row in Settings
  in place of Moderation, Groups we host and People with full access, its page with
  a row for each,
  and for an admin eight tiles of usage, each with a page of its own. The app keeps
  its Moderation row and has neither the page nor the figures; its own opens are
  counted, since it asks `/oauth/session` as the web does. Options: (a) left so;
  (b) the Admin row and page, `UsageModel` in TrackerKit held to `utils/usage.js`
  by fixtures, the tiles drawn by the board's and a measure's page by
  `TrendsSection`'s port, which the app doesn't have (I-149). **Default: (a)** until
  the owner says otherwise. Touches 03, 13, 28.

- **I-172 Trackers that count records naming you** (web D-69, spec §10.81).
  On the web From another app can count the records in other people's accounts
  that name you, asked of Microcosm's public index: New followers and Mentions
  are ideas, and See what else names you lists the rest. The app counts none of
  them (C-334): one made on the web shows its days here and catches up only in
  a browser. Options: (a) left so; (b) the port: `LinkSources.swift` in
  TrackerKit held to `utils/linkSources.js` by a fixture, the index's client,
  the picker's two groups and the two ideas, and the privacy label looked at
  again. **Default: (a)**, until the web's has been used with a real account.
  Touches 03, 05 §2.21, 11, 12 §10.9.

**The groups on our own host** (web D-70, web spec §10.82, 2027-01-02)

- **I-173 Groups we host** (web D-70, spec §10.82). Settings on the web has a
  page for a moderator or an admin with the groups on our own group host and how
  many people are in each. Options: (a) not in the app, as People with full
  access isn't (I-156); (b) the page and its row, over `GET
  /api/admin/groups`, with `hostedGroups.js` ported and held by a fixture.
  **Default: (a)**: it is for a few people looking after the host, who have the
  web. The privacy policy's words the app opens are the web's. Touches 13.

**Which Bluesky app things open in** (web D-72, web spec §10.84, 2027-01-02)

- **I-175 A Bluesky app to open things in.** On the web since 2027-01-02 (the
  owner: "a pre-built list of client options that we curate, as well as a setting
  that would allow someone to choose their default"). The app opens bsky.app, which
  the Bluesky app takes over where it is installed, and keeps the account's pick
  (`bskyApp`) without acting on it. Options: (a) left so; (b) the web's: the list,
  the row and the three places, with the seven apps' addresses for a profile, a
  post and a draft written in TrackerKit and held to the package by a fixture, and
  their marks as assets. **Default: (a)**, until the web's list has been used and
  the owner has settled which apps are on it. Touches 06, 12, 13.

**Who may start a group** (web D-73, web spec §10.85, 2027-01-02)

- **I-176 How far along someone is toward a group on the app's host** (web D-73,
  spec §10.85). On the app's own host someone who doesn't support the app may
  have one group, after logging on seven different days, and a supporter five.
  The server decides, in every app, so the iOS app is held to it with nothing
  built: a start refused answers `NoGroupRoom`, and the app says the server's
  own words, which give the days so far (`AtGroups.errorWords`). The web also
  asks `GET /groups/room` as New group opens and shows "4 of 7 days" in place of
  the form, and its Support sheet has the point "Start up to 5 groups, with no
  wait". Options: (a) left so: the form is filled in before the refusal is
  read; (b) the port: `GroupRoom.swift` over `groupRoom.js`, held by a fixture,
  `NewAtGroupState` showing it in place of the form, and the point in the Support
  sheet from the status's `groups`. **Default: (a)**, until it can be seen on a
  Mac. Touches 03, 13 §6.7, 24.

**So many times a month** (web D-74, web spec §10.86, 2027-01-02)

- **I-177 A yes or no to do so many times a week, a month or a year.** On the web
  since 2027-01-02 (the owner, of a tile at "0 month streak" with the goal 4 times a
  month: it "should be better like reflect the current state of it") its tile, page,
  rows and check-in card say "0 of 4 this month" over a slot for each time. The app
  says the streak of whole periods, over the week's days. Options: (a) left so; (b) the
  web's, with `timesGoal.js` ported and held by a fixture, in the widgets too.
  **Default: (a)** until it can be built and seen on a Mac, then (b): the two apps
  say different figures of the same tracker until then. Touches 04, 05, 11, 21.

**The emoji and colour follow the name** (web D-77, web spec §10.89, 2027-01-02)

- **I-179 New tracker picks the emoji and colour.** On the web typing "Guitar"
  puts 🎸 on the button and turns the colour Plum, a pick by hand of either is
  kept, and one press in the emoji sheet uses an emoji. The app's New tracker
  still holds Next until an emoji is picked, and its sheet has Use. Options: (a)
  left so; (b) the web's: `wornMark` and `pickMark` ported beside `TrackerMark`
  (the word list is in the core already, for first run), the draft's picks kept
  apart, and the sheet's one tap. **Default: (a)**, until it can be built and seen
  on a Mac; (b) is what the owner asked of the web. Touches 05 §2.7.5, 12.

**Inviting friends** (web D-78, web spec §10.90, 2027-01-02)

- **I-180 Inviting friends in the app.** On the web an invite is to the app, a
  challenge or a group, with a card of its own, and friends who use the app earn
  months as a supporter. Options: (a) as it is: the app shares `/?ref=` links
  and asks in first run's profile step, and someone who earned their support is
  told so (C-338); (b) the whole of it: the sheet, the card on Friends and You,
  the invite's address as a universal link (AASA), the question first, and
  `utils/invites.js`, `inviteTargets.js` and `inviteLink.js` ported and held by
  fixtures. **Default: (a)** until the web's has been used for a while (plan
  P52.6). Support earned this way is time given, not sold, so nothing of it goes
  through StoreKit; whether App Review reads it as an incentive to share the app
  (3.2.2) is to be looked at before (b) ships. Touches 11, 12, 13 and 24.

**Trackers dragged into your own order** (web D-80, web spec §10.92, 2027-01-02)

- **I-181 Your own order, and dragging.** On the web since 2027-01-02 (the owner:
  "I'd like to be able to drag trackers to reorder on there also"). An order made
  there for an area or a check-in shows in the app, which reads both; one made for
  the trackers in neither doesn't, since it is their `position`, which the app keeps
  and doesn't read. Options: (a) left so; (b) reading it (`byPosition` in
  `BoardGroups`, in the core and testable on Linux); (c) that and the drag, with the
  system's own reordering, and `positionsFor` ported for what it writes. **Default:
  (a)** until a session takes it up; then (c), and (b) first if there is no Mac.
  Touches 05, 12.

**Which publications count** (web D-79, web spec §10.91, 2027-01-02)

- **I-182 Picking which publications count.** On the web since 2027-01-02 (the
  owner: "I want my tracker to only count blog posts that are for a specific
  publication … also optionally allow people to have it be across multiple
  publications"). The app counts by the pick and says it (C-339). Options: (a) left
  so, a pick made and changed on the web; (b) the web's: two choices and the list of
  publications in From another app and New tracker, with `publicationChoices` ported
  and held by a fixture, and the two reads it makes. **Default: (a)**, until the
  web's has been used with a real account. Touches 03, 05, 12.

**Community challenges** (web D-81, web spec §10.93, 2027-01-02)

- **I-183 The challenges the app hosts.** On the web the public challenges in the
  app's own account are for everyone: a page of their own, a Community section on
  Groups and challenges, the featured card on Friends and a line in
  Notifications. Options: (a) as it is: the app opens, joins and ranks one as any
  public challenge, and says "Public challenge"; (b) the whole of it:
  `utils/community.js` and `communityView.js` ported and held by fixtures, the
  read and its store, the page, the section, the card and the line; (c) the word
  alone on a challenge's page, from its address. **Default: (a)** until the web's
  first one has been run. Showing what a challenge is about on its page is worth
  carrying first: the record has it and the app can already edit it. **A target
  reached together** (web D-81 §14: `sharedTarget` on the challenge record, a
  total in place of your rank, nobody the winner) comes with it: until then this
  app reads such a challenge as a race for the most, its goal being that, with
  a leader and a winner, and never writes the field nor drops it
  (`ChallengeValue.sharedTarget`). Touches 11 and 13.

**Coffee** (web D-82, web spec §10.94, 2027-01-02)

- **I-184 Coffee kept in Arabica.** On the web since 2027-01-02 (the owner: "nicer
  fuller support for tracking coffee via the same framework and lexicons as"
  Arabica). In the app a Coffee tracker is one that fills itself in: its days and
  its goal are right, and there is no page of brews and no sheet. Options: (a) left
  so; (b) the web's: `coffee.js` and `coffeeEdit.js` ported and held by fixtures,
  beside `Library` (14), with the page's three lists, the three sheets and the
  permission asked at the first save. **Default: (a)**, until the web's has written
  to a real account. Touches 05, 12, 13, 14.

**What each tap of a count adds** (web plan P7.23, web spec §10.95, 2027-01-02)

- **I-185 A goal typed as a step, and a plus with no Undo.** On the web since
  2027-01-02, after somebody's feedback. The app has both faults: its stepper is
  beside Unit in the details (`TrackerSettings/InputFields.swift`), and a count's
  button in a row (`Shared/OneTapViewModel.swift`), on a tile
  (`Trackers/BoardTileView.swift`) and on its page
  (`Tracker/TrackerPageViewModel.swift`) calls `stepCounter` and says nothing.
  `TrackerStore.logNow(_:)` has the toast and the Undo already, for the sheet behind
  the plus. Options: (a) left so; (b) the web's, both parts. **Default: (b)** at the
  next session that touches the app, the Undo first. Touches 11, 12.

**A sheet opens with the keyboard down** (web plan P7.24, web spec §10.96, 2027-01-02)

- **I-186 The fields that still take focus as their sheet opens.** On the web since
  2027-01-02 none does on a touch device (the owner, over New board: the keyboard
  "covers the sheet initially"). The web's reason is the web's: its sheet stays at
  the foot of the screen, under the keyboard, where the system moves the app's above
  it. Options: (a) left so, the exceptions of 10 §8.1 as they are; (b) the web's,
  with the keyboard waiting for a tap in every sheet. **Default: (a)**, until the
  owner has seen New board on a phone in the app. Touches 10, 11, 12, 14.

**A group's address checked as it is typed** (web D-83, web spec §10.97, 2027-01-02)

- **I-187 A check or a cross by the address.** On the web since 2027-01-02 (the
  owner: "more visual and have a check or x maybe if it's available"). The app's New
  group says what the handle would be, and the refusal once Make is pressed. Options:
  (a) left so; (b) the web's: `addressView` ported and held by a fixture, the field's
  mark, and the refusal at its own field. **Default: (b)** at the next session that
  touches the app on a Mac. Touches 13.

**Sharing one tracker or one log** (web D-44, web spec §10.98, 2027-01-02)

- **I-190 Personal care among the ideas.** On the web since 2027-01-02 (asked for on the
  feedback board): a 24th group of ideas, seven of them new, and an area template
  `care`. `export-trackerkit-data.mjs` leaves them out (`isCare`). Options: (a) left out;
  (b) the web's: the exporter's filter goes, `AreaTemplates.areas` gains `care`, and the
  tests' counts move (23 groups, 159 presets). **Default: (b)** at the next session
  that can build the package. Touches 05, 11.
- **I-188 Share behind the three dots.** On the web since 2027-01-02 (the owner: "you
  should be able to tap 3 dots on entries and trackers and stuff to share a link to that
  specific entry, log, or tracker"). Options: (a) left out; (b) the web's, as a
  `ShareLink` in the same menus over `recordShare.js`'s rules, held by a fixture.
  **Default: (b)** at the next session that touches the app on a Mac. Touches 12, 13.
- **I-189 Names and pictures where they were missing.** On the web since 2027-01-02
  (the owner, on the feedback board). The app has the same gaps: its replies, notes,
  standings and Home's strip draw initials, and someone else's tracker says `Someone
  else's tracker` signed in. Options: (a) left so; (b) the web's (web spec §10.100).
  **Default: (b)** at the next session that touches the app on a Mac. Touches 11, 12, 13.
- **I-191 Feedback behind the plus.** On the web since 2027-01-02 (the owner, on the
  feedback board): Send feedback is the last of what the plus can start, and its form
  leads to the board. The app has no feedback board (I-161), so its sheet keeps its four,
  and `export-trackerkit-data.mjs` leaves the entry out of `add-sheet.json`. The web's
  buttons are a word each too (`startItems`' `word`), Tracker across the first row and the
  rest in one under it; the app's keep the whole names, two to a row. Options: (a)
  left out; (b) with I-161, whichever way that goes: the entry opens the same thing as the
  `Feedback` row. **Default: (b)**, so no entry until I-161 is carried; the words and the
  two rows at the next session that touches the app on a Mac. Touches 11, 12.

**Numbers that name no question**

- **I-65, I-67, I-69 and I-72.** 06's, 07's, 08's and 09's reconcile logs
  name these numbers only as the next free ones ("the next would be …",
  "the next stay …"), and the fold numbered them; they keep their numbers
  so every reference resolves, as C-155, C-167, C-176 and C-187 do in §7.
  06 asks I-63 and I-64, 07 I-66, 08 I-68, and 09 I-70 and I-71.

---

## Review notes

**Feedback behind the plus (2027-01-02; web plan P50.5, web spec §10.101).** §8: I-191
new. The exporter leaves the web's fifth start out, so no fixture changed. No Swift
changed or was compiled. The next free numbers are 337 for a ruling (338 and 339 are
taken) and 192 for an owner question.

**Names and pictures where they were missing (2027-01-02; web plan P7.25).** The front
matter says what the web changed. §8: I-189 new. No Swift changed or was compiled. The
next free numbers are 337 for a ruling (338 and 339 are taken) and 190 for an owner
question.

**A group or a circle (2027-01-02; web D-84, plan P58.1 and P58.2).** The front matter
says what the web changed. §7: C-336 new; C-294, C-301 and C-302 are the web's too now.
§8: nothing new. The core was built and its tests run on Linux; the screens were only
parsed. The next free numbers are 337 for a ruling (338 and 339 are taken) and 189 for an
owner question.

**Personal care among the ideas (2027-01-02; web plan P34.7).** §8: I-190 new (I-189 is
another branch's of the same day). The exporter leaves the group out, and wrote seven
more names in `tracker-marks.json`, whose marks come from words the list had. No Swift
changed or was compiled. The next free owner question is 191.

**Sharing one tracker or one log (2027-01-02; web D-44, plan P19.7).** The front matter
says what the web changed. §8: I-188 new. No Swift changed or was compiled. The next
free numbers are 336 for a ruling (338 and 339 are taken) and 189 for an owner question.

**A group's address checked as it is typed (2027-01-02; web D-83, plan P57.1 and
P57.2).** The front matter says what the web changed. §8: I-187 new. No Swift changed
or was compiled. The next free numbers are 336 for a ruling (338 and 339 are taken)
and 188 for an owner question.

**Coffee (2027-01-02; web D-82, plan P56.1 to P56.3).** §7: nothing new. §8: I-184
new, clear of an open pull request's I-183. The exporters leave it out and
were run: `tracker-marks.json` has one more name. No Swift changed or was compiled.
The next free numbers are still C-336 for a ruling and I-186 for an owner question
(183 is the community challenges').

**A sheet opens with the keyboard down (2027-01-02; web plan P7.24).** The front
matter says what the web changed. §7: nothing new, C-202 as it was. §8: I-186 new. No
Swift changed, and no exporter reads what did. The next free numbers are still 336 for
a ruling, and 187 for an owner question.

**What each tap of a count adds (2027-01-02; web plan P7.23).** The front matter says
what the web changed. §8: I-185 new, taken clear of the open pull requests (183 and
184 are theirs). No Swift changed, and the exporter was run and wrote nothing. The
next free numbers are 336 for a ruling (338 and 339 are taken) and 183 for an owner
question; with those pull requests in, 186.

**Trackers dragged into your own order (2027-01-02; web D-80, plan P54.1 and
P54.2).** The front matter says what the web changed. §8: I-181 new. The model reads
and keeps `position` (01 §2.3, §4.5 and §4.6), which `LexiconFixtureTests`,
`LensRoundTripTests` and `KindsTests` ask for, and `copyTracker` leaves it out of
every copy (02 §2.15). The exporter was run and wrote nothing. The next free numbers
are 336 for a ruling (338 and 339 are taken) and 183 for an owner question (164,
165, 168 and 178 are free).

**Which publications an articles tracker counts (2027-01-02; web D-79, plan P53.1 to
P53.3).** §7: C-339 new; §8: I-182 new; 01 §2.2, 05 §2.21. The front matter says what
the web changed. Both were taken clear of
the open pull requests: the next free numbers are still 336 for a ruling (338 and
339 are taken) and 181 for an owner question (182 is taken).

**Community challenges on the web (2027-01-02; web D-81, plan P55).** §8: I-183
new. §7: nothing. `Terms.policyDate` is January 6, 2027, and
`export-trackerkit-data.mjs` was run with Node 22 and wrote `terms.json`.
`ChallengeValue` keeps `sharedTarget` (D-81 §14), with its lens in the lexicon
tests. Nothing else in the app changed; the package was built and its record
tests run on Linux, and the app wasn't compiled. The next free numbers are
C-336 (338 and 339 are taken) and I-186.

**The plus in the tab bar (2027-01-02; web D-76, plan P50.1 and P50.2).** Built
in both apps together, this one on Linux. §7: C-335 new. §8: nothing new. 11
§2.3, §2.8 and §3.2 and 12 §2.2 were brought in line, and 11 §2.20 is the sheet's.
`export-trackerkit-data.mjs` was run with Node 22 and wrote `Fixtures/add-sheet.json`
and its line in the fixtures' `README.md`. The package was built and tested; the app
was only parsed. The next free numbers are C-336 and I-181.

**Inviting friends (2027-01-02; web D-78, plan P52.1 to P52.4).** §7: C-338 new.
§8: I-180 new. `SupportReading.Via` has a third word, `invites`, with the web's
words for it; `limits.json` and `terms.json` were written again
(`Terms.policyDate` is January 5, 2027) and so was the preview's table
catalogue. Written on Linux: the core built and its suites for support, limits
and the terms run there; no app file changed. 338 was taken clear of the
open pull requests: the next free numbers are still 335 for a ruling, and 181 for
an owner question.

**The emoji and colour follow the name (2027-01-02; web D-77, plan P51.1 to
P51.3).** The front matter says what is carried: first run's typed ideas, in the
core. §8: I-179 new. New: `Util/Trackers/TrackerMark.swift` and
`Resources/tracker-words.json`; `FirstRun.ideaMark`; first run's setup step draws
its swatch in that colour. The exporter was run (the resource and
`tracker-marks.json`, which gained `marks`, `markColours` and a typed idea's
`color`). The next free numbers are 335 for a ruling and 180 for an owner
question (164, 165, 168 and 178 are free).

**So many times a month (2027-01-02; web D-74, plan P48.1).** The front matter says
what the web changed and that none of it is carried. §8: I-177 new. The exporters
were run and wrote nothing. No Swift changed. The next free numbers are 335 for a
ruling and 178 for an owner question (164, 165 and 168 are free).

**Who may start a group (2027-01-02; web D-73, plan P47.1 to P47.4).** §8: I-176
new; nothing of the web's screen is carried. One Swift file changed:
`AtGroups.errorWords` says the server's own words for `NoGroupRoom`, and has words
for `GROUP_ROOM_READ_FAILED`, `Couldn’t check whether you can start a group. Try
again in a minute.`, as `atgroups.js#groupErrorWords` does (13 §6.7).
The privacy policy and the terms say a line each; `POLICY_DATE` is January 4,
2027 already. The exporter was run with Node 22 and wrote `fixture-catalogues.json`,
for `sql/041`'s table and column. The next free numbers are 335 for a ruling and
177 for an owner question (164, 165 and 168 are free).

**Which Bluesky app things open in (2027-01-02; web D-72, plan P46.1 and P46.2).**
The front matter says what the web changed and that none of it is carried. §8:
I-175 new. The model reads and keeps `bskyApp` (01 §2.7 and §4.7), which
`LexiconFixtureTests` and `LensRoundTripTests` ask for. No exporter was run (none
reads what changed). The next free numbers are 335 for a ruling and 176 for an
owner question (164, 165 and 168 are free).

**Trackers that count records naming you (2027-01-02; web D-69, plan P43.1 and
P43.2).** §7: C-334 new; §8: I-172 new; 01 §2.2. The web's From another app counts
records in other people's repos too; here one is left alone. What the specs
quote that changed: `connectionForm.js` and `connection.js` take a whole connection
where they took a collection (`knownSource`, `sourceOf`, `sourceName`,
`chooseSource`), its picker is in two groups, and New tracker's line under From
another app is "Logs itself: new followers, Bluesky posts, songs played", where the
app keeps "Logs itself from Bluesky posts or teal.fm plays". The privacy policy
says what the index is asked, so `POLICY_DATE` is January 4, 2027
(`Terms.policyDate`; `TERMS_VERSION` unchanged). Three ideas in Online have another
of the seven colours. The exporters were run with Node 22: the presets, their
fields, the marks and the terms changed.
The next free numbers are 335 for a ruling and 174 for an owner question (164,
165 and 168 are free).

**Groups we host (2027-01-02; web D-70, plan P44.1 to P44.3).** A page in the
web's Settings for moderators and admins; none of it is carried. §8: I-173 new.
`Terms.policyDate` is January 4, 2027, the day the policy's line about it takes
effect, and `terms.json` was written again. No other Swift changed. No ruling
was added.

**Challenges won by the longest streak (2027-01-02; web D-67, plan P41.1 to
P41.3).** The front matter says what the web changed and that none of it is
carried. §8: I-170 new. One Swift file changed, and only the sample account
reads it: `PreviewAppView` scores the public board as the web's harness does
now (`sql/039`: the longest run, or the periods that count; `rank_by` always
`total`), since `PreviewWorldTests` holds the two to each other. The exporters
were run with Node 22 and wrote the two preview worlds, `fixture-default.json`'s
list of variants and a new `fixture-streaks.json`. The model reads and keeps
`winBy` since (01 §2.5, §4.5 and §4.7: `ChallengeWinBy`), and does nothing with
it: without it `LexiconFixtureTests` and `LensRoundTripTests` failed on `main`.
The next free numbers are 334 for a ruling (moderators' controls took 325 to 329,
the iPhone app's speed 330 to 333) and 171 for an owner question (164, 165 and 168
are free).

**A start for Apple Health (2027-01-01).** §7: C-333 new. 20 §5.4 and Copying, and 02
§3.9, say it. No fixture changed.
The next free numbers are 329 for a ruling and 170 for an owner question.

**A launch on the saved session (2027-01-01; the web at `c8fe5884`).** §7: C-332
new. 03 §2.2, §2.8.2 and §3.4, 02 §2.4, §2.23 and §3.9, 11 §2.1 and 12 §1.5, §2.2 and
§2.7 say it. No fixture changed.

**How an account is read and kept (2027-01-01; the web at `c8fe5884`).** §7: C-330
and C-331 new. 02 §1.3, §2.5 and §2.10 and
03 §2.2, §2.8.1, §3.3, §3.5a and §3.8 say it. 01 §4.2 and 02 §3.6: how this
device's copy is written, and when not. 02 §2.11: a source read once for every
tracker that counts it. 02 §1.17 and §2.23a, 03 §2.8.17, 13 §6.10 and 14: who is in
a group, and a save's count. §3.2 and §4: the files. Built and tested on Linux, the
app's one line (`AtGroupRoleSheets.swift`, a role's count left blank until it is
known) only parsed, and no time here is a phone's.

**Friends opens on All (2027-01-02; web D-65, web plan P39.1).** The front
matter says what the web changed and that none of it is carried. §8: I-167
new. No Swift changed, and no spec: 13 §2 describes what the app does.
`export-trackerkit-data.mjs`, `export-tokens.mjs` and `export-collation.mjs`
were run with Node 22 and wrote nothing. The next free numbers are 325 for a
ruling and 170 for an owner question (164, 165 and 168 are the open branches'
to take).

**People waiting to join a group (2027-01-02; web plan P7.20).** The front
matter's paragraph on a group's members and I-169 say it with them; not
carried. No Swift changed, and the three exporters wrote nothing.

**A group's members (2027-01-02; web plan P7.19).** The front matter says what
the web changed and that none of it is carried. §8: I-169 new. No Swift
changed, and no spec: 13 describes what the app does. The three exporters were
run with Node 22 and wrote nothing. The next free numbers are 325 for a ruling
and 170 for an owner question (164, 165, 167 and 168 are the open branches' to
take).

**New artists and New albums (2027-01-01; web D-45's 11, web plan P20.7).**
The front matter says what the web changed and that none of it is carried.
§8: I-200 new, taken clear of the open pull requests (`main` gave away each lower
number it had while it waited).
No spec is edited: 05 §2.28a describes what the app does,
which is the web before this. `export-trackerkit-data.mjs` was run and wrote
nothing (143 files: the first-run oracle's plays name no artist or album),
and no Swift changed or was compiled.

**Times of day, 12-hour or 24-hour (2027-01-01; web D-64, plan P38.1).** The
front matter says what the web changed and that none of it is carried. §8:
I-163 new. No Swift changed. The exporters were run with Node 22 and wrote
one line: `workout-import.json` names where its block sits in
`check-workout-import.mjs`, five lines further down now. `LexiconFixtureTests` and `LensRoundTripTests`, which hold the app's
lenses to every lexicon field, name `timeFormat` beside the fields of the
same day the app doesn't read (`precision`, `tile` and others), for which they
failed before it; the model has read all three since later that day. The next free numbers are 325 for a ruling and 167 for an
owner question (164 and 165 are free too).

**You is your profile (2027-01-01; web D-63, web plan P37.1).** The front
matter says what the web changed and that none of it is carried. §8: I-166
new. No Swift changed, and no spec: 13 §13.2 describes what the app does.
`export-trackerkit-data.mjs`, `export-tokens.mjs` and `export-collation.mjs`
were run and wrote nothing. The next free numbers are 325 for a ruling and
167 for an owner question (162 to 165 are the open branches' to take).

**The ideas (2027-01-01; web D-60).** The front matter says what the web
changed; §7: C-324 new. Carried in full, on Linux. The core: `YearGoal`,
`PresetGoal` and `PresetNotes` are new, and the catalogue, the chips, the
kinds' ideas and the templates follow the web, every expectation from
`ideas.json` or a run of the web's modules; the package's suite passed but
for the four `TypedNumberTests` issues Linux always has, and over `main`
merged in it has 30 more that are `main`'s own: the lexicons' `precision`
(web D-54, I-155; 13) and `tile` (web D-58, I-159; 17) have no lens yet,
which `LexiconFixtureTests` and `LensRoundTripTests` say. The app: the chip's
second line (`ChipToggle`'s `sub`), More ideas as group chips
(`IdeasStepView`), the line under a pick (`SetupStepView`) and New tracker's
ideas (`NewTrackerSteps`) were written and parsed (`swiftc -frontend
-parse`), never built, run or seen, and `FirstRunViewModelTests`,
`NewTrackerViewModelTests`, `ChoosingTests` and the UI tests have not run
against them. `first-run-writes.json` and `new-tracker-writes.json` were
pressed through the web's harness again. The typed idea the tests and the
preview use is "Language drills", since "Language practice" is now one of
the catalogue's. It was written as C-320 and the web's D-52; `main` took
C-320 to C-322 and D-52 to D-59 while it was built, so both were renumbered
as they met, the web's three times and the ruling twice. The next free numbers are 325 for a ruling and
161 for an owner question.

**“Not in a check-in” alone has no heading (2027-01-01; web spec §10.68).**
The front matter says what the web changed and what was carried. §7: C-323
new; no owner question. 05's `checkinGroups` and 12 §1.3 say the rule where
they quote the web. `export-trackerkit-data.mjs` was run and wrote nothing
(144 files): no exporter reads `checkinGroups`. The package's suite was run
on Linux; no file of the app changed. The next free numbers are 324 for a
ruling and 161 for an owner question.

**The consistency pass's Low findings (2027-01-01; web plan P7.11, web spec
§10.66).** The front matter says what the web changed, what the specs quote
of it, and that none of it is carried. §8: I-160 new (written as I-151,
then I-152, I-153, I-155, I-156 and I-158: `main` gave each away while this
was built and up, to a yearly goal, to Home with none to log by hand, to
first run's check-in row, to how precise a measured tracker is, to full
access without paying and to challenges of nearly any kind, and I-154 to a
card leaving the feed, I-157 to Friends and Bluesky follows and I-159 to how
a tile is drawn). 11 §9 says where the web's first-run
top row now differs. `export-tokens.mjs`, `export-trackerkit-data.mjs` and
`export-collation.mjs` were run and wrote nothing. The package's suite was
run on Linux (the web plan's session log has what it showed);
`FirstRunBar.swift`, whose comment changed, was only parsed.
The next free numbers are 323 for a ruling and 161 for an owner question.

**How a tile is drawn (2027-01-01; web D-58, plan P32.1 and P32.2).** The
front matter says what the web changed and that none of it is carried. §8:
I-159 new. No Swift of the app or the core changed; `PreviewWorldTests` counts
one sample world more, and the core's preview tests were run over it on Linux.
The next free numbers are 323
for a ruling and 160 for an owner question.

**Challenges of nearly any kind (2027-01-01; web D-57).** The front matter
says what the web changed. Only the preview's index
(`PreviewAppView.leaderboard`) and the template's `connection` property are carried; `export-trackerkit-data.mjs` was run and wrote
four files. §8: I-158 new. The next free numbers are 323 for a ruling and 159
for an owner question.

**Bluesky follows from Friends, and a profile that isn't here yet
(2027-01-01; web plan P29.1 to P29.3).** The front matter says what the web
changed and that none of it is carried. §8: I-157 new. No spec is edited:
03's `loadBskyFollows` and 13 §2.11 describe what the app does, which is the
web before this. `export-trackerkit-data.mjs` was run (141 files, 4 written:
the harness's new person and variant, above; 142 files and none written
over the merge with `main`), and `PreviewWorldTests`' count
of worlds moved with it (94); the package's suite passes on Linux but for
the four `TypedNumberTests` issues, and nothing of the app was compiled.
I-157 was written as I-152, then I-154, I-155 and I-156: `main` gave them
to Home (with I-153), the feed's card, a tracker's precision and full access
without paying (with C-322) while this was built and up. The next free
numbers are 323 for a ruling and 158 for an owner question.
**Full access without paying (2027-01-01; web D-55, plan Phase 30).** The
front matter says what the web changed and what is carried. §7: C-322 new.
§8: I-156 new. 24 §3.6 and §8.3 say the two new sources. The next free numbers
are 323 for a ruling and 157 for an owner question.

**How precise, and whole numbers (2027-01-01; web D-54, plan P8.8 and
P7.15).** The front matter says what the web changed and that none of it is
carried. §8: I-155 new (written as I-152, then renumbered: `main` gave that
and the next two away while this was built). `export-trackerkit-data.mjs` was
run and wrote nothing, and no Swift changed or was compiled. The next free
numbers are 322 for a ruling and 156 for an owner question.

**Today on a board tile (2027-01-01; web spec §10.60).** The front matter
says what the web changed and what is carried: 05 (`tileModel`'s yes or no,
New tracker's preview, the sample rows), 10 (the CSS table, MiniBars,
MiniLine, DayBoxes, Tile, Ledger, the gaps), 11 (the landing's sample) and
12 (§4.4's tiles, the preview) say the new words and sizes. No ruling and no
owner question: the next free numbers stay 322 and 155.

**A card that leaves the feed (2027-01-01; web plan P7.13, web spec
§10.59).** The front matter says what the web changed and that none of it
is carried. §8: I-154 new (written as I-151, then I-152, then I-153: `main` gave them to
This year, Home's empty state and first run's check-in row while this was built). 13's More menu on your own card says it where it
quotes the web. `export-trackerkit-data.mjs` was run and wrote nothing, and
no Swift changed or was compiled. The next free numbers are 322 for a
ruling (C-320 is Trackers grouped by area and C-321 first run's check-in
line, both merged meanwhile) and 155 for an owner question.

**Who can see a check-in, on first run's last step (2027-01-01; web spec
§10.48).** The front matter says what the web changed and what is carried.
§7: C-321 new (written as C-320, which `main` gave to Trackers' grouping
while this was built). §8: I-153 new (written as I-152, which `main` gave
to Home's state). 11 §9.3 says the line's new condition and
Books' reason where it quotes the web. `export-trackerkit-data.mjs` was run
and wrote `first-run.json` and the fixtures' `README.md` (140 files, 2
written). The next free numbers are 322 for a ruling and 154 for an owner
question.

**Trackers grouped by area (2027-01-01; web D-53).** The front matter says
what the web changed and what was carried. §7: C-320 new; no owner question
(what the web leaves open, that it doesn't keep the choice, the app doesn't
share: its scene keeps it). 12 was brought in line (§1.2, §1.3, §2.2).
`export-trackerkit-data.mjs` was run and wrote `trackers-grouping.json`
(new) and the fixtures' README; `export-tokens.mjs` and
`export-collation.mjs` read nothing that changed. The package's suite was
run on Linux; the app's files and tests were only parsed. The next free
numbers are 321 for a ruling and 153 for an owner question (I-151 is the
web's This year, I-152 its Home with none to log by hand).

**Home with trackers and none to log day by day (2027-01-01; web plan
P7.12).** The front matter says what the web changed and that none of it is
carried. §8: I-152 new. 11 §3.2 says it where it quotes the web's `Your
projects` row. `ios/Tools/preview-fixtures.mjs` leaves the harness's
`only:<names>` out of the variants it writes a fixture for;
`export-trackerkit-data.mjs` was run and wrote nothing (140 files), and no
Swift changed or was compiled. The next free numbers are 320 for a ruling
and 153 for an owner question.

**This year in a goal's Counts (2027-01-01; web plan P9.4).** The front
matter says what the web changed and that none of it is carried. §8: I-151
new (written as I-150, which `main` gave to the consistency pass while
this was built). 04 §2.9 and 12 §10.6 and §13 say it where they quote the web.
`export-trackerkit-data.mjs` was run and wrote nothing (140 files, over the
merge with `main`), and no Swift changed or was compiled. The next free numbers are 320 for a ruling
and 152 for an owner question.

**The web's consistency pass (2027-01-01; web spec §10.56).** The front
matter says what the web changed and the three things carried. §8: I-150
new, with the twelve drawings not carried (written as I-146, then I-147,
I-148 and I-149: `main` gave each away while this was built, to the Support
card, to Search and commands, to what the private space keeps and to Trends
and Insights, so it was renumbered at each merge).
`export-trackerkit-data.mjs` and `export-tokens.mjs` were run. The package's
suite was run on Linux; the app's three touched files were only parsed. The
next free numbers are 320 for a ruling and 151 for an owner question.

**What else the private space keeps (2027-01-01; web D-50).** The front matter
says what the web changed and what was carried. §7: C-319 new (written as
C-312, which the splash has); §8: I-148 new. 01
was brought in line with the lexicons, 04 and 11 with the words under a check-in's
times. The exporters were run and wrote `first-run.json` (the sentence above). The package was built and its
whole suite run on Linux. The next free numbers are 320 for a ruling and 150 for
an owner question (I-149 is the web's Trends and Insights).

**What the web had and the app didn't (2027-01-01).** The owner asked for all of
it: the terms step and the email rows, suggested trackers, a private space in
first run, the splash, the landing's second line and What else it does, a
toast that swipes away, the outbox sending again by itself, logging in words
and the weekly reflection; and for the faults noted and left. §7: C-311 to
C-317 new; C-297 and C-298 say the web does the same now. §8: I-17, I-18,
I-20, I-96, I-139, I-140, I-142 and I-143 settled. §4: the files. TrackerKit
was built and its tests run on Linux. The app's own files and the parts of the
package that need Apple's frameworks were parsed there, and some type-checked
against stand-ins: **none has been built by Xcode, run or seen**. The next
free numbers were 318 for a ruling and 147 for an owner question.

**Support the app on the web (2027-01-01; web plan P18.8, D-47).** The front
matter says what the web changed and that none of it is carried. §8: I-146
new. 13 §10.4 and §11.2 and 24 §5.1 and §8.3 say it where they quote the
web. `export-trackerkit-data.mjs` was run and wrote nothing (none of its
sources is `supportPitch.js`, `useSupportInfo.js` or `SupporterBadge.jsx`,
and `limits.js` answers as it did), and no Swift changed or was compiled.
The next free numbers are 311 for a ruling and 147 for an owner question.

**Group names under our domain (2027-01-01; web D-48).** The front matter says
what the web changed; it is carried, in `AtGroupWords.swift`,
`NewAtGroupState.swift` and `NewAtGroupModel.swift`, and 13 §6.7 says it. No new
ruling or question. `export-trackerkit-data.mjs` was run and wrote nothing. The
next free numbers stay 311 for a ruling and 147 for an owner question.
**What a moderator can do (2027-01-01; web D-66).** The front matter says
what the web added and where each part is; `28-moderation.md` is new. §7:
C-325 to C-328 new. §8: nothing new. The front matter's Precedence names 28.
`export-trackerkit-data.mjs` was run. Written on Linux: the package built
and tested there, the app only parsed. No owner's question was written.

**What a moderator can do, after the review (2027-01-01; web D-66).** The
web and `sql/038` changed under review the same day, and 28 carries it:
what can be hidden, the toast for what had been done already, what a page
may ask the index, the challenges you joined, the five-minute memory of an
index from before `sql/038`, and the fake's sixteen tables. §7: **C-325
reworded** (the web's gate was wrong and is rewritten; both apps now go by
one rule, and the app was changed to it), **C-329 new**. §8: nothing new.
The exporter was run (it wrote `Fixtures/moderator.json` and its line in the
fixtures' `README.md`). Written on Linux: the package built and tested
there, the app only parsed. `main` took C-311 to C-324 and I-147 to I-166
meanwhile, so these rulings, written as C-311 to C-315, are C-325 to C-329,
and the web's decision, written as D-49, is D-66.
The next free ruling was C-330; C-330 to C-333 are in since (the log above), then C-334 (records that name you),
so it is C-335 (C-338, Inviting friends, and C-339, which publications count, were taken clear of the open pull requests); and the next owner's question I-171, in since too (Updates), I-172
(records that name you), I-173 (Groups we host), I-174 (the web's Admin page), I-175
(which Bluesky app things open in there), I-176 (who may start a group), I-177
(so many times a month), I-179 (the emoji and colour follow the name), I-180
(Inviting friends), I-181 (trackers dragged into your own order), I-182 (picking
which publications count), I-183 (community challenges), I-184 (Coffee), I-185 (what
each tap adds), I-186 (a sheet opens with the keyboard down), I-187 (a group's
address checked as it is typed) and I-188 (sharing one tracker or one log), so it is I-189.

**A page under You goes back to where it was opened (2027-01-01; web plan
P7.9).** The front matter says what the web changed and that none of it is
carried. §8: I-145 new. No exporter was run (none reads `nav.js`,
`pageTransition.js` or `useYouBack.js`) and no Swift changed or was
compiled. The next free numbers are 311 for a ruling and 146 for an owner
question.

**One-line settings rows, a choice card with a title alone, and the badge
beside your name (2027-01-01).** The front matter says what the web changed,
what was carried (the rows and the card) and what wasn't (the badge). §8:
I-144 new. 05, 10 and 13 were brought in line. `export-trackerkit-data.mjs`
was run and wrote nothing. The package's two suites for the rows pass on
Linux; the two app files were only parsed. The next free numbers are 311 for
a ruling and 145 for an owner question.

**A private space in the web's first run (2027-01-01).** The front matter
says what the web changed and that none of it is carried. §8: I-143 new.
`export-trackerkit-data.mjs` was run for `firstRun.js` and wrote nothing
(the app's calls answer as they did); no Swift changed or was compiled. The
next free numbers are 311 for a ruling and 144 for an owner question.

**The web's splash (2027-01-01; plan P7.8).** The front matter says what the
web changed and that none of it is carried. §8: I-142 new. No exporter was
run (none reads the new files) and no Swift changed or was compiled. The
next free numbers are 311 for a ruling and 143 for an owner question.

**What was reached, and the badges (2026-12-31; web D-46, P21.3 and P21.4).** The
front matter says what came. §4.1: `Util/Reached.swift` and
`Store/ReachedRecorder.swift`. §7: C-305 new. The next free numbers are 306 for a
ruling and 141 for an owner question.

**Trackers suggested from the account's other apps (2026-12-31; web D-45,
plan Phase 20).** The front matter says what the web changed and that none of
it is carried. §8: I-140 new. `export-trackerkit-data.mjs` was run for the
harness's new `other-apps` variant (three files written). No Swift changed
and none was compiled or run. The next free numbers are 305 for a ruling and
141 for an owner question.

**The web's landing under its board, recut (2026-12-31).** The front matter
says what the web changed and that none of it is carried. §8: I-139 new.
11's landing section names the differences. No Swift changed and no exporter
was run. The next free numbers are 304 for a ruling and 140 for an owner
question.

**Trackers opens on the board; the boot screen's sidebar (2026-12-31; web D-39,
P16.1).** The front matter says what the web changed and that neither change
is carried. §8: I-137 and I-138 new. 11 §2.1 and 12 §1.3 name the
differences. No Swift changed and no exporter was run. The next free numbers
are 304 for a ruling and 139 for an owner question.

**The web's landing takes presses (2026-12-31; web P7.6).** The front matter
says what the web changed and that it is not carried. §8: I-136 new. 11's
landing section names the difference. No Swift changed and no exporter was
run. The next free numbers are 303 for a ruling and 137 for an owner
question.

Critic pass of 2026-10-20: 42 findings, each checked against the owning
specs (and, where a finding rested on compiler behaviour, against Swift 6.4.1
here). **Rejected: none.** Four were duplicates and were merged (route
payload `Codable` ×2, privacy manifest ×2, `LexiconFixtureTests` path ×2,
`SharedContainer.url`/`.defaults` ×2). Applied with a correction, one line
each:

- `WidgetSnapshotReader` is a plain reader, not a `TrackerIntentService`: the widget-process service is `InboxIntentService` in TrackerIntents, because TrackerKit can neither write `SharedClockMirror` nor use `NSFileCoordinator`.
- The next check-in in `WidgetSnapshot` is a new `NextCheckinSnapshot` (owner 11); the finding's `NextCheckinSummary` is declared nowhere.
- `InboxRequest.Kind` leaves out `answerOccurrence`: it is not a `TrackerIntentService` method, and the only check-in intent (`StartCheckinIntent`) runs in the foreground.
- The replay time parameter also goes on `addListEntry(…, at:)`, since a late replay would misdate a note's `createdAt` the same way.
- `StoreFailure` maps to 02's `deleteTracker(_:) async`, which returns nothing, not to `OkResult.refusal`.
- `OpenHomeIntent` is dropped (launching the app opens Home), and `LogTrackerIntent` is dropped rather than mapped to `OpenTrackerIntent` + `.log`, because the `.system.open` schema intent opens the entity and should not grow a mode.
- `NewChallengeHint` and `GroupHandoff` take 13's shapes (`group`, `invitees: [PersonRef]`; `add: [PersonRef]`, `name`), and `CarriedUndo` takes 11 §4.7's (`plan`, `text`, `name`, `reopen`); the finding's `invite: [Mention]`, `uri` and `reading` do not match the specs.
- `SignOutCoordinator` is implemented by TrackerKit `StoreSignOut`, not `AppContainer`: `AuthSession.init` takes the coordinator, so it must exist before the container does.
- The device-local Health switch is `health.syncHere` (the set of tracker URIs synced here), not `health-sync-enabled`: 20's setting is per link, and 20's keys use the `health.` prefix.
- `PreviewHealthSource` sits beside `PreviewStoreServices` in TrackerKit `Store/Preview/` (DEBUG), not in `App/Preview/`, so the Linux tests can use it too.
- Tokens are generated (`ios/Tools/export-tokens.mjs`) rather than hand-ported once, matching 10's "Generated from tokens.css".
- The witness-isolation rule (§6.1) did not reproduce with default flags. It reproduces only when the protocol's module uses `NonisolatedNonsendingByDefault`, as §1.2 does, so the rule records that cause.
- 11 Q1 (which device reminds) is ruled as C-75, not as an open I-item: A5 plus the web's already device-local switch decide it.

**Owner decisions of 2026-10-20 (I-6, I-12), reconciled the same day.** The
writers and verifiers of 24 and 25 proposed edits to this file; each was
checked against the final text of 24 and 25 before it went in. Applied with
a correction, or rejected, one line each:

- Numbering follows the verifiers, not the first drafts: 25 holds I-42 to I-46 and C-83 to C-88; 24 holds I-47 to I-49, C-89 to C-92 and pitfalls 41 and 42 (24's first draft had I-46 to I-48). Neither spec needed renumbering.
- Rejected: 24's first-draft privacy row "plus Health & Fitness once a tracker may publish Health values (I-12)", which contradicts 25 §10.4; §2 and C-80 declare Health and Fitness from the first release.
- Rejected: rewriting README's F7.3 wholesale (24's first draft); 24's and 25's amendments of it are combined.
- `SupportModelTests` is a new suite: §4.6 listed none for 13's `SupportModel`.
- C-93 to C-95 are added here, not proposed as numbered rows by either spec: 24 §11.3 and 25 §11.2–§11.5 list edits to 03, 10, 11, 12, 13 and 20 that are not made in those files, so this file rules them (its precedence line) and builders of those items read the override here.
- 25's two unnumbered owner questions (the privacy label now, the App Review fallback) sit inside I-12 with their defaults, since 24 took the next numbers.
- §1.3 edit 10 is applied in N6.5, with the file it names: Xcode makes `Tracker.storekit` (24 §9.6), so S0.2's scaffold can't contain it.
- C-47's Health stop runs through a sink the app sets, as reminders do: 25 says StoreSignOut "calls the app's Health stop", and TrackerKit can't import HealthKit.
- `HealthOverlay.replace` takes `knownFrom: String?` (the per-tracker value of 25's `knownFrom` map); 25 names the label, not the type.
- §6.3's import rule for StoreKit and HealthKitUI is derived from 24 §7 ("the one StoreKit owner"), 24 §8.2 (`manageSubscriptionsSheet` on the sheet), pitfall 41 and 25 §9.7.
- The earlier note above naming `health.syncHere` as a `UserDefaults` key is superseded by C-88; 25 moved it into `health-device.json` because `UserDefaults` is backed up.
- §1.1's "`scripts/` is not changed by the port" now says Swift port: S0.7 is a web change and adds a `sources` case to `scripts/check-referrals.mjs` (24 §5.9).

**The 2026-11-22 update (web `80b1978` → `71efad6`).** Nine passes brought
01 to 25 up to the web, each over the web files its spec cites; their
reports were folded in here (§3.12, §3.14, §3.18, §4, §5, C-96 to C-108,
§8). Applied with a correction, or ruled between specs, one line each:

- Back on a cold public page: 10 §6.2 (a back row, nothing under the page) and 13 §1.2 (no stack) disagreed with 11 §2.15 and 12 (the owner's profile built under the page); ruled for 11 (C-102), and 10 and 13 were edited to match.
- 11 §2.16 first said 12's screens use `LoadRetry`; the web has two retry paths (`useLoadRetry` for 11's screens, `MissingRecord.jsx`'s own `TryAgainButton` for a tracker's page), so both stay (C-98) and 11 was corrected.
- 03's `ReadFailed` closure type became `ReadErrorHandler`, since 13 owns a `ReadFailed` view.
- 13's `FOLLOWS_UNKNOWN`/`FOLLOW_WAITS` follow 06's camelCase members; 13's two new view models take the `…ViewModel` suffix; `LoadRetry` keeps its name as a shared helper (§3.18).
- 05 asked for a `loadFacts` convenience and 03 and 13 call `ownBlockRead()` with no home: both now sit on `TrackerStore` (02 §3.4, C-99).
- 05 reported 10's level-card label as "340 XP to level 10"; by the time 10's pass ended it already read "Level 9, Committed. 340 XP to 10." as the web does, so nothing changed.
- 13 asked that 03 give `onError:` to nine more reads; 03 already gives it to all of them.
- I-2 counts four edits to name the app, not three: the backend's `client_name` names it too (03 §2.4.11).

**The 2026-12-16 and 2026-12-17 update (web `71efad6` → `2ac5180`).** Passes
brought 01 to 25 up to the web at `ddecb23` (07, 08 and 09 written new for
Phase 8), each over the web files its spec cites. The backend's S0.5 (the
native sign-in redirect, 262 checks) and S0.7 (App Store supporters,
`sql/027`, 184 checks) were built on 2026-12-16; neither is deployed.
TrackerKit's K1.1 to K1.4 were built and checked against the JS (251 tests in
29 suites, Swift 6.4.1 on Linux; 259 in 30 once this fold's follow-ups
were built). A reconcile then took every spec to
`2ac5180` (P9.1's several accounts, the boot screen's reveal) and to the
build, each reconcile checked by a second agent. This fold settled what the
specs still disagreed on, gave the new rows and entries their numbers and
brought this file up: §0 (A1, A4), §1.1, §1.3 (edits 5, 9, 11), §1.4, §2, §3
(§3.1, §3.3 to §3.7, §3.9, §3.10, §3.12, §3.14 to §3.18), §4, §5, §6.1, §6.4
(27 amended, 43 to 79 new), §7 (C-8, C-15, C-16, C-47, C-57, C-73, C-85, C-92
and C-103 amended; C-109 to C-236 new) and §8 (I-7, I-10 and I-48 amended;
I-54 to I-108 new). Applied with a correction, or ruled between specs, one
line each:

- One account-change hub (C-129) replaces 13's missing trigger, the sinks of 20, 21 and 25, 24's boot effect and the "app sink" of C-47 and C-103: `StoreSignOut.leaving(did, why)` runs first on every path, `arrived(did)` last in `switchStores(to:)`, and `App/AccountChangeHub.swift` awaits each `AccountChangeHandler` in a fixed order (1 `IntentInbox`, 2 the shell, 3 glance surfaces, 4 `ReminderCenter`, 5 Health, 6 Foundation Models' caches, 7 `SupportModel`, 8 `SocialCaches` and `AppViewTrust`). No module watches `store.did` to reset.
- A switch writes the account left's snapshot first (`persistNow()`) and keeps it, its ops and its device keys; 03 §2.2a's "nothing is settled first" now says so (C-127).
- New `CelebrationCenter.reset()` (no JS) drops pending, deferred and retracted celebrations and keeps holds; `clearShared()` calls it, since `clear()` dropped only the pending ones and 11 §2.11 drops the deferred ones too.
- 21's widget, Spotlight and Live Activity steps run at `leaving` (`.forgotten` only ends that DID's activity) and the next account's at `arrived`, not "once initialize has painted"; 11's Live Activity takes 21's names (`TimerActivityAttributes`, `TimerActivityController`, `StopTimerIntent`).
- An intent-inbox request carries the DID it was queued as and drains at `leaving` into the store still bound; one for another DID is dropped and logged (C-223).
- Reminders: `.switched` removes every pending and delivered one at `leaving`; `arrived` applies the next account's plan. Health: `.switched` removes nothing, `.signedOut` and `.forgotten` remove that DID's entries (C-216), and `arrived` starts `reconcileRecentDays()` in a `Task`. `SupportModel`: `forgetToken(of:)` at `leaving` (not for `.switched`), `accountChanged(to:)` then `appStore.refresh()` at `arrived` (C-229).
- Boot initializes a DID only while nothing is bound; 11's "boot runs again for the new DID" now resets through the hub.
- Unsaved drafts on a switch: I-79's default (b). 12's claim that 11's check-in setup draft is left behind was wrong (11 §7.1 asks on a tab switch), so only a tracker's settings can be.
- `AuthSession.login` never throws; each caller reads `authError` once it returns (C-137). A missing BFF URL reads `Sign-in isn’t set up on this copy of the app yet.`; the web's `Couldn’t start signing in.` has no iOS case.
- Every account word takes `AccountEntry?` (`carryOnWords(_:)`, `switchPendingWords(_:_:)`); 05 passes the `entry` of the first account signed in here and not active, as the web's `SignOut.jsx` does, not `client.nextAccount()?.entry`.
- The sign-out question's Health line comes after the device line and before `carryOnWords` (13 §12.10, C-236); Sign out of another forgets its Apple Health links unasked (I-107's default (a)); Stop everything's toast with several accounts is `None of your trackers use Apple Health now.` (I-108's default).
- I-48's iOS facts gain the accounts this iPhone signed in with (I-74). 03 ports `accounts.js` and `signInIdentity.js` and 11 draws them (C-196). An answer to a call sent as another DID never moves the active account's sign-in state (C-128).
- Welcome back: a switch refused and then offline unlocks the row and shows the offline line; the web's row stays busy (`leave()` returns early), which is not ported.
- 23 §6.9's stale sign-in (`callbackScheme`, `tracker://`, 302) was already fixed by 23's reconcile; 03's renames row now says 11, 13 and 23 call `login(_:redirectPath:)`.
- §1.4: a variant of the https callback (a trailing `/`, a case change, a query) is not always a 400. On the web app's own host the backend takes it as a web redirect (`backend/lib/config.js`), so the release value must match the backend's entry character for character.
- `DateTemplate.monthLongYear` (`"MMMMy"`), the built name, over 07's `monthYearLong` (C-164).
- 02's `importWorkouts` reads 04's internal `JSEpoch.ms`, so `JSEpoch` stays internal; 09 §3.2 names 04 as its owner (C-115).
- 09's `Dataset` is 04's `DatasetSchema`; 09 §3.6's `WorkoutSubject` takes 06's `item.holderRecord`, which keeps the URI the owner's pin reads (C-151).
- 21's unit enum is `IntentUnit` in `Entities/AppEnums.swift`: `MeasureUnit` is 01's (built in K1.2, extended by 07) and the old name shadowed it. Its call is `Units.displayToStored(.double(value), measure, FigureOpts(unit: …), viewer:)`.
- C-218 (21) is folded into C-161 (07), which took its one addition; its row stays as a pointer, against the ruling that it get none, so 21's and 22's citations of C-218 resolve.
- 25's items for 05 are 05's (§3.3a: `KindID.health`, `HealthFormLocks`, `TrackerForm.healthLocks(_:device:)`, `Connections.logsItself(_:device:)` with no default, `FirstRun.planCheckins(_:times:healthFilled:)`); 25 keeps the rules and the words (C-8).
- 13's `ChallengeView` and `Profile.effective` are 06's `ChallengeReadings` and `EffectiveProfile.resolve(_:session:)`; the screen keeps `ChallengeView.swift`.
- 02's `SpaceStore` declares `gateInput: SpaceGateInput`, which 13 passes; 12 §13's `Boards/ShareBoard.swift` is 06's `Util/Social/Share/ShareBoard.swift`, and its `clampText` is 06's `JSText.clampText`.
- 03's `LocalReminderPlanner` takes `cal: JSCalendar` with no default, and `loadOpenChallenges`' `now` loses its default (C-31); 06's 51 such defaults inside its Swift blocks are dropped too.
- 04 declares public `Dates(cal:words:)`, `Analytics(cal:words:)` and `Readings(cal:locale:words:viewer:)` for 05 and 07; 04 §4's `Labels` row gains its K1.2 dependencies (`TrackerRef`, `JSText.utf8Equal`).
- 02's tree names `App/AppRouter.swift` and `Platform/Notifications/ReminderCenter.swift`; its `StoreBootstrap` is `AppContainer` (C-122); its "optional improvement" is decided by C-43.
- 02 §3.3's `StoreServices` copies §3.7's shape (C-6), and §3.7's `SpaceBundle` takes 02's `parts` and `folderParts`.
- C-117's `.none` grep: TrackerKit's `SourceLintTests` covers the package, 23 §2.2's CI step the app targets.
- `HealthAggregation` has 7 cases (`count` and `any` are 20 §9's daily values, never a statistics query); K1.2 built 5; follow-up (a) below built the 7.
- C-57's range is lines 101–311 (`const NOW` to `const eOf`) at `ddecb23` and `2ac5180`.
- 10's reveal row: 11 §2.1 binds (no launch update gate on iOS, so no reveal); `--dur-reveal` comes back only with a launch hold.
- `createTracker(fields:)` keeps a `JSONObject` and `updateTracker(patch:)` a `RecordPatch`: a create sends a whole record, with no key to remove.
- §5's `Drafts.buildFields(_:now:)` is 05's `(_:now:system:)` (C-142).
- 24 §8.2 opens the legal pages through 11's `openLegal` (C-194), and 24's `.unavailable` comment lists verify's 405.
- 10 §9.8 names 08's `FieldPrivacy.routeOf(_:)`, the web's name in brackets; 12 §11.5's `partWritable` is false when `SpaceURI.build` returns nil, as the JS's null.
- 01's `FeatureFlags.healthCopying` is 25's flag (the App Review fallback, 25 §10.2), not 20's.
- The collation's 31 combining-mark differences in a 12,752-character sample are within "a few tertiary-only cases" (01 §4.14).
- C-115's extended year and C-116's GPX forms were accepted as proposed (V8 reads both); built as follow-up (d) below.
- C-85's dialog line is spoken through `TrackerSnapshot.figuresInApp`: `streak` throws `IntentFailure.figuresInApp(name)`, so `GetStreakIntent` and `currentStreak` give no figure, and `GetTodayProgressIntent` counts by `glanceEntriesByTracker` as the Today widget does (C-224).
- 20 saves mass in `gram()` from the stored grams, as it reads (C-212 stands); 20 §7.6 step 11 makes no copy when its cells are empty and it has no route, and the workout stays an overlay row (C-217).
- 25 may cite 09 by the web's names, as web citations; 25's log keys each to its Swift member.
- 20's `#healthCategory.activity` stays narrowed to `mindful` and the six sport ids (a time category such as Yoga can't map).
- Checked and already true, no change: `forgetCheckinDeviceAccount` (02), `NATIVE_CONSENT_UNSUPPORTED`'s words (11 §11.1), the web's `beforeunload` (I-79 (b)), the Accounts sheet's switch words, report drafts across a switch (13 §1.3), the twelve kept accounts and the device-wide keys, `Figures.goalFigureOpts`, `TrackerPage`'s `TrackerMetrics` (C-163), 05's `colorId(of:)` and `clampText`, C-193, 02's `OkResult.refusal`, 03's request identifier, 06's `appLink` order and `matchesKind`, 24's `appStoreConfigured` and env.example's order, 23's `PickedFile`, 07, 08 and 09's P9.1 assumptions, 05's `Util/Workout/` typo, 12's "rebuilt", 13's citations of 24, C-199 against C-186, 13 §12.7's `appStoreOnly` phrase, 03's `as:` calls, 04's ICU differences, the hand-conversion counts (02 now reads `JSEpoch.ms`), the web drain's missing generation check (iOS checks `sessionGen`), and dated log lines kept as history.
- Left as they are until a Mac or the web: the Mac-only doubts on the sign-in (`webcredentials:`, a trailing `/` on `.https(host:path:)`, `$(TRACKER_WEB_HOST)` in the entitlements, no `CFBundleURLTypes` for the fallback) wait for S0.6 and I-100; `gram()`, `Activity.activities` after `.immediate` and a throwing query in a widget's configuration stay `[unverified]`; S0.6 checks the iOS 27 runtime's Unicode version; `POLICY_DATE` for S0.7's legal text is the web's; unbuilt work stays design until built.
- The fold's TrackerKit follow-ups, from these rulings: (a) `HealthAggregation`'s 7 cases and the `HealthCategoryMap` lens; (b) `formatStored`'s doc comment (exact below 2^52 at every scale); (c) `JSCollation`'s header (U+A7F1 is in the tables); (d) C-115 and C-116 (`ISOTime.string(ms:)`, `JSDate.parseMs`, `JSDate.Forms`; `+002026-10-20` now reads as 2026-10-20); (e) C-117's `SourceLintTests`. All five are built (2026-12-17): 259 tests in 30 suites, no warnings.
- Rejected: K1.2's "`HealthMetric` is app-side" (20's reconcile, in part). Only its HealthKit half (`readTypes`, `shareTypes`) is; the ids and `isWritable` stay in TrackerKit's `Util/Health/HealthMetric.swift` (§4.1).
- Rejected as a code finding: R3 of TrackerKit's second fix pass. The built `SpaceURI.sameRepo` matches the JS; 13's `sameRepo(tracker.uri, challenge.uri)` was the spec's error, and 13 now binds on `Groups.bindsAsIs` alone (pitfall 61).
- Withdrawn by the passes: 04's draft I-62 (09's `parseMoving` refuses `'0.004'` minutes, so nothing writes 0 seconds), 13's C-207 (07's C-158 rules) and 12's new README item after A5.8.
- The reconciles of 01, 03, 04, 05, 24, and 23 with 25, and the backend's review of S0.5 and S0.7 (ten findings, all fixed), rejected nothing.

**The 2026-12-17 build (TrackerKit S0.8, K2.1, K2.1a, K2.1b and K2.1c).**
Five items were built on Linux (Swift 6.4.1), each checked by a second agent
against the JS with Node 22, then by a critic pass and a fix pass: the export
tool's routes part (S0.8), 04's `Dates`, `DurationText`, `NumMath` and
`Schemes` (K2.1), 07's `Util/Measure/` but `TrackerMetrics` (K2.1a), 09's
`Workout` and `WorkoutRoute` (K2.1b) and its readers (K2.1c). The package
stands at 480 tests in 45 suites, no warnings. Every path matched its §4.1
row, so §4.1 is unchanged; this file's other changes: §1.1 (the routes
tools built), §4.6 (the Fixtures and top-level rows built, `SchemesTests`'
folder), the tools table, pitfalls 43 and 55, and C-149, C-158, C-178 and
C-180 amended. No new C or I entry (the next numbers stay 237 and 109).
One line each:

- C-149: a verbatim block is found by its first line (once in the script) and the line after it, since several blocks end in a bare `}`; the sweep is recursive under `WorkoutFiles/` and never follows a symbolic link (S0.8's verify found it deleting a link's target).
- C-158: a region present reads the table and only a locale with no region reads `defaultSystem`; the other reading made `en_US@rg=gbzzzz` imperial against 07 §5.1.11. `defaultSystem` reads a tag as `Intl.Locale` does (07 §2.1.4).
- C-178: `encoded/` holds 09 §5.2.3's spec (not 5.2.5's) and §5.2.4's files as 09's own passes built them, beside check-routes' `bench-*`; the JSON holds `readWorkoutFiles`' answer with the entry's tracker sport; built.
- C-180: `2026-10` and `2026` are ECMAScript date-only forms, not legacy ones, and V8 reads them, an offset without its colon after a `T` and a few looser shapes, which iOS reads as no time.
- Pitfall 43: `TrackerJSON.decode` for a large fixture; `TrackerJSON.decoder` is exact but some 15 times slower under `swift test` on `route-tracks.json`.
- 09's codec keeps its sums as `Double`, not `Int64` (which traps past 2^63 or on a non-finite value); V8's runtime `10 ** p` is the nearest double at every p up to 25 but not always past it (off at 26, 29, 34, 36 and 39 of p 23 to 40) nor at some negative p (−4, −5, −17, −20, −21, …), precisions no caller uses (09 §3.2).
- 09's GPX tokenizer is linear where the web's expression is quadratic on unmatched `<` (20.8 s for 300 KB in Node 22); the web keeps the cost (09 §2.2.2).
- C-179's own keys also change a `__proto__` GPX type's cadence: the web's is null, the port's the tracker sport's (09 §2.2.9).
- 07's two `statusFigureOpts` overloads over 04's `GoalStatus` land with K2.2; K2.1a built and checked the `(type, unit)` form they wrap.
- 09 §5.5.8's "With 07" rows go with K2.4a's `TrackerMetrics`, after K2.2's goals.
- The README's K2.1 range was "04 §4 steps 1 to 7"; it is step 3's remainder and step 4, and K2.2 takes steps 5 to 7 (`Metrics`, `Rollup`, `Analytics`, `GameAnalytics`), so wave 1 ends with K2.2 (the critic's C1).
- Two K1.1 gaps found by K2.1's verify are left for a K1.1 follow-up (04 §3.2): `DateWords` is Julian before 1582, and `JSEpoch.localMs` clamps its month and day at ±10⁸.
- `.gitattributes` (new, at the repository's root) marks `Fixtures/WorkoutFiles/` and the preview's GPX and FIT samples `-text`, so a Windows checkout with `core.autocrlf=true` keeps their bytes.

**The 2026-12-17 merge of main (#177, #175).** Main moved from `2ac5180`
to `42a9fe7` with #177 (`9c1794f`: P9.2 and P9.3, D-30, a goal's plan:
`startDate`, `countFrom`, checkpoints and the pace) and #175 (three small
web fixes). #177 had edited 01, 04, 05 and 06 itself, so those four
conflicted with this branch. One agent resolved each, a second checked it
against main's JS with Node 22, and TrackerKit took #177's model and
dates: 487 tests in 45 suites, no warnings. No new C or I entry (the next
numbers stay 237 and 109). One line each:

- The conflicts: 01, 04, 05 and 06, each resolved by keeping this branch's text and carrying #177's into it (each file's merge log row says what); no conflict marker is left in `docs/`, `ios/` or `CLAUDE.md`.
- TrackerKit's `#goal` (01): `Goal` gains `startDate`, `countFrom` (`GoalCountFrom`, `all` or `start`, with `countFromRaw`) and `checkpoints`, and `Checkpoint` is its own lens; the tests pin the caps the goal form reads (12 checkpoints, a name of 300 bytes and 60 graphemes) and the challenge's `#goal` without the three keys (2 more tests in `LensRoundTripTests`).
- 04's `Dates.dayStamp` and `stampDay` (a day as noon UTC, P9.2), each with a `raw:` overload (5 more `DatesTests`). Two differential runs against Node 22: `dayStamp` matches; `stampDay` differs only on forms `JSDate` `.model` refuses and V8 reads, and on zone data (Swift's Foundation on Linux 2025b, Node 2026e: Casablanca and four more), pinned.
- #175's three faults are fixed on the web: `logout.js` no longer logs part of the token (rule 65, 03 §2.4.4); the import's tables read own keys (C-179 stays the port's rule, and the web now gives the port's results; 09); `check-tokens.mjs` passes (`NOT_COLOURS`, 10).
- So the build paragraph's line "C-179's own keys also change a `__proto__` GPX type's cadence" no longer holds: on main a `__proto__` type on a run gives 152 spm too (Node 22; 09 §2.2.9).
- The rest of #177 (02, 04's `goalPace.js`, 05, 06, 07, 10, 11, 12 and 13, the README's S0.9) is carried by the update below (web `7ad3c23`), before K2.2's wave 3.
- Web faults for the owner, found at the merge. The lexicons' `#checkpoint.date` description says "local midnight of the day" and "only with the goal's deadline", and the `#checkpoint` def's own description says "(only with a deadline)"; the form writes noon UTC (`dayStamp`) and keeps a dated checkpoint with no deadline. `#goal.startDate`'s description leaves out `countFrom`: a goal counting from its start with no deadline or checkpoint still carries one. `check-tracker-models.mjs` line 866 fails from 1 January 2027 (`goalWords` adds the year through `goalPace.dayText`), and so do `check-goal-pace.mjs` lines 383, 385 and 386 (`md(2026, 12, 31)` has no year). `spec.js#parseSpec` still writes a `by` date at local midnight (`dateToIso`), not with `dayStamp`; no screen calls it. `dates.js`' comment on `dateToIso` still says a goal's deadline and a challenge's dates are written that way; a challenge's are `groups.dayIso`'s noon UTC. Carried at `7ad3c23`: `#goal.checkpoints`' description (`number.json` line 242 and its copies) says a checkpoint bends the pace line between `startDate` and the deadline, while with no deadline the last dated checkpoint ends the plan; `challengeView.js#paceLine`'s comment says `On pace.` where the code gives `''` early in a challenge; `goalPace.js` prints `NaN months`, and its `paceRows` throws, on a day key `parseDayKey` can't read (the port: C-237); `goalClause` and `goalWords` read the real clock, and the store's copy restarts a plan at `new Date()` (the port passes `now`, C-31). All of these but `parseSpec`'s `by` date, which no screen calls, were mended on 25 December 2026 (`../web-faults.md`).
- The exporters, run with Node 22 on the merged tree, write nothing ("86 files, 0 written", "3 files, 0 written", the collation unchanged); C-57's range is the same at `42a9fe7`.

**Update (2026-12-17: web `7ad3c23`, #177's rest and #176).** The specs
were brought to main at `7ad3c23`, carrying the rest of #177 (P9.2 and
P9.3, D-30: pace toward a goal, `goalPace.js`) and #176 (P10, D-31: Books
and Films kept in Bookhive and Popfeed, and the scroll edges), and
`14-books-and-films.md` (owner 14) was written new; the inventory gave 08
and 09 no item. One agent per spec, a verifier per spec against the JS
with Node 22, then a reconcile per file, then a final pass over this file.
One new ruling, C-237, and one new owner question, I-109 (05 §2.8.4).
After it the next free numbers were 238 for a ruling and 110 for an owner
question. One line each:

- Front matter: the precedence list names `14-books-and-films.md`; the web baseline is `7ad3c23` (main: #177 whole, #175, #176).
- §1.1: `Screens/Tracker/Library/` in the tree. §1.3 edit 4 and §1.4: `TrackerBookhiveURL` and `TrackerWikidataSparqlURL` (`TRACKER_BOOKHIVE_URL`, `TRACKER_WIKIDATA_SPARQL_URL`, empty reads as `AppConfig`'s defaults, 03 §3.2); §2's `Tracker*` keys row takes them.
- §2's privacy manifest row, C-80 and I-12: Search History once the owner confirms that 14's catalogue searches count as it (default: declare it with the other four, not linked: the words go with no account).
- §3: `LibraryStore` has a `public init`; §3.14: `openLibrarySheet(_:uri:film:)` and the `.library` overlay (`needsAccount` six kinds), `?kind=auto|books|films`, `RouteHints.addCheckpoint`; §3.15: `AppContainer.libraries`.
- §3.16: `GlyphName` has 21 cases (`film`); `GoalSeries` beside `GoalEngine`; new rows `GoalFigureFormatter` (04) and `LibraryStore` and its types (14); `StoreSignOut.init` gains `libraries:`.
- §4.1: `Util/Goals/GoalPace.swift` (04); 14's `Library.swift`, `LibraryBooks.swift`, `LibraryFilms.swift`, `CatalogSearchState.swift`, `LibrarySheetState.swift`, `Store/LibraryStore.swift`, `Services/CatalogService.swift`, `LibraryService.swift`; `GoalFormState`'s plan helpers (12); `OverlayQueue`'s `.library`; 10's `ScrollEdgeState.swift` and the additions to `StepValue`, `A11yText`, `ChartGeometry` and `DesignMetrics`; `+Connections`' `syncLibraryCount`; `AppConfig`'s two hosts; `WriteAccess.allowedFor(_:_:)` and `AuthSession.hasWriteAccess([String])`.
- §4.3: 10's `ScrollEdges.swift` (a drawn mask measured with `onScrollGeometryChange`, not `scrollEdgeEffectStyle`), `ScrollFoot.swift`, `StarRating.swift` and `hardwareKeyboard`; `OverlayHost` presents `.library`; `GoalWatcher`'s checkpoint toast; 12's `GoalPlanView.swift` and `GoalPlanFields.swift`; the new `Screens/Tracker/Library/` row (14's nine files); 21 tracker glyphs.
- §4.6: `GoalPaceTests` (04); `LibraryTests`, `CatalogSearchStateTests`, `LibrarySheetStateTests`, `LibraryStoreTests`, `CatalogServiceTests`, `LibraryServiceTests` (14, pinned to `America/Los_Angeles`); `ConnectedSyncTests` for 02 §5.20, which no suite held; `ScrollEdgeStateTests` (10).
- §4.7: Books and Films need no server change from the port (#176's `INTEGRATIONS` rows are the web's); the exporter's rerun at `7ad3c23` (two glyphs in the preset fixture, committed with K2.2 wave 1); `export-icons.mjs` takes `film`.
- §5: 11's `OneTap.action(for:entries:running:)` row goes (11 uses the canonical name); new rows for `trackerForm.logsItself(kind)` → `TrackerForm.logsItself(kind:)` (never C-8's `Connections.logsItself(_:device:)`) and 14's JS names (`LIBRARIES`, `LIBRARY_WORDS`, `runOps`, `libraryStore`'s four, `useCatalogSearch`, `useLibrarySheet`).
- §6.1: `LibraryStore` is `@MainActor`.
- §7: C-237 new (a day key pace can't read: `nil` days, no line, no rows, `''`; owner 04). Amended: C-8 (`· automatic` leaves Books and Films out; the one tap and the foot ask `Library.libraryOf` first), C-24 (21 glyphs), C-47 and C-127 (`libraries.reset()` at a sign-out and a switch, never at forget; `init(…, libraries:)`), C-80 (Search History, I-12), C-132 (the caller is 14's sheets, and what each outcome does), C-186 (applies to 14), C-200 and C-203 (P9.2's and P10's parts with no artboard, and their `--variant pace` and `--variant library` shots, never run together), C-225 (A workout's wording; no `by`, `from` or checkpoints; a total per period written with `current`).
- §8: I-60 settled by #176 (the web's book and film sheets ask; option (b) for Books and Films), so five of I-54 to I-108 are settled; I-48 carries #176's privacy and terms lines (`POLICY_DATE` December 17, 2026 at `7ad3c23`); I-12 gains the Search History confirmation.
- The merge's log line on the rest of #177 now points here, and its fault list gains this round's #177 faults that rulings answer (the `#goal.checkpoints` description, `paceLine`'s comment, `NaN months` and `paceRows`' throw (C-237), the real clock in `goalClause`, `goalWords` and the copy). The owner's list of web faults (#176's included: the library store's forced read joining one in flight and a reset racing a read, which 14 §2.10 and 02 §3.10 fix in the port) is the README's.
- Checked and already true, no change: C-204 (`nameExample` gains a library's name inside 12), the five foreign NSIDs are 14's constants (`TrackerCollection` stays 25, `APP_COLLECTIONS` 23), `GoalFormModel` → `GoalFormViewModel` (§5), and the rows that join existing suites (`IdeaSpecTests`, `HealthPolicyTests`, `WriteAccessTests`, `SharingStoreTests`, `TrackerWritesTests`, `StoreSignOutTests`, `OverlayQueueTests`, 05's and 06's suites).
- The final pass: §3.14 names the mover that sets `RouteHints.addCheckpoint`, `openTrackerSettings(_:section:addCheckpoint:)` (11 §1.2), and the seed's shape (a `Set<String>` of tracker URIs, taken with `remove(uri)`); §4.1's `GoalFormState` row gains the Goal section's stepper helpers (`fmt`, `nudges`, `measuredStepper`, `startGoal`, `startOn`, `readsAs`, `movingHours`; 12 §13); §5 gains `TrackerPage.goalRowWords(_:now:cal:locale:viewer:)` (05's); C-237 names its keys (off the day-key pattern, or on it with a month or day out of range, `2026-13-45` and `2026-00-01`, the only kind 06's `Groups.dayOf` passes; a day that rolls, `2026-02-30`, reads as the day it rolls to in both runtimes and is not one); I-109 new (a goal's spec text loses a total's `current` scope and the D-30 keys; default: the web's behaviour; the web's question too).
- The last reconcile: §3.14's received `…/edit/goal?add=checkpoint` cites 11 §1.3, where 11 carries it; §2's privacy manifests row and I-106 name `NSPrivacyCollectedDataTypePreciseLocation` without "(key name unverified)": Apple's `NSPrivacyCollectedDataType` reference lists it (fetched 2026-12-18, 25's reconcile).
- Critic (2026-12-18): the front matter gives the owner questions as I-1 … I-109 and names I-109 as the question of the update to web `7ad3c23` (§8 and the README already held it).
- Critic (2026-12-18): §2's privacy manifests row and C-80 name Search History as I-12's third item, declared once the owner confirms it (default: declare it, not linked), and say that until then the types waiting on I-12 keep their dictionaries in the manifest's XML comment (25 §10.4), as the four user-content types do; I-12 touches 24 too (24 §9.5 points there). The other way, declaring it now by its default, was not taken: 25 §10.4 and 24 §9.5 follow this file.
- Critic (2026-12-18): C-24 cites 10 §7 and §13 and this file's §3.16 for the 21 glyphs (10 has no §3.16).
- Critic (2026-12-18): §4.6's zone-data note lists every offset an hourly sweep of Foundation's 443 zone ids (1900 to 2030, Swift 6.4.1's 2025b against Node 22's 2026e) finds different: Casablanca and El_Aaiun from 2026-09-20; Vancouver, Edmonton, Inuvik and Winnipeg each winter from 2026-11-01; Chisinau for an hour at each clock change from 2022; Dublin from 1925-09-20 to 1925-10-04 (not one day); Tehran on 26 and 27 May 1979; Bogota on 2 and 3 May 1992; Tijuana in 1953 and 1961 to 1975 (daylight time in 2026e only); and their links. A suite pins one only by `TimeZone.timeZoneDataVersion`, as `DatesTests.stampDayRows` pins Casablanca (04 §5.12); no other suite at K2.2 wave 1 does. The 2026-12-18 build's §4.6 line below says that rule in place of "so no suite pins them".
- Critic (2026-12-18): §4.7's `export-icons.mjs` row and C-24 drop "since `7ad3c23`" (the row's edit came with the critics' first fixes and was not logged): C-24 states the 21 glyphs, `film` included, and the row `film` with the rest.
- Critic (2026-12-18): §2's privacy manifests row says Precise Location's dictionary waits in the manifest's XML comment until a build can copy a route (I-106's default is to declare it), not on an owner answer, as 25 §10.4's XML comment has it.
- Critic (2026-12-18): C-80 says I-12's label confirmations follow the front matter's rule like every open question: F7.3 settles them with the owner, and with no answer by then the commented dictionaries go in on their defaults (Search History not linked; User ID, Name, Photos or Videos and Other User Content Linked). §2's privacy manifests row points there ("no later than F7.3 (C-80)").
- Critic (2026-12-18): §2's privacy manifests row, C-80 and I-106 give Precise Location's trigger as a build that can write a workout's route: Import from a file (12 §7.13, README A5.8), which ships first and writes the route as the tracker's routes say (Public into the entry), or copying from Apple Health (25 §2.2). Until then its dictionary waits in the manifest's XML comment, and F7.3's fallback for I-12 does not cover it (I-106 is not one of I-12's confirmations). C-80's list names Precise Location, and its F7.3 sentence says the dictionaries waiting on I-12 go in on their defaults; §2's row says so in place of "no later than F7.3".
- Critic (2026-12-18): the §4.7 and C-24 bullet above says C-24 states the 21 glyphs and the row `film` with the rest (the row gives no count).

**The 2026-12-18 build (TrackerKit K2.2 wave 1).** 04 §4 steps 5 to 7
were built and committed (`cbf4c1d`): `Metrics`, `Rollup`, `Analytics`
and `GameAnalytics`, with `MetricsTests` (39 tests), `RollupTests` (21),
`AnalyticsTests` (42) and `GameAnalyticsTests` (14). Each was compared with
the JS under Node 22 across many zones, then checked by a verifier per
item and a critic; the package passes 603 tests in 49 suites, no warnings.
Two new rulings, C-238 and C-239; no new owner question. The next free
numbers are 240 for a ruling and 110 for an owner question. The rest of
the build's corrections belong to the specs they correct (04's §2.7, §2.8,
§3.4, §5.9 and §5.10, a line each in 02 and 12) and to the README. One line
each:

- §4.1: the four rows name what was built: `Metrics` and its period types; `Analytics` and its series, bucket, calendar, choice, category and session types; public `RollupAST`, `RollupParseError` and `Rollup` (`maxDepth`, `tooDeepMessage`), with `RollupParser` and `RollupToken` internal; `GameAnalytics`, `MatchSide`, `HeadToHeadRow` and `ResultShare`.
- §4.6: the four suites are built (`MetricsTests` in `Util/`, the other three in `Util/Analytics/`). The test environment notes that Linux Foundation's zone data (2025b) lags Node 22's (2026e): Casablanca from 2026-09-20, Dublin on 1925-09-24 and Tehran on two days in May 1979 read differently, so a suite pins them only by `TimeZone.timeZoneDataVersion` (the update's "Critic (2026-12-18)" lines above widen the list and Dublin's span).
- §6.4: pitfall 80, an `indirect enum` tree's depth capped where it is parsed (`Rollup.maxDepth`, 512).
- §7: C-238 (a `habitStreak` target under 1 reads as 1; the walks end within the periods logged); C-239 (beside C-180: a day key with a parenthesised comment or a NUL reads as no day on iOS); C-237 says GoalPace meets C-239's keys as its own.

**The 2026-12-18 build (TrackerKit K2.2 wave 3).** 04 §4 steps 8 to 10
were built and committed (`8075ecc8`): `GoalEngine` with `goalSeriesDays`,
`GoalPace`, `Pace`, `GoalText` and `GoalForm`, with `GoalEngineTests` (25
tests), `GoalPaceTests` (32), `PaceTests` (7), `GoalTextTests` (31) and
`GoalFormTests` (38), and 07 §3.4's two `statusFigureOpts` overloads over
`GoalStatus` (one more `FigureHelpersTests` test). Each was compared with
the JS at `7ad3c23` under Node 22 across many zones, then checked by a
verifier per item and a critic; the package passed 737 tests in 54 suites
at `8075ecc8` (603 in 49 before), no warnings, and passes 738 in 54 with
the fold's pins (below). No new ruling and no new owner question;
the next free numbers stay 240 for a ruling and 110 for an owner question.
The rest of the build's corrections belong to the specs they correct (01
§4.2; 04's §1, §2.6, §2.9, §2.10, §2.15, §2.21, §3.2, §3.5, §3.8, §3.12,
§4 and §5; 05; 06; 07's §1.3, §3.4, §4 and §5.3; 09 §3.2's codec note;
12) and to the README. One line each:

- §3.16: `GoalStatus` has a public memberwise `init` with every field defaulted and stays Hashable (C-153's `stopped` joins it with K2.4a or K2.8); `GoalSeries.targetScale` is an `Int`, clamped as `fromStored` reads it, with public inits; `goalSeriesDays(_:entries:)` reads the tracker's own goal; `GoalEngine.init(cal:viewer:)`; `GoalFigureFormatter` is built as the row gives it.
- §4.1: `Util/Pace.swift`, `GoalPace.swift` and the goal engine, words and form (now a row per file: `GoalEngine.swift`, `GoalText.swift`, `GoalForm.swift`) name what was built, the public memberwise inits included.
- §4.6: the five suites are built, four in `Util/Goals/` (25, 38, 31 and 32 tests) and `PaceTests` in `Util/` (7); `FigureHelpersTests` gains `statusOptsOverGoalStatus`; no wave-3 suite turns on a zone whose data differs between Node and Linux.
- §6.4: pitfall 12 adds `en_GB`'s `Sept` (Node 22, ICU 78.3, CLDR 48) against `Sep` (Swift on Linux) in every date `DateWords` prints; pitfall 60 adds V8's `10 ** -p`, one ulp off the nearest double at p = 4, 5, 17, 20 and 21 and at many p past 22, and `nextCheckpoint`'s table; pitfall 81 new: JS `toLowerCase()` applies Final_Sigma and Swift's `lowercased()` doesn't (`GoalText.jsLowerCase`; the other `lowercased()` calls are not yet audited).
- §7: C-237 says a plan whose origin, end or today's key doesn't parse (today's outside the years 1000 to 9999, whose `dayKey` year isn't four digits) draws no line and has no pace at all, `met` and `past` included, while the head reads the goal's status; its reason names a deadline or checkpoint stamped on no day (`2026-13-45T12:00:00Z`), a `now` outside those years and a stamp `stampDay` reads as a day outside them (`0050-06-15T11:00:00.000Z`); it names its tests. C-179 names the goal code's own-key lookups (`PERIOD_LABEL`, `GoalText`'s word tables, `perDay`), where the web's goal tables still read the prototype.
- The build's reports put V8's powers of ten beside C-60. C-60 is the lone-surrogate ruling; the `pow` stance they meant ("compare within 1e-12") is pitfall 60, which carries the line. No ruling changes.
- 01 §4.2: a negative zero (`-0`, `-0.0`, `-0e5`) reads as `.int(0)`, where `JSON.parse` keeps -0, harmless since no stored record holds one (pinned at the fold by `OrderedJSONTests.negativeZeroReadsAsZero` and named in `JSONCoding.swift`'s header); and key order never reaches a stored record (DAG-CBOR sorts map keys canonically), so a goal's keys need not be written in the JS's order (§3.1b names the only outputs that keep it, C-33).
- Critic (2026-12-18, wave 3 fold): the paragraph's list of specs names every one the fold corrected: 01 §4.2, 06, 07's §1.3, §4 and §5.3, and 04's §1, §3.2 and §4, which it left out; the 01 §4.2 bullet above is the one 01's log promises.
- Critic (2026-12-18, wave 3 fold): C-237 and the §7 bullet above say today's key doesn't parse for a year outside 1000 to 9999, not only before 1000: the JS's `dayKey` writes `10000-06-01` and `-5-06-01`, which `parseDayKey` reads as NaN (Node 22), and `JSCalendar.dayKey` writes the same, which `JSEpoch.isoDay` (ten bytes) reads as nil.
- Critic (2026-12-18, wave 3 fold): §4.1's `GoalPace.swift` row gives the public memberwise `init` to the structs only; `PlanPace`, `PaceState` and `CheckpointState` are enums.
- Critic (2026-12-18, wave 3 fold): C-179 names the tests that pin `GoalEngine`'s period words: `rawCadences` for `toString`, `signedZeros` for `__proto__`, `constructor` and `hasOwnProperty`.
- Update (2026-12-18, K2.2 wave 3): the fold's two pins and a comment, under `ios/`: `OrderedJSONTests.negativeZeroReadsAsZero` (new; `-0`, `-0.0` and `-0e5` read as `.int(0)` through `TrackerJSON.decode` and `TrackerJSON.decoder`, `{"min":-0}` as `["min": .int(0)]`, and `encode(.double(-0.0))` writes `0`), `GoalPaceTests.aTodayThatDoesNotParse` expecting `!GoalPace.canStartAgain(p)` too (no pace, so no `past`: Start again is not offered, where the JS's `past` offers it, C-237), and `JSONCoding.swift`'s header naming the negative zero (01 §4.2). So the package passes 738 tests in 54 suites, `OrderedJSONTests` holds 15 and `GoalPaceTests` still 32; §4.6's two entries, C-237 and the paragraph's total and 01 bullet say so.
- Update (2026-12-18, K2.2 wave 3): the K2.1 build's codec line said V8's runtime `10 ** p` is not the nearest double for p ≥ 23. Node 22 (v22.23.5, the exponent read at run time, against `Number('1e' + p)`) gives the nearest at every p up to 25 and at 27, 28, 30 to 33, 35, 37, 38 and 40, and is off at 26, 29, 34, 36 and 39 (p 1 to 40); `10 ** -p` is off at 4, 5, 17, 20, 21, 23, 24, 29, 32 and 39; `Math.pow` gives the same. Swift 6.4.1's `pow` on Linux is off only at 23 there (an exact tie). The line is corrected in place, as 09 §3.2 and pitfall 60 state it.
- Critic (2026-12-18, wave 3 fold): the paragraph's list of specs names 09 §3.2's codec note too, which the fold's critic corrected (09's log, its 3.2 row: V8's and Foundation's powers of ten as measured, and the coarse line's precision 4), so it names every spec the fold corrected, as the README's session log does.
- Critic (2026-12-18, wave 3 fold): C-237's reason and the §7 bullet above say a day pace can't read comes not from a malformed stored day alone but also from a `now` outside the years 1000 to 9999 (today's key) and from a stamp `stampDay` reads as a local day outside them (`0050-06-15T11:00:00.000Z` is `50-06-15` in Node 22 and in Swift's `Dates.stampDay`; in Swift a By when stamped so gives a plan with no points, `t` 0, no pace and `canStartAgain` false; 04 §2.21.1, §2.21.6, §5.20). The ruling's body is unchanged.

**The 2026-12-18 merge (main d56a583, #179).** Main moved from `7ad3c23`
to `d56a583` with #179 ("Read GPX in linear time: a scanner in place of
parseGpx's expression"), merged into this branch as `88e10b91`. #179
changed only `parseGpx`'s tokenizer in `src/utils/routeParse.js` (and a
test-only export), two new groups in `scripts/check-routes.mjs` (and its
split group's export list) and one row of `docs/design/data-map.md` §4.10
(routes), parts cited by 09 alone, so nothing another spec cites of the
web moved. Checked on the merged tree with Node 22: `check-routes` 995
of 995, `check-workout-import` 172 of 172, and the three exporters write
nothing (`export-trackerkit-data.mjs`: 86 files, 0 written). No new C or
I entry (the next numbers stay 240 and 110). One line each:

- Front matter: the specs follow the web at `d56a583`, `7ad3c23` plus #179, which changed only parts of the web cited by 09 alone (one row of `data-map.md` §4.10 among them).
- #179 gave the web a linear scanner (`routeParse.js`' module-private `gpxTokenizer`, with `gpxMatch`, `isNameStart`, `isNameChar` and the `C_*` character codes) that finds the matches of `parseGpx`'s old expression, which stays in its comment (09 §2.2.2). The port's GPX reader and the web's now agree on cost, and on a tag whose attributes run to millions of characters: the expression ran out of backtracking stack there and threw a `RangeError`, which the import answered as a damaged file (Node 22: a tag with 9 MB of attributes outside quotes throws, 4 MB does not); the scanner, like the port's, reads on (`gpxTokensForTest` and `parseGpx` read the point after 9 MB; Swift 6.4.1's `GpxReader.parse`, a release build on Linux, after 4, 9 and 32 MB, in under half a second). The K2.1 build's line "the web keeps the cost" stays as that build's record.
- `gpxTokensForTest(text)` is a new TEST-ONLY export of `routeParse.js` (every match the tokenizer finds, each `[index, end, group 1, …, group 5]`), read by `check-routes.mjs` alone; nothing in the app calls it, so it has no Swift counterpart and no §5 row (the port's tokenizer is private to `GpxReader`; `GpxReaderTests` pin what the reader makes of the text, and `unmatchedTextIsLinear` its cost, 09 §5).
- `check-routes.mjs` has 995 checks (843 at `7ad3c23`): two new groups, "the GPX tokenizer: the same matches as the expression, on generated text, the samples and every GPX built here" and "the GPX tokenizer reads in linear time: 300 KB where no `<` matches, well under a second each", and the split group's export list gains `gpxTokensForTest`. Its builder blocks are unchanged, so C-149's verbatim copies still match.
- §4.7's tools table: `export-trackerkit-data.mjs` writes nothing at `d56a583`. No other table in this file lists a part of the web #179 changed or the web's quadratic GPX cost: its rows naming `routeParse.js`, `check-routes.mjs` or `data-map.md` cite parts #179 left as they were.
- Critic (2026-12-18, wave 3 fold): the front matter, this paragraph's opening and the first and last bullets above name what #179 changed by part (`parseGpx`'s tokenizer and `gpxTokensForTest` in `routeParse.js`, two new groups and an export-list entry in `check-routes.mjs`, one row of `data-map.md` §4.10, routes), which 09 alone cites, where they said the three files were read by 09 alone: 05, 06, 10 to 14 and 24 cite `data-map.md` elsewhere, and 02, 05, 12, 20 and 23 cite other parts of `routeParse.js` or `check-routes.mjs` (`previewWorkouts`, `encodeFitForTest`, the builders C-149 copies, `fileProblemLine`, `summarise`, `importProblem`), which #179 left as they were.

**What the build found (2026-12-25).** The port is built (README, "Status"),
and its builders' and reviewers' corrections are folded into these specs in
place, each spec's log naming what changed. Here:

- §1.1, §1.3 edit 8, §2, §3.15, §4.3: the sample accounts are `fixture-*.json`, one a state the web's harness shoots, not one `fixture-snapshot.json`; three generators and checks joined `ios/Tools/`.
- §2: the scene manifest is written out with one window; three purpose strings, the camera's among them; no `FileTimestamp`; ten collected types, none waiting in a comment.
- §3.17: the widget snapshot's `day`, `isRead`, `checkinsRead`, `checkinMoments` and `pausedUntil`; `NextCheckinSnapshot`'s `time`, `toGo` and `total` in place of `slots`; `InboxFile.take(where:)` in place of `drainAll()`.
- §4: "As built" at its head; the rows of what was never written (Log in words, the weekly reflection, note starters, chart readings, alt text, `LogRowIntent`) say so.
- §6.2's list and §6.4's pitfalls 81 (audited) and 82 (a `Dictionary` or `Set` keyed by typed text).
- §7: C-14, C-40, C-57, C-62, C-65, C-73, C-80, C-177, C-186, C-217 and C-223 amended as built; C-240 to C-245 new.
- §8: I-110 to I-129 new; I-70 has its limit, 100 MB. The next free numbers are 246 for a ruling and 130 for an owner question.

**The web's faults, mended (2026-12-26).** `../web-faults.md`'s list was fixed
in both apps on 25 and 26 December, and its new text says what is still open.
Here:

- The front matter: the web baseline is `d56a583` with the fixes on
  `claude/web-faults`.
- §3.5 and §3.7: `isRecordNotFound` without the status, `isSwapRefused`,
  `getRecord` with its cid, `putRecord(…, swap:)`, `ComposedPost.rkey`.
- §7: C-9, C-56, C-98, C-179, C-237, C-238, C-240 to C-243, C-246 and C-247
  amended, most of them because the web now does the same; C-248 to C-257 new.
- §8: I-51, I-122 and I-41 (a) settled.
- The next free numbers are 258 for a ruling and 130 for an owner question.

**Delete account (2026-12-26).** Built on 25 and 26 December to
`docs/design/account-deletion.md`, which is its spec here too. Here:

- §3.16 and §4.1: `StoreSignOut.Leaving.erased(inUse:)`, `stillHolds` and
  `eraseAccountOnDevice(_:inUse:)`; the rows of its files. §4.7: the server's
  third change.
- §7: C-258 new. §8: I-110 settled.
- The next free numbers are 259 for a ruling and 130 for an owner question.

**The web's faults, the second round (2026-12-26).** What the first round left
open was mended the same day, in both apps; `../web-faults.md` says what is
still a fault. Here:

- The front matter: `claude/web-faults` has 57 commits, and the web's new files.
- §3.5, §3.7 and §3.10: `isRecordMissing`; `loadBskyProfileRecord` throws;
  `typedNumber` and `TypedNumber`. §4.1: their rows, and those of `GoalText`,
  `GoalForm`, `GoalFormState`, `StepValue` and `TrackerStore+Lifecycle`.
- §7: C-136, C-242, C-250 and C-254 amended; C-259 to C-272 new.
- §8: I-38 settled.
- The next free numbers are 273 for a ruling and 130 for an owner question.

**The web's faults, the last round (2026-12-26).** What two rounds had left
undecided was settled the same day, in both apps; `../web-faults.md` says what
is still a fault, and why. Here:

- The front matter: `claude/web-faults` has 79 commits, and its new files.
- §3.10: `JSFormat`'s two new functions. §3's rows for `UnitsViewer`, §4.1's
  for `Util/Scale.swift`, §6.4's pitfall 47.
- §7: C-31, C-128, C-138, C-150, C-156, C-159, C-240, C-241, C-261, C-262,
  C-270 and C-271 amended; C-273 to C-275 new.
- §8: I-28's first half is settled by C-274.
- The next free numbers are 276 for a ruling and 130 for an owner question.

**Apple Health's past (2026-12-26).** `26-health-history.md` is new: how far back
Apple Health fills a tracker in, and which past workouts come in. It was designed,
built and checked the same day. Here:

- The front matter: 26 is among the specs, and wins over 20 and 25.
- §3.7: both puts give back `RateLimit?`; `spaceGetRecord`. §3.16 and §3.17: 26's
  types, `HealthSource.firstDay` and `events(…until:)`, `HealthOverlay`'s `readFrom`
  and `readFor`. §4: its files and suites.
- §7: C-276 to C-279 new; they amend C-81, C-84, C-210 and C-262.
- §8: I-105 decided; I-130 to I-134 new.
- The next free numbers are 280 for a ruling and 135 for an owner question.

**What is left behind, and an iPad's small window (2026-12-27).** §7: C-280 and
C-281 new. The next free numbers are 282 for a ruling and 135 for an owner
question.

**The first release build (2026-12-27).** §7: C-283 new: private spaces are off
here until the app is ported to the form the web and the network now use. The
next free numbers are 284 for a ruling and 135 for an owner question.

**Your Bluesky follows and blocks (2026-12-28).** `27-bluesky-graph.md` is new:
the web's D-36, built the same day. The front matter names it. §3.7:
`readBskyList(did:kind:)` and `accountsHere(_:)`, and `BskyGraphChoice` in the
model. §4: `Util/Social/BskyGraph`,
`Services/BskyGraphService`, `Store/TrackerStore+BskyGraph` and
`Store/Social/BskyGraphModel` with their suites, and the app's
`Settings/BskyGraphSheet` and `Shared/BskyGraphChoices`. §7: C-284 new. The next
free numbers are 285 for a ruling and 135 for an owner question.

**Emoji and any colour (2026-12-28; web D-37, plan P14.4).** A tracker's mark
is its emoji and its colour any hex, in the app as on the web. Here:

- The front matter: the web's D-37 files, and where they are (not on main).
- §4.1: `Util/Labels.swift`'s row; `DesignTokens/CustomColor.swift` and
  `Util/Trackers/TrackerPickers.swift` new.
- §7: C-23 amended; C-285 to C-289 new. §8: I-135 new.
- 04 §2.13 and §2.13.1, 05 2.7.5 (and 2.3.3, 2.7.3), 06, 10 §3.3.1, §7.1 and
  §9.4, 11 §13, 12 §10.4, §10.4.1, §10.4.2 and §11, 13 §6.9, 14, 21 and 25
  carry it.
- The next free numbers are 290 for a ruling and 136 for an owner question.
  (Written as C-283 to C-287 before main's C-283 and C-284 were merged in;
  renumbered on 2026-12-28. I-135 kept its number.)

**Private spaces in the live form: the address (2026-12-27).** §7: C-290 new,
shared by the pieces of the port. 01 §3.4 and §6.7 have the grammar and its
vectors; the examples in 01 to 08 and 25 are in it. Logs dated before today keep
the address they were written with.

**Private spaces in the live form: the calls (2026-12-27).** §7: C-290 has the
policies, the calls, the members, what is kept for each account and what is
dropped from the alpha. §3.6, §3.9 and §4.1 name what it left: the
`memberspace` extension, `tracker-spaces-support-<did>`, `SpacePublished` in
`AppAccess`'s place. 01 §3.15, 02 §2.23 and §5.13, 03 §2.8.2 and 13 §6.6 and
§16.3 have the rest. The next free numbers are 296 for a ruling (C-291 to C-295
are kept for Atmosphere Groups) and 135 for an owner question.

**Private spaces are on (2026-12-27).** §7: C-283 is superseded by C-290, and
its gate and words are out of the app. 03 §2.8.2, 06 §2.27, 13 §2.4 and §16.3 and
`account-deletion.md` §13 say what the web says again. The next free numbers stay
296 and 135.

**Atmosphere Groups, the network (2026-12-28).** §7: C-291 (signing in as a
group), C-293 (its picture) and C-295 (its invites by push) new. §4.1, §4.6,
§4.7 and §6.1 have the files and the actor. 03 §1.25, §2.4.15, §2.5, §2.8.17 and
§5.6a have the rest. The next free numbers are 297 for a ruling (C-292, C-294 and
C-296 are kept for the rest of Atmosphere Groups) and 135 for an owner question.

**Atmosphere Groups, the store (2026-12-28).** §7: C-292 (the names, the one
store and its waits) and C-296 (when it reads again) new. §3, §3.9, §3.15, §4.1,
§4.6 and §6.1 have the class, its key, its files and its suites; `StoreSignOut`
takes `groups:`. 02 §1.17, §2.23a, §3.8, §3.10 and §5.13a have the rest. The next
free numbers stay 297 (C-294 is still kept) and 135.

**Atmosphere Groups, the lists and a group's page (2026-12-28).** §7: C-294
(where the screens differ from the web) new. §4.1 has the files. 13 §2.4, §4.3,
§6.2 and §6.10, 05 §2.31.5 and `web-faults.md` AD have the rest. The next free
numbers stay 297 and 135.

**Atmosphere Groups, the sheets and New group (2026-12-28).** §7: C-294 has theirs
too. §4.1, §4.6 and §6.1 have the files. 13 §6.7, §6.10, §8.2, §8.4 and §8.5, and
`web-faults.md` AE, have the rest. The next free numbers stay 297 and 135.

**Atmosphere Groups, the data layer gone over again (2026-12-28).** §7: C-297
(what is written whole is read again first) new; C-296 reads the profiles and
rosters again too. 02 §2.23a, 03 §2.8.17 and §3.4, 13 §6.10 and `web-faults.md` AF
to AJ have the rest. The next free numbers are 298 for a ruling and 135 for an
owner question.

**Atmosphere Groups, a group's page (2026-12-28).** §7: C-298 (a group can be
reported) new. §3.14: `.group(uri:)` takes a handle or a DID too, and `RouteHints`
New group's kind. §4.3 has the files. 13 §1.1, §1.2 and §6.10, 10 §9.6 (`Avatar`'s
`picture:`), `web-faults.md` AK and `app-review.md` have the rest. The next free
numbers are 299 for a ruling and 135 for an owner question.

**Atmosphere Groups, gone over by others (2026-12-28).** §7: C-299 (what goes on
around a group's write and read) and C-300 (VoiceOver in a sheet) new. 02 §2.23a
and §5.13a, 03 §2.8.17 and §5.6a, 10 §8, §9.6 and §9.7, 13 §6.2, §6.10 and §7.7,
and `web-faults.md` AN to AQ have the rest. The next free numbers are 301 for a
ruling and 136 for an owner question (135 is the colour picker's, I-135).

**The merge with `main`, gone over (2026-12-28).** §7: C-301 (a challenge in an
Atmosphere Group) and C-302 (Delete account and those groups) new. The front
matter: D-37 is on `main`. §3.9: `tracker-bsky-graph-<did>`. §4: the files and
suites of D-36, D-37 and Atmosphere Groups that it didn't name. The app's tests
ran over D-36 and D-37 for the first time, and three needed mending, no screen
among them: `TrackerRowTests` still wanted the icon on its solid (10 §3.3: the
tint), `DesignSourceTests` met a sample hex in the previews and the gallery
(`TrackerLabel.ownSample` now), and `BskyGraphUITests` looked on a phone for the
suggestions only an iPad has (13 §2.11). The next free numbers are 303 for a
ruling and 136 for an owner question.

**The whole of it, run (on 28 and 29 December 2026).** The package, the app's tests
and the interface's over the merged tree, on both simulators: the README's "Status"
has the counts and its log what was mended. No ruling and no question is new, so the
next free numbers are still 303 and 136.

**The tagline, the cards and the landing (2026-12-31).** The front matter has the
three web changes. §7: C-303 (the web landing's iPhone and iPad section, which the
app doesn't draw) new. Nothing of the Swift was compiled or run: the session was
on Linux with no toolchain. The next free numbers are 304 for a ruling and 137
for an owner question (I-136 is the pressable landing's, from `main` the same day).

**The free limits (2026-12-31).** §7: C-304 new; §8: I-6 amended. TrackerKit was
built and its tests run on Linux; the app's files were only parsed. The next free
ruling is 305, the next owner question 140.

**A challenge's window inside one month (2026-12-31).** The front matter has
it. No ruling and no question is new; web-faults has AX (AW went to `main`'s
path through a list the same day), and its next free letter is AY. With
`main`'s C-305 and I-140, the next free ruling is 306 and the next owner
question 141.

**Someone else's tracker's tile (2026-12-31).** The web's `e49254e4`, carried
(the front matter, "From the web's polish of 2026-12-31"; 10 §9.9, 13 §2.10 and
§5.6). No ruling and no question is new.

**A Discover tile says only its kind (2026-12-31).** The web's change of that
day, carried (the front matter, "From the web's change of 2026-12-31 to
Discover"; 06 §2.5, 10 §9.9, 13 §2.10). I-80 is closed. No ruling and no
question is new.

**A Discover tile's sheet (2026-12-31).** The web's change of the same day,
carried (the front matter, "From the web's change of 2026-12-31 to Discover";
06 §2.5, 13 §2.10): a press on a Discover tile opens what it is in a sheet.
C-306 is new (the tile's name as a button, and what a press in the sheet leads
to waiting for the sheet to close; it was written as C-303, then as C-304, and
renumbered each time `main`, which had used that number the same day, was
merged in).

**The board first, the boot's sidebar, and two widgets (2026-12-31).** `main`
merged in (the board first, the tagline, the pressable landing, our group
host), and what its sessions left for a Mac carried: I-137 and I-138 settled
as C-307 and C-308, and the tab bar's height (the front matter). The package
ran over `main`'s Swift, edited on Linux, for the first time. §7: C-309, a
tracker's own widget and the Log widget; §8: I-141; §2: their kinds; §3.17:
`WidgetSnapshot.figures` and `loggedDays`. Both widgets were put on the
iPhone simulator's Home Screen and corrected against what was seen there
(21's update log). I-136, the landing that takes presses, is still open. The next free numbers are 310 for a ruling and 142 for a question (`main` took C-304, C-305, I-139 and I-140 while this was built, so what is here was renumbered before `main` was merged in again: the rulings were written as C-305 to C-307 and the question as I-139).

**The landing takes presses (2026-12-31).** §8: I-136 SETTLED as (b). §7:
C-310 new (it was written as C-308, which `main` then gave to the boot
screen's chrome, and renumbered before it was merged). 05 §2.32.3 and
§5.13.6, 10 §9.9 and 11 §10.1a have the rest. Built and run on a Mac (the
README's log has the counts). The next free ruling is 311, the next owner
question 142.

**The web's Search and commands (2027-01-01).** §7: C-318 new (the app keeps
its own keys and the words of its Keyboard shortcuts choices; written as
C-311, which the terms step also took, and renumbered as the two met). §8:
I-147 new (written as I-144; `main` gave I-144 and I-145 to the badge and to the pages
under You while this was built, and I-146 to the Support card just after,
so it was renumbered before `main` was merged in). Not carried: no Swift
changed, on Linux, where nothing of the app is built. The next free ruling
was 319, the next owner question 148.
