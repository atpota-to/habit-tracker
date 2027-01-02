# Link previews (cards and page tags)

A link to the app shows a preview wherever it is pasted: a 1200×630 card and a
title and description. Decision D-44 (`docs/design/decisions.md`) says what
each address shows; this file says how.

| The address | What a link reader gets | The card |
|---|---|---|
| A page a visitor can open: a profile (also what its Share button gives), a tracker, a challenge, an entry, a group | the app's shell with that page's tags (`api/page.js`) | the page's own, from its public records (`/api/og?path=…`) |
| The news about the app, and one update (`/updates`, `/updates/<rkey>`; D-68) | the app's shell with that page's tags, and the address of its record | the page's own; the list's needs no read |
| The feedback board, and one piece of feedback (`/feedback`, `/feedback/<did>/<rkey>`; D-61) | the app's shell with that page's tags | the page's own: the top of the board, or what the feedback says |
| The plain public pages (`/privacy`, `/terms`, `/contact`, `/create-account`, `/community`) | the app's shell with that page's tags | the page's own, its heading and a line; no read |
| An old share link (`/s?…`, which the app made until 2027-01-01) | the share page's tags (`api/share.js`) | the share's own, from its params (`/api/og?kind=…`) |
| Anything else (`/`, the sign-in, Settings, an editor, a space, an address that is none) | `index.html` and its default tags | the app's own (`/api/og`) |

All three cards are one look, the Board. Everything is on the **frontend**
Vercel project, the app's own origin, where links point.

## The pieces

- **`src/utils/pagePreview.js`** (pure): which card an address gets
  (`previewTarget`), and each card as a model: `homeCard`, `profileCard`,
  `trackerCard`, `challengeCard`, `entryCard`, `groupCard`, `newsCard`,
  `updateCard`, `feedbackCard`, `feedbackItemCard`, `plainCard`, `shareCard`. A
  model is words and figures (`meta` for the page's title and description,
  `panel`, then `tiles`, `standings`, `feedback` or `words`), with no layout in it. The
  privacy rules live here.
- **`og/read.js`**: `cardFor(address)` reads what a page's card needs, with
  no session, and hands it to those builders. It never throws: an address
  with no card of its own, or a read that failed, is the home card.
- **`og/board.js`**: `drawCard(model)` lays a model out as a Satori element
  tree. It reads no network.
- **`og/tags.js`** (pure): a page's `<title>` and meta tags, and the shell
  wearing them.
- **`api/og.js`** (Edge, `@vercel/og`): the PNG. `?path=<address>` is a
  page's card, `?kind=…&title=…` a share link's, and no params the app's own.
- **`api/page.js`** (Edge): the shell with a page's tags, for link readers.
- **`api/share.js`** (Edge): the share page at `/s`, for links made before
  2027-01-01 (below).
- **`vercel.json`**: which requests go to `api/page.js`.
- **`index.html`**: the default tags, filled in at build by
  `vite.config.js`'s `appWords` plugin.

`og/` is outside `api/` so Vercel doesn't deploy its files as functions, and
outside `src/` because the app never runs it. The two functions export only
their handler and `config`.

## The Board

An image can't follow the reader's theme, so the card is the light one.

- **The page** is `--canvas`. Left, an ink panel (`--ink`, 440×558) says who
  or what the link is: the mark and the name at its head, then at its foot a
  face and a name with a handle, or a label ("Challenge", "Group", "Streak")
  and a title. Right (674×558), the record as the app's board tiles.
- **A tile** wears its tracker's colour: the label's light `-tint` as its
  ground, `-ink` for its second voice, `-mark` for the week's drawing. A
  colour of the owner's own (a hex, D-37) gets the roles
  `src/utils/customColor.js` derives for it. Its emoji sits on a white tile,
  as every screen draws a tracker's mark on a tint. A tile that is nobody's
  tracker (a share link's words, a group's line) is white with a hairline.
- **One tile or several.** A profile shows up to four tiles in a grid (one
  fills the area, two stack, three are two over one). A tracker, an entry
  and a share link show one large tile. A challenge shows its standings: a
  rank, initials, a name, a figure, and a bar that is the row's share of the
  leader's. The feedback board shows its top four: the votes under an arrow,
  what each says, then its kind, its status and its replies. With nothing to
  chart, one tile of words.
- **The week** under a figure is the tracker's own drawing: bars for an
  amount or a time, day boxes for a yes or no (today still to log is a
  dashed outline), a line for a rating, boxes for a project's steps. A
  measurement (a weight: an amount whose goal doesn't add its days up) is a
  line between the week's own low and high, by the board's rule for a trend
  (`boardTiles.js`), since bars from zero would say nothing of 71.4 against
  71.2. A workout's week is charted by its public distance column. The
  app's own card also draws a ring, for its sample Water.
- **Fitting.** Lines are estimated from the words (these faces average about
  half an em a character) and the largest size that fits is drawn. A figure
  keeps to one line down to 60px before it takes a second; a handle, one
  long word, gets smaller before it breaks. Every block has a most lines and
  ends with an ellipsis. No block is balanced: Satori (`@vercel/og` 0.6.8)
  never returns from a block that balances and breaks words at once.
- **A word led by a mark.** Satori never starts a line with a word that
  begins with one of `, . ! ? : - @ ) > ] } % #`. A line that comes to
  `@alex.bsky.team`, `#running` or `- and so on` doesn't turn: it runs on
  past its box, and a bio is full of such words (found on the first deploy,
  where a bio ran off its tile to the card's edge). So a text with one is
  not handed to Satori as a block. `og/board.js#flow` lays its words out
  side by side, each its own element, and the layout turns them, so any
  word may start a line. The ellipsis is then the card's own: the text is
  cut by each face's real widths (`ADVANCES`, the two latin files' advances
  for U+0020 to U+007E, which `check-link-previews` reads out of the font
  files and holds the table to; Satori measures a word as the sum of its
  characters', so these are the widths the layout turns on). Past ASCII a
  width is a guess on the wide side, and should one be short, the lines
  past the most are clipped. Such a text's size is picked by the same
  widths (`fit` with the face named), so a handle that fits a line whole at
  a smaller size is never broken at a larger one. A text with no such word
  is Satori's block as before, its size by the estimate. Two things were tried first and are not the answer: an unseen
  joiner in front of the word (neither face has one, and a character no
  face has sends Satori to Google for a font), and tying the word to the
  one before it with a no-break space (a row of handles becomes one word,
  which then breaks in the middle of a name).
- **Type**: Gabarito 800 for names, titles and figures; Rethink Sans 500 for
  the rest (spec §3.4). The `.woff` files come from the `@fontsource`
  packages (Satori reads woff, not woff2), fetched with `new
  URL('../node_modules/…', import.meta.url)`, the pattern Vercel documents
  for an edge function's font. Satori keeps one file per name and weight, so
  the latin-ext files (Ł, ź, ą) are registered as `Gabarito Ext` and
  `Rethink Sans Ext` and each face is a list, latin first. If the files
  can't be read the card still renders, in `@vercel/og`'s bundled sans.
- **Colour**: the canvas, the ink, a tracker's own colour and the mark's. No
  status colour, no gradients. Every colour in `og/board.js` is a literal
  that copies `src/ui/tokens.css` and names its token in a comment;
  `check-link-previews` holds each to the token.
- **Emoji** are pictures Satori fetches from `cdn.jsdelivr.net` (Twemoji,
  `@vercel/og`'s default). An instance keeps the ones it has fetched. When
  they can't be fetched, or take more than six seconds, the card is drawn
  again with no emoji at all, so a card never fails for want of one.
- **A face** is the account's picture, fetched by `og/read.js` and handed
  over as a data URL; with none, or one that isn't a JPEG or a PNG, the
  initials on a tint. Satori can't draw a WebP (it throws), and Bluesky's
  picture host answers with one whatever `accept` asks for, unless the
  address ends in a format. The address Bluesky gives for a face has no
  format at its end (it once ended `@jpeg`), so every face on the first
  deploy was initials. `og/read.js#drawable` asks an address of that shape
  (`…/img/avatar/plain/<did>/<cid>`, on any host: another AppView running
  the same code gives the same shape) for its `@jpeg`. Any other address is
  asked as it is.

## A page's card

`cardFor(address)` in `og/read.js`. Everything it reads is public and needs
no session:

- **The account's host**: its records, by `com.atproto.repo.getRecord`. The
  host is found from the address's handle or DID (`resolveHandle` on the
  public AppView, then the DID document from the PLC directory or, for a
  `did:web`, its `.well-known/did.json`), through
  `utils/appViewService.js` and `utils/plcDirectoryService.js`.
- **Bluesky's AppView**: a profile and a face (the app's own profile record
  wins field by field, `utils/profile.js`).
- **Microcosm**, for the feedback board alone (D-61): its index says which
  feedback there is and how many voted and replied, its cache has the few
  pieces a card shows. The two addresses are `constants/feedback.js`'s.
- **This app's AppView**: the views the app's own public pages read, through
  PostgREST with the anon key (`VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`,
  read from the function's environment): `trackerapp_tracker_discovery`,
  `trackerapp_feed_entries`, `trackerapp_levels`,
  `trackerapp_challenge_leaderboard` (`sql/039`; the column `measure` says
  what a total is) and a count of
  `trackerapp_challenge_participant_records`.

| The page | Its address | The panel | The tiles | The page's words |
|---|---|---|---|---|
| A profile | `/profile/<actor>` and its tabs | face, name, `@handle`, level | up to four public trackers, those with something this week first | "Alex Rivera (@alex…)", the bio |
| A tracker | `/profile/<actor>/<its collection>/<rkey>`, `/history` too | its owner | its figure this week, its goal, the week | "Run · Alex Rivera", its goal and what it is about |
| A challenge | `/challenge/<did>/<rkey>` or its permalink | "Challenge" ("Community challenge" for the app's own, D-81), its name, its rule, people and dates | the top four of the board; the rule in words when there is no board | "Autumn kilometres · a challenge on Ethogram" |
| An entry | `/activity/<did>/<rkey>` or its permalink | who logged it, the day | what was logged, in the Friends card's words; a public route as a line | "Run: 8 km · Alex Rivera" |
| A group | `/friends/groups?group=<handle or DID>` | "Group", `@handle` | "Sign in to see this group." | "@longrun… · a group on Ethogram" |
| An invite to the app | `/invite/<actor>` | the face and "Mira Okafor invited you", the app's line | the sample week, as on the app's own card | "Mira Okafor invited you to Ethogram" |
| An invite to a challenge | `/invite/<actor>/challenge/<did>/<rkey>` | the challenge's, under "Mira invited you to" | the challenge's | "Mira Okafor invited you to Autumn kilometres on Ethogram" |
| An invite to a group | `/invite/<actor>/group/<handle or DID>` | the group's, under "You’re invited to" | the group's | "You’re invited to @longrun…" |
| The updates | `/updates` | the app's line, as on its own card | "Updates" and what they are, in words; no read | "Updates", what they are |
| One update | `/updates/<rkey>`, read from the app's own account's host; no moderator is asked | "Updates", the day | its title and its summary | its title, its summary |
| The feedback board | `/feedback`, whatever its query | "Feedback", what it is for | the top four as the page has them (pinned first, then by votes; nothing hidden or finished); with nothing to show, or a read failed, "Found a bug, or want something the app doesn’t do? Say so here." | "Feedback", what it is for; no read |
| A piece of feedback | `/feedback/<did>/<rkey>` | who sent it, the day | its kind and status, its title, the start of its text, its votes and replies | "Let a week start on Sunday · Feedback", the start of its text |
| A plain public page | `/privacy`, `/terms`, `/contact`, `/create-account`, `/community` (D-81: what it is, never which are on) | the app's line | its heading and a line on what is there | the same |

Some things to know about what a card says:

- **A snapshot.** A card is what was true when it was drawn, and a reader
  keeps it as long as it likes. So a challenge's dates are said as dates
  ("1 to 31 Oct"), never as time left.
- **Whose units.** Figures read in the system the owner saved in their
  preferences, else metric (a server has no region to go by).
- **Whose today.** "This week" is the week in UTC. Near midnight it can
  differ from the owner's by a day.
- **Any locale.** Dates are formatted with a fixed locale and zone, so a
  card reads the same wherever the function runs.
- **The page's words read less.** `api/page.js` asks for `depth: 'words'`:
  no picture, no entries, no board. A tracker's description then has its
  goal and what it is about but no figure, since a title a reader keeps for
  days should not carry one.
- **A group says its handle only.** A group's name, about and members are
  kept in its space and are not public, so no card can say them. Only a
  group that published an `org.atgrp.declaration` (it asked to be found)
  gets a card at all.

**Feedback goes by its owner's word and the moderators' they named**
(`docs/FEEDBACK.md`), here as on the page: statuses, pins and hides are read
from those people's own repos (`og/read.js#boardOf`), since an index would
answer with anyone's. With one of those repos unread, what they hid isn't
known, so the board's card says only what the board is for and a piece of
feedback gets the home card, both kept a minute. A count the index didn't give
is left out, never a 0. The board's card counts at most the newest 50 pieces
and reads the 8 that may lead, a few requests at a time. Its page isn't public
signed out, so a visitor who follows the link lands on the sign-in, but the
records are public and userinput.app shows them, so the cards say nothing that
isn't.

**Pages that keep the app's own card on purpose**: `/` and the sign-in, which
it describes; Groups with no group named; and pages that are someone's own
(Home's places, Settings, Notifications, Achievements, the leaderboard, which
only people signed in see).

### Invites

An invite (D-78) has an address of its own, `/invite/…`
(`utils/inviteLink.js`), since a page's address with `?ref=` on it would show
the page's card and say nothing of who is asking. A person who opens one never
stays there: `main.jsx` keeps who invited them on the device and goes to what
the invite is to.

**Anyone can type such an address**, so a card names somebody only when it would
be true to:

- The account uses this app: its own host lists records of ours
  (`describeRepo`), as `friendsService.js#loadAccountHere` asks. Any other
  handle gets the app's own card, or the challenge's with nobody named.
- No moderator took it down.
- Beside a challenge, only its maker or somebody who is in it, both of which its
  page says already.
- Beside a group, never: who is in one isn't public. A group that isn't declared
  gets the app's own card, as its page does.

A challenge's invite is the challenge's own card (`challengePage`), so whatever
keeps that from showing keeps this from showing.

## What never reaches a card

A preview is a broadcast surface, as the feeds and public profiles are
(`CLAUDE.md`, Privacy). Each of these gets the home card, byte for byte, and
its page the app's own words:

- a tracker that is **Off your profile** (`visibility` other than `public`),
  and any entry of one;
- an entry **moved off the profile** (D-38: `entryOnProfile`);
- anything **in a space**: a `/space/…` address, a group address that is a
  space URI. These ask nothing of the network at all;
- a group with **no declaration**;
- anything **a moderator took down** (D-66, `docs/MODERATION.md` §4): a
  hidden tracker, check-in or challenge, a check-in on a hidden tracker, and
  every page of an account that isn't shown. An account only kept off feeds
  keeps its cards: its pages still open;
- a piece of **feedback a moderator of the board hid**, and one that is on
  another board;
- an address that names **nothing** (no such handle, no such record), and
  every address that isn't one of the pages above (an editor, a log, Settings).

And inside a card that is drawn:

- a form's **private or off-profile columns** never appear: the index's rows
  pass through `feedItem.js#broadcastItemFields`, an entry's record through
  `feedItemFromRecords`;
- a **route** is drawn only when the entry's own public record carries one
  (D-28). A route kept in a private part is never read;
- a profile's tiles are its **public trackers** only (the discovery view
  lists only those, and the card holds each to `visibility: 'public'` again).

A private value has no way in: private parts live in a space, which nothing
here can read.

## The reads, and their limits

Every answer `og/read.js` gets is a stranger's word, and the hosts it asks
are named by strangers (a DID document names any host it likes). So:

- only **https**, to a **name** with a dot in it: no IP address in place of
  one, no `localhost`, `.local`, `.internal`, `.localdomain` or `home.arpa`,
  no port, no credentials in the URL (`mayAsk`);
- **no redirect** is followed, except one hop for a picture, held to the
  same rule;
- an answer over **600 KB** (1.5 MB for a picture) is dropped; each request
  has **3.5 s** and a whole lookup **8 s** (4 s for a page's words);
- the record's URI is worked out from the address, never taken from the
  host; a handle a DID document claims is shown only when it resolves back
  to that DID; a face is drawn only when its first bytes are a JPEG's or a
  PNG's, whatever the host calls it;
- words are drawn as text and written into HTML escaped (`og/tags.js`), so
  nothing a stranger wrote becomes markup.

**What this does not do.** The backend's Node functions look a name's
addresses up before connecting (`backend/lib/hosts.js`), so a public name
that points at a private address is refused. An edge function can't: it has
no DNS lookup. The checks above are on the name alone. At Vercel's edge
there is no private network of ours for such a name to reach, which is why
this was accepted, but it is a weaker check than the backend's and should
not be copied to a function that runs beside anything private.

**A failed read is never read as none** (architecture rule 9). `cardFor`
says `settled: false` when a read failed: the account's host down or out of
time (the home card, for want of an answer), or one of the index's views not
answering (the page's own card, less what that view would have said: a
tracker with no figure rather than a week of nothing, a challenge with no
board and no count of people). An unsettled card is kept a minute, not an
hour.

**The index is asked first whether the page is taken down**
(`og/read.js#standing`: one GET to `rpc/trackerapp_moderated` naming the
page's account and records, D-66). Hidden or not shown: the home card,
settled. **When the index doesn't say, the card is the home card too,
unsettled**: a hidden record's card is never drawn on a guess, and the cost is
that while the index is down every page previews as the app's own card, asked
again a minute later. That is the choice the app's own pages make (they wait,
or say they didn't load) and blocks make (a failed block read fails closed).
An index from before `sql/038` has no such function (PostgREST's `PGRST202`):
nothing is hidden there, and the card draws. With no index configured at all,
the same. A profile's tiles and a tracker's figures come from
`trackerapp_profile_trackers` and `trackerapp_profile_entries`, a challenge's
board from `trackerapp_challenge_standings`, each falling back to the view it
stands beside where the index has no `sql/038`.

## A page's address

A link reader fetches the page's own address and doesn't run the app, so the
tags have to be in the HTML it is handed. `vercel.json` sends `/profile/…`,
`/challenge/…`, `/activity/…`, `/friends/groups`, `/updates…`, `/feedback…` and
the five plain public pages to `api/page.js` when the request's `User-Agent` is a link reader's or a crawler's; everyone else gets
`index.html`, as before.

- **The rule** matches `bot`, `crawler`, `spider` and the readers that say
  none of those (`facebookexternalhit`, `WhatsApp`, `Cardyb`, which is
  Bluesky's, `Iframely`, `Mastodon`, a few more). It leaves out the bare
  words `Twitter`, `LinkedIn`, `Slack`, `Discord` and `Telegram` on purpose:
  those apps' in-app browsers carry them, and a person must get the app. The
  readers of all five say `bot` (`Twitterbot`, `LinkedInBot`, `Slackbot`,
  `Discordbot`, `TelegramBot`).
- **The updates have a second rule** (D-68): `/updates…` goes to `api/page.js`
  also when the request has no `sec-fetch-dest` header, whatever it calls
  itself. Every current browser sends that header and other programs don't,
  and what checks that a page and a standard.site record are the same thing
  may have any name. A person whose old browser sends none gets the app with
  the tags in it. Not seen on Vercel yet (`docs/UPDATES.md`).
- **The answer** is this deployment's `index.html` with the default tags
  swapped for the page's (`og/tags.js#dress`), so a reader that does run
  scripts, or a person the rule caught by mistake, still gets the app at the
  same address. Nothing redirects. If the shell can't be read (a protected
  preview deployment answers with a sign-in page), a bare page with the tags
  and a link to `/` is sent.
- **Its tags**: `<title>`, `description`, `canonical` and `og:url` (the
  address less everything but a group's `?group=`, so a referral code makes
  no second page), `og:type`, `og:site_name`, `og:title`, `og:description`,
  `og:image` with its size and alt, and the `twitter:` four. A page with no
  card of its own claims no address and points at `/api/og`. A read that
  ran out of time says the app's words but points at the page's picture,
  which asks again. The updates' pages add `<link rel="site.standard.publication">`
  or `<link rel="site.standard.document">` with the record's address.
- **Never kept at the edge**: `cache-control: public, max-age=0,
  must-revalidate` and `vary: user-agent`, since the same address answers a
  person with `index.html`.
- **The service worker** is no part of this: a link reader has none, and
  `/api/` never falls back to the shell (`navigateFallbackDenylist`).

## The links the app gives

Every link the app gives is a page's own address
(`src/utils/appLink.js#buildAppLink`) or an invite's
(`src/utils/inviteLink.js#invitePath`, D-78),
so what it shows where it is pasted is that address's card. None goes through `/s` since 2027-01-01.

| What is shared | The link | Its card when pasted |
|---|---|---|
| A profile (`friends/share.js#profileLink`) | `/profile/<handle>` | the profile, with its public trackers |
| The app, as an invite (`#inviteLink`, `referralInvitePayload`) | `/invite/<handle>` | who is asking |
| A challenge (`challengeInvitePayload`) | `/invite/<handle>/challenge/<did>/<rkey>` | the challenge and its standings, and who is asking |
| A group (`groupInvitePayload`) | `/invite/<handle>/group/<handle or DID>` | the group, where it is declared |
| A tracker, yours or anyone's (`friends/share.js#trackerLink`, P19.7) | `/profile/<did>/<nsid>/<rkey>?ref=<handle>` | the tracker |
| One log (`#entryLink`, P19.7) | `/activity/<did>/<rkey>?ref=<handle>` | the log |
| A chart (`chartSharePayload`) | `/profile/<did>/<nsid>/<rkey>?ref=<handle>`, its tracker | the tracker |
| A board, a check-in's summary | `/profile/<handle>?ref=<handle>` | the profile |
| A tracker's own post (`accountabilityPost`) | `/?ref=<handle>` | the app's own |

`?ref=`, or the name in an invite's address, is who shared it, so a sign-up
through the link is credited to them, when the person says so. Invites given
before 2027-01-02 (`/?ref=<handle>`) still count. An invite stands over a plain
`?ref=` link opened after it.
Share on a profile carries none, as the owner asked (2027-01-01). Nothing else
rides in a link: no title and no figure.

**Share is offered where the link has a card of its own, and nowhere else**
(`src/utils/recordShare.js`): a public tracker, and a log that shows on its
owner's profile. One off the profile or in a space would give the app's own
card, so the menus have no Share for it. Before P19.7 these addresses had their
cards and nothing in the app gave the links. Asked on the live site as Slack's
and iMessage's readers on 2027-01-02, both kinds answer with their own title and
picture, `?ref=` and all.

**A Bluesky post the app composes doesn't depend on its link's card.** It
carries its own title and picture (below), so a check-in's post still shows
the check-in.

## A post's card, and old share links

The picture on a composed post is `/api/og?kind=…`, built by
`src/utils/og.js#ogImageUrl`; a `/s?…` link out there in an old post draws the
same card. Query params drive it: `kind`
(`challenge|log|goal|record|streak|referral|profile|invite`), `title`,
`subtitle`, `value`, `unit`, `handle`. `value` and `unit` arrive formatted in
the sharer's units (D-25); the card and `/s` convert nothing. `hue` is still
accepted from older links and ignored.

- **The panel**: the kind's label (`Streak`, `Personal record`, `Invitation`
  for both `invite` and `referral`; an unknown kind reads `Progress`), the
  title, the `@handle`. The handle is left off when the title already names
  it (a referral's "Join @handle on …"): one fact, one place.
- **The tile**: the figure with its unit and the subtitle under it; with no
  figure, the subtitle as words. It is the plain white tile: the params
  don't say the tracker's colour or emoji.
- **No private figure** is ever put in a share's params: they come from the
  post's payload, which reads only public columns (`utils/shareText.js`,
  `utils/shareBoard.js`).
- No `kind` and no `title` is the app's own card.

**`api/share.js`** at `/s` (the `vercel.json` rewrite `"/s" → "/api/share"`)
answers the links made before 2027-01-01, which posts already published carry,
so it stays. It returns the share's `og:*` and `twitter:*` meta, with `og:image` at
`/api/og` built from the same params, then redirects a person into the app,
keeping the `?ref=` referral code. Its page body (seen only for the moment
before the redirect) is the page colour, the mark and one link, "Continue to
Ethogram". Its redirect is always a path on the app's own origin: a `to`
that resolves elsewhere lands on Home, and leading slashes collapse to one.
Its answer depends on its address alone, so the edge keeps it for a day and,
for a week after, answers with the one it has while it asks for another
(`s-maxage`, `stale-while-revalidate`); a browser keeps it five minutes. Every
deployment starts with an empty cache.

### The route

A check-in summary's share may draw one workout's route (P8.6, D-28 decision
3): a line, no map, no tiles, no street names, nothing fetched.

- **Params**: `route`, an encoded polyline (Google's algorithm) at precision
  4, and `color`, the route's tracker's colour: a label id or, for a colour
  of the owner's own (D-37), its hex. Anything else reads `grey`.
- **Public only**: the summary's payload puts them in only when exactly one
  shared answer (a public tracker outside any space, no entry moved off your
  profile) carries a route, and that route is its PUBLIC entry's own
  (`utils/fieldPrivacy.js#broadcastRoute`). `utils/og.js#ogRouteParam` makes
  it coarse from the STORED line, whose first and last 500 m were cut off
  before it was written: at most 80 points, at most 600 characters
  (`utils/route.js#coarseRoute`). No other payload carries one.
- **Bounded**: `api/og.js` takes `route` only as an encoded polyline's
  characters (ASCII 63 to 126), at most 1,200 of them, and never clamps it
  (a cut polyline would draw a wrong line); one that fails, or decodes to
  fewer than two points, or to one place, draws nothing, and the card is
  exactly the card without it.
- **Where it sits**: a 236px box at the tile's foot, right of the words, the
  line projected into it (`utils/route.js#projectRoute`: equirectangular,
  north up, its aspect kept). The line is 8px with round caps and joins, the
  start a ring and the end a dot (they differ by shape, never colour, as the
  app's `RouteLine` draws them).
- **Its colour**: with a route drawn the tile wears the tracker's colour
  (its tint, the line in its mark, which holds 3:1 on the tint). `color`
  with no route draws nothing: the card is the card without it.
- An entry's page card draws a route the same way, from the entry's own
  public record.

## How long a card is kept

| The card | `cache-control` |
|---|---|
| A post's or an old share link's, and the app's own | a day (`max-age=86400, s-maxage=86400`): its params are all it is |
| A page's, settled | an hour (`3600`) |
| A page's, unsettled (a read failed) | a minute (`60`) |

Beyond that, each service that shows a preview keeps its own copy for as
long as it likes (often days), and most offer no way to make them ask again.
A tracker set to Off your profile stops getting a card within the hour, but a
preview already posted somewhere stays as it was drawn. The honest sentence
is the one the app already says about public records.

## The app's name and origin

Every surface here takes the name and the tagline from
**`src/constants/app.js`** (`APP_NAME`, `APP_TAGLINE`, `APP_DESCRIPTION`): the
card's wordmark, the page tags, the share page. `APP_ORIGIN` is where the
default `og:image` in `index.html` points (an `og:image` must be absolute); a
build's `VITE_APP_URL` wins over it. `api/page.js` and `api/share.js` use the
request's own origin, so a preview deployment's cards are its own.

## How the two channels use it

- **Bluesky posts the app composes** attach the card as the embed's
  thumbnail: an `app.bsky.embed.external` record is self-contained, so the
  card service doesn't refetch the link's tags. `postService.sendComposedPost`
  fetches the `/api/og` PNG (same origin) and uploads it as a blob
  (≤ ~1 MB) into `external.thumb`: best effort, never blocking the post.
- **A link pasted anywhere** is fetched by that service's reader: a page's
  address answers with the page's tags, an old `/s?…` link with its own.

## Deployment notes

- `@vercel/og` and the two `@fontsource` packages are frontend dependencies.
- The functions are independent of the Vite build. Vercel deploys each
  `api/*` file as a function whatever the framework preset; `/api/*`, the
  `/s` rewrite and the link readers' rewrites are matched before the
  fallback to `/index.html`, which answers every address but those under
  `/assets/` (`docs/design/data-map.md` §5.5).
- A page's card needs `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` in
  the frontend project's environment at run time, not only at build. Without
  them every card still draws, with nothing from the index (a tracker says
  what it is, with no figure).
- The emoji need `cdn.jsdelivr.net` to answer; without it cards draw with no
  emoji.
- **Size.** `api/og.js` carries `@vercel/og` (its renderer is a 1.3 MB wasm
  file), the four font files and now the card models and the reads. Bundled
  with esbuild as a rough stand-in for Vercel's bundler, the code this
  feature added is about 50 KB gzipped, on a function that was already about
  0.8 MB gzipped. Edge functions have a size limit that depends on the plan
  (1 MB gzipped on Hobby and 2 MB on Pro, as last read; not re-checked
  against Vercel's docs when this was written). If a deploy fails on size,
  the fix is to move the reads out: a second function without `@vercel/og`
  returns the card's model as JSON and `api/og.js` only draws it.
  `api/page.js` has no renderer and is about 50 KB gzipped.
- Everything degrades: if the functions aren't deployed, a preview is the
  default one or none, composed posts go out without a thumbnail, and the
  app is untouched.

## What the first deploy showed

Merged to `main` and deployed on 2026-12-31. Asked from outside with `curl`
that day, not by a real link reader:

1. **The build.** Both Vercel projects built and deployed, so `api/og.js`
   fits the size limit (Deployment notes, "Size").
2. **The rewrite's rule.** With the `User-Agent` of Bluesky's Cardyb,
   Slackbot, Discordbot, `facebookexternalhit`, Twitterbot, iMessage and
   WhatsApp, a profile's address answers from `api/page.js` (`vary:
   user-agent`, the page's own tags, `og:image` at `/api/og?path=…`); with
   desktop Chrome's and iPhone Safari's it answers `index.html`.
   `/friends/groups` with no group gets the default tags, and `/s` answers
   from its own function as before.
3. **The address the function is handed.** A group's `?group=` comes
   through: `/friends/groups?group=<handle>` gets the group's tags and card.
4. **The shell fetch.** A reader gets the app's shell with the tags in it.
5. **The emoji** are drawn at the edge.
6. **The index at the edge.** `process.env` has `VITE_SUPABASE_URL` and
   `VITE_SUPABASE_ANON_KEY`: a real profile's card has its trackers as tiles
   and its level, and a real tracker's card its figure.
7. **Real records.** A profile (two real accounts here, and two Bluesky
   accounts that don't use the app, which get their name and bio), two
   number trackers, a form, three entries and a declared group each drew
   their card, in one to two seconds, kept for an hour. An address that names nobody,
   a group that isn't one and a space's address got the default tags.

**Two faults it showed**, both mended after it and both now checked:

- **Every face was initials.** Bluesky's picture host answers with a WebP
  and the address has no format at its end ("A face", above). The sample
  host in the checks answered a JPEG for any address, so nothing caught it;
  the sample account's face is now at an address of Bluesky's shape, on a
  host that answers as Bluesky's does.
- **A bio with handles ran off its tile**, to the card's edge ("A word led
  by a mark", above). No sample text had a word led by a mark at the end of
  a line. The check now draws such a card and looks at the picture: the
  strips beside the panel and the tiles hold only the canvas.

## What only a deployment can show

Still unseen:

1. **A real reader.** Paste a profile, a tracker and a challenge into
   Bluesky's composer, Slack, Discord and iMessage. Each keeps what it
   fetched, so use an address not pasted there before. `curl` with a
   reader's `User-Agent` shows what the server answers, not what a service
   does with it (how it crops the picture, whether it follows the canonical
   link, how long it keeps a card).
2. **A challenge with real records.** The index holds none yet, so its card
   (the rule, who is in, the standings) has only been drawn from samples.
3. **A route on a card**, a face from the app's own profile record (a blob
   on the account's host), and a tracker in a colour of its owner's: none
   of the real records has one.
4. **`redirect: 'manual'`** at the edge, which `og/read.js` relies on to
   refuse redirects. No host asked so far redirects. If the runtime follows
   them anyway, the reads still work; the redirect rule above is then not
   in force.
5. **A person's browser the rule catches by mistake** gets the same app, up
   to four seconds later. If one turns up, take its word out of the rule.
6. **The second mend above** (a bio of handles), deployed: seen in local
   renders, not yet at the edge. The first is: on 2027-01-01 a real
   profile's card had its face, beside four of its trackers.

The index has few real rows yet (`CLAUDE.md`, "The index"): two accounts and
eight trackers on the day of the deploy.

## Checking a change locally

`node scripts/check-link-previews.mjs` runs all of this in Node against the
preview harness's fakes (the sample account, a fake AppView, Bluesky and
repos), in UTC and `en-US` as an edge function runs: which address gets
which card, the cards' words, every privacy fallback byte for byte against
the home card, the host rule, the limits, the tags and their escaping, the
routing rule against real `User-Agent` strings, the colours against
`tokens.css`, a face asked for as a JPEG at an address of Bluesky's shape, a
drawn card with no ink past a box's edge when its words are handles, tags
and dashes, and the two faces' widths against their font files.
`node scripts/check-sharing.mjs` renders a share link's card with and
without a route.

To look at a card, import `api/og.js`, call its default export with a
`Request` and write the body to a PNG. Node's `fetch` can't read `file:`
URLs, which the edge bundle serves, so shim that one case (read the file) or
the card falls back to the bundled sans; both check scripts show how. Point
`globalThis.fetch` at fakes for a page's card, or leave it for a share
link's. Try the longest fields (an 80-character title, a 64-character
figure, a 40-character handle), a run of W's, and a bio of handles and
hashtags (`@a.example @b.example #one #two - and so on`); a render that
never finishes is the Satori hang above. Vercel's `has` rules don't run under
`vercel dev`, so the routing can only be seen deployed.
