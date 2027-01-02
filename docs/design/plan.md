# Concept D: build plan

The plan for replacing the Multitrack UI with Concept D (`docs/design/spec.md`).
It is meant to be picked up by any session, so keep it current.

There are no users yet, so the new UI **replaces the old one outright**
(decision D-7): no switch, no parallel tree. The legacy UI is deleted once the
new shell and sign-in exist (P2.11), and features come back as they're rebuilt.

## Next session: start here

Where the build stands (2026-11-05). Phases 1 to 8 are done. **Phase 8**
(units, metrics on a tracker, private fields, Areas, workouts, routes and
templates; D-24 to D-28, all decided) is built: P8.1 to P8.7, each verified,
then a final review of the whole of it (the session log's 2026-11-05 row).
Its open questions for the owner are spec §10.26 to §10.31 and the Known
gaps below. **Phase 9** (2026-12-16) is P9.1, the sign-in and several
accounts on anisota's pattern (D-29), and P9.2 and P9.3 (2026-12-17), pace
toward a goal: a date to reach it by, checkpoints, counting from a date and
Start again (D-30); what they leave open is spec §10.32 and §10.33. P9.4
(2027-01-01) is This year, a yearly goal with no date to pick (D-30 §14; web
only, iOS spec 00's I-151).
**Phase 10** (2026-12-17) is P10.1 to P10.3, Books and Films kept in
Bookhive and Popfeed (D-31); what it leaves open is spec §10.34 (TMDB's
terms and posters first). P10.4 (2027-01-01) is a book's place by percent
and the books in progress on a goal's head (D-31 §7; web only, P10.5 is
the iOS app's; a log of each update, P10.6, waits for the owner). **Phase 11** (2026-12-26) is Delete account on the
web, iOS and the server (D-32): on in the web app since 2026-12-27, tried on
no real account yet. What is left of its deployment, P11.4, is the owner's.
**Phase 12** (2026-12-27) is D-35: new trackers start Public, and a health one
asks who can see it. Built in both apps, the iOS app built and tested on a Mac the
same day; the preferences lexicon was published again on 2027-01-01 (P12.3).
**Phase 13** (2026-12-27) is Bluesky's follows and blocks counted here (D-36):
built in both apps, and offered to nobody until `sql/032` and the consumer are
deployed (P13.3).
**Phase 14** (2026-12-28) is emoji and any colour (D-37): a tracker's mark is
its emoji on every screen, picked from all of them and asked for when a
tracker is made, and its colour can be any colour. Built on the web (P14.1 to
P14.3; what it leaves open is spec §10.39) and in the iOS app (P14.4).
**Phase 15** (2026-12-29) is D-38: a tracker's old check-ins follow it off the
profile. Built on the web (P15.1) and in the iOS app (P15.2).
**Phase 16** (2026-12-31) is D-39: the Trackers place opens on the board. Built
on the web (P16.1; what it leaves open is spec §10.40) and in the iOS app
(P16.2, iOS spec 00's C-307).
**Phase 17** (2026-12-31) is D-40 and D-41: every account is asked once to
accept the terms, and the server can keep the email address an account's host
gives at sign-in, with the newsletter and email notifications only for those
who turn them on. Built on the server and the web (P17.1, P17.2), on top of
the email branch (#170), and live since that day: `sql/034` is applied, #204
is merged and deployed, and `ENABLE_EMAIL` is on in production
(`docs/SETUP.md`'s status has what was checked). In the iOS app since 2027-01-01
(P17.3), not yet built on a Mac. Reading the policy's words, one sign-in to look at the host's page,
and connecting Resend are the owner's (P17.4, `docs/EMAIL.md`); a sender for
notices to everyone and onboarding mail aren't built (P17.5).
**Phase 18** is D-43: 10 active trackers and 2 custom boards free, more for
supporters. Decided and built 2026-12-31 on the server, the web and iOS (P18.1
to P18.5; the iOS app's screens compile and `TrackerTests` passes over them on
a Mac since that day's merge of `claude/discover-tiles`, and nobody has opened
them). It changes nothing until
Stripe is set up and the numbers are in the backend's environment (P18.7);
group size (P18.6) waits for the owner. Support the app is a card on You and
first on Settings and a link in the desktop sidebar, and its sheet says the
prices Stripe holds, a button for each plan (P18.8 and P18.9, D-47,
2027-01-01, web only; spec §10.52).
**Phase 20** is D-45: trackers suggested from the other apps an account
already uses (teal.fm, Rocksky, Bookhive, Popfeed, Semble, standard.site), in
first run's first step and in New tracker's From another app. Built 2026-12-31
on the web (P20.1 to P20.3) and 2027-01-01 in the iOS app (P20.4, not yet built on a
Mac). Nothing has been run against a real account yet (P20.5). New artists
and New albums, two more suggestions over the same plays (P20.7, D-45 §11,
2027-01-01), are on the web only (P20.8, iOS spec 00's I-200).
**The app's mark** (2026-12-31, D-42) replaced P7.2's dot everywhere the web
draws it, and `brand/` holds the kit; the artboards still draw the dot (spec
§10.42). The iOS app has the same icon and mark, written on Linux, built on a
Mac since that day's merge of `claude/discover-tiles` and seen on an iPad
simulator in light (the sidebar, the landing's bar, the Dock; `docs/ios/README.md`
has what is still to look at; iOS spec 10 §3.6).
**Phase 19** (2026-12-31) is D-44: a pasted link to a profile, a tracker, a
challenge, an entry or a group shows a preview on the page's own address, in
the Board look, and the share links' cards are redrawn to match (P19.1). It
is deployed, and asked from outside it works; the deploy showed two faults
(every face was initials, a bio of handles ran off its tile), mended since
and not yet seen deployed. Left for the owner: a real paste into each
service (P19.2, `docs/OG.md`, "What only a deployment can show").
**Phase 21** (2026-12-31) is levels (D-46, `docs/design/leveling.md`): four faults
mended (P21.1), the new scoring (P21.2), XP for goals, checkpoints and finished
projects (P21.3) and badges in families (P21.4), on the web, in SQL and in
TrackerKit. `sql/035` is applied (2026-12-31), and the web app went out by merging
the same day; the lexicons, with a tracker's `reached`, were published on
2027-01-01. Still to do: open the iOS app's screens for it:
written on Linux, they compile and `TrackerTests` passes over them on a Mac since
that day's merge of `claude/discover-tiles`, and nobody has looked at them.
**Phase 22** (2027-01-01) is speed (`docs/performance.md`: what was measured, what
was done and what is left, in order). A first launch with a year of logs takes
about 1.3 s where it took 8.6, a tap is answered in about 50 ms on a slowed
processor where it took 250, and a deploy that changes one screen is three files
for an installed app where it was 130 (P22.1 to P22.5). A second round the same day
(P22.8 to P22.12): the app opens again in 0.34 s where it took 0.86, an update's
files come six at a time, pictures stay on the device, a saved book is there at
once, and a shared link's page comes 1.4 s sooner on slow 4G. Not
tried in Safari, on a phone or with a real account (P22.6). A third round goes in a
part at a time (P22.13 on); what comes after it is P22.7's list.
**Phase 23** (2027-01-01) is what a group may not be called under our domain
(D-48): offensive names and ones that pass for us, a company or a sign-in page are
refused, by a gate in front of our group host and by the backend, both live since
2027-01-02 (P23.2).

**Phase 24** (2027-01-01) is D-49: Search and commands, a palette over the
signed-in app (`⌘K` or `Ctrl K`, the sidebar's Search, `/` where a page has no
search) that finds what is yours, lists what can be made and runs a few
actions, with a fuller set of keys beside it (`G` then a letter for the
places, `L` to log, `?` for the list, `E` and `H` on a tracker's page). Built
on the web (P24.1 to P24.4); what it leaves open is spec §10.53, first of all
that nothing on a phone's screen opens it (P24.5). Every detail of D-49 is a
default the owner hasn't reviewed. Not in the iOS app (P24.6, iOS spec 00's
C-318 and I-147).

**Phase 25** (2027-01-01) is D-50: the private space also keeps the times set for
check-ins, the settings nobody else needs, private check-ins, a private tracker's
running clock, boards, and photos on private entries (P25.1 to P25.6; spec §10.54).
The lexicons are published since that day (P25.7); each account gains it at a
token refresh within about a day, and nothing has been seen on a real host (P25.8).

**Phase 26** (2027-01-01) is D-51, Trends and Insights: a chart with an axis
and ranges on every tracker's page, yours and someone else's, with the month
shaded by amount and the days of the week; Insights, a third view in Trackers
(`/trackers/insights`: a period, a scope, three figures, What changed, Your
week); and a challenge's How it’s going, everyone's running
total against the pace. Built on the web (P26.1 to P26.5; what it leaves open
is spec §10.55). Seen together, one tracker on days with and without
another, was built and taken out before it went in, at the owner's word
("for now": P26.8). All of it is worked out on the device: no lexicon, SQL,
consumer or backend change, so nothing is to be deployed but the web app. Not
in the iOS app (P26.6), and a public challenge's lines have met no real index
rows (P26.7).
**Phase 27** (2027-01-01) is D-52: visits to the web app are counted with
Vercel Web Analytics, the kind of page and never its address, and the privacy
policy says so where it said there were no analytics. Built and checked in a
browser against a stand-in for Vercel's script, and the real script read from
the deployed site; no visit has been seen counted yet (P27.2).

**Phase 30** (2027-01-01) is D-55: full access without paying, for people on a
list admins keep (Settings, People with full access) and for Anisota's members.
Built on the web and the server, with one line of it in the iOS app, and live
since that day: `sql/037` is applied and there is an admin (P30.4). Nobody has
looked at it signed in yet (P30.6). Phase 29 was left for a branch open at the time.

**Phase 28** (2027-01-01) is D-53: Trackers is grouped by area until you
choose, on the list and on the board, and by check-in only where the address
says `?group=checkin`. Built on the web (P28.1). In the iOS app it is written
but was made on Linux (P28.2): the core is tested there, the app and its own
tests were only parsed, so a Mac has to build it and run them (P28.3). What it
leaves open is spec §10.58, first of all that the web doesn't keep the choice.
By check-in, the trackers no check-in asks have no heading where they are
the only group (P28.4, spec §10.68; in the iOS core too, C-323).

**A screen's file that didn't come** (2027-01-01, P7.17). The owner's phone
showed Trackers as "This page didn't load", which Reload didn't clear, and
then the board drawn with none of its own styles. Both were made again here
from one cause, the Trackers stylesheet failing to load, and mended: a lazy
chunk's file that fails once is asked for again past what the browser kept
(`utils/chunkFiles.js`), and no screen is drawn while a stylesheet is
missing. Why the phone's stylesheet failed is not known, and the repair has
been run in Chromium only (spec §10.69).
The same look came again on 2027-01-02 from another cause, an older page under
newer code, mended too (P7.22).

**A group's members** (2027-01-02, P7.19, the owner's ask): a group's page
shows the first five, whoever runs it first, and See all opens everyone, with
a search. Both kinds of group. Waiting to join is the same, with three
(P7.20). Web only (iOS spec 00, I-169); what it leaves open is spec §10.77.

**A goal typed as what each tap adds** (2027-01-02, P7.23, a person's feedback):
a count's details say "Each tap adds 1" as a sentence with Change, where a large
figure was taken for the goal, and a count's plus says what it added, with Undo,
wherever it is. Web only (iOS spec 00, I-185); what it leaves open is spec §10.95.

**Phase 38** (2027-01-01) is D-64: a time of day reads 12-hour until the
account picks 24-hour, a Time format setting under Units. Built on the web
(P38.1), its lexicon field published by the push to `main`. Not in the iOS app
(P38.2, iOS spec 00, I-163). What it leaves open is spec §10.74.

**Phase 41** (2027-01-02) is D-67: a challenge can be won by the longest
streak, in days, weeks or months, or by the most weeks or months with enough
days done; a yes or no won that way counts with any tracker; an ended
challenge says who won and can be done again. Built on the web (P41.1 to
P41.3), and `sql/039`, its public board, applied the same day (P41.4). Not in
the iOS app (P41.5, iOS spec 00, I-170). What it leaves open is spec §10.79.

**Phase 42** (2027-01-02) is D-68: Updates, the news about the app, written in
it and kept as standard.site records in the brand account's repo, with a page
at `/updates` and a row in everyone's Notifications. Built on the web (P42.1
to P42.3). **The owner's to do before anyone sees one** (P42.4,
`docs/UPDATES.md`): deploy the backend and the web app, sign in as
`@ethogram.app`, press Set up updates, write the first. Not in the iOS app
(P42.6, iOS spec 00, I-171). What it leaves open is spec §10.80.

**Phase 43** (2027-01-02) is D-69: a tracker can count the records in other
people's accounts that name you, new Bluesky followers first, with a goal. Built
on the web (P43.1, P43.2), its lexicon field published by the push to `main`. Not
in the iOS app (P43.3, iOS spec 00, I-172), which leaves one alone. What it
leaves open is spec §10.81.

**Phase 44** (2027-01-02) is D-70: Groups we host, a page in Settings for a
moderator or an admin, with the groups on our own group host and how many
people are in each, never who. Built on the host, the server and the web (P44.1
to P44.3), and the host counts since that day. **Left: the owner to open the page
signed in** (P44.4), which is what shows that the droplet and the backend hold the
same key. Not in the iOS app (P44.5, iOS spec 00, I-173). What it leaves
open is spec §10.82.
**Phase 50** (2027-01-02) is D-76: a plus in the middle of a phone's tab bar,
in both apps, which opens one sheet to log a tracker (a count or a yes or no
by the press itself) or start something. Built on the web; the iOS app's part
was written on Linux, its core tested and its screens never built (P50.3).
What it leaves open is spec §10.88.

**Phase 46** (2027-01-02) is D-72: what opens on Bluesky opens in the Bluesky app
you pick, from a list we keep, or asks each time. Built on the web (P46.1,
P46.2), its lexicon field published by the push to `main`. **The owner's to look
at:** the seven apps on the list, each opened once for real (P46.3). Not in the
iOS app (P46.4, iOS spec 00, I-175). What it leaves open is spec §10.84.

**Phase 53** (2027-01-02) is D-79: a tracker of your articles counts every
publication, or only the ones you pick. Built on the web (P53.1, P53.2), its
lexicon field published by the push to `main`. The iOS app counts by the pick
(P53.3, its core tested on Linux); picking there isn't built (P53.5, iOS spec 00,
I-182). **The owner's to look at** with their own publications (P53.4). What it
leaves open is spec §10.91.

**Phase 56** (2027-01-02) is D-82: Coffee, a third tracker that keeps its records in
another app, beside Books and Films. Brews, beans and gear in Arabica, on the web
(P56.1 to P56.3). Nothing has been written to a real account yet, which is **the
owner's to try first** (P56.4). Not in the iOS app (P56.6, iOS spec 00, I-184). What
it leaves open is spec §10.94.

**Phase 57** (2027-01-02) is D-83: New group says as you type whether an address can
be had, with a check or a cross in the field, and an admin may use an address or a
name kept for us. Built on the server and the web (P57.1, P57.2); nothing to do on the
droplet. **The owner's to try** (P57.3). What it leaves open is spec §10.97.

**Phase 58** (2027-01-02) is D-84: the two kinds of group have two names. An
Atmosphere Group is a group; a private group on someone's account is a circle. Words
only, in both apps (P58.1, P58.2), the iOS one written on Linux (P58.3). What it
leaves open is spec §10.99.

**Phase 47** (2027-01-02) is D-73: who may start a group on our own host. One,
after logging on seven different days; five at a time for supporters, with no
wait. Built on the server, in the host's gate and on the web (P47.1 to P47.3).
On since that day, the gate on the droplet too, which holds other apps to it
(P47.4; `docs/SETUP.md`'s status). **Left: seeing it with a real account**
(P47.6). In the iOS app only the refusal's words (P47.5, iOS spec 00, I-176). What it leaves
open is spec §10.85.

**Phase 48** (2027-01-02) is D-74: a yes or no to do so many times a week, a month
or a year shows where that period stands, "0 of 4 this month" over a slot for each
time, in place of a streak of whole months. Built on the web (P48.1); not in the iOS
app (P48.2, iOS spec 00, I-177). What it leaves open is spec §10.86.

**Phase 51** (2027-01-02) is D-77: a new tracker's emoji and colour follow its
name as it is typed, until either is picked by hand, and the emoji sheet takes
one press. Built on the web (P51.1 to P51.3); no lexicon or server change. In the
iOS app only first run's typed ideas have it (P51.4, iOS spec 00, I-179). What it
leaves open is spec §10.89. D-75, Phase 49, §10.87 and I-178 are
unused.

**Phase 54** (2027-01-02) is D-80: with Edit on, the board's tiles are dragged into
your own order, each in its own group, and the sheet's words say displayed. Built
on the web (P54.1, P54.2), its lexicon field published by the push to `main`. Not in
the iOS app (P54.3, iOS spec 00, I-181), and not tried on a real phone (P54.4). What
it leaves open is spec §10.92.

**Phase 52** (2027-01-02) is D-78: inviting friends. An invite is to the app, a
challenge or a group, with a card of its own; Invite friends is on Friends, You
and the sidebar; whoever was invited is told by whom and asked first; and
friends who use the app earn months as a supporter, 3 for 3 and a year for 10.
Built on the server and the web (P52.1 to P52.4), with `sql/042` applied on
2027-01-02; nobody has looked at it signed in yet (P52.5). Not in
the iOS app (P52.7, iOS spec 00, I-180). What it leaves open is spec §10.90.

**Phase 55** (2027-01-02) is D-81: community challenges, which the app itself
hosts for everyone on it: a page of their own (`/community`), a section on Groups
and challenges, a place on Friends and a line in everyone's Notifications. Any
public challenge the app's own account makes is one. Any challenge can also have
one target everyone in it reaches together. Built on the web (P55.1, P55.2,
P55.6), with one field on the challenge lexicon, one function in the database
(`sql/043`), and nothing new in the consumer or the server.
The owner has still to start the first one (P55.3, `docs/COMMUNITY.md`). Not in
the iOS app (P55.4, iOS spec 00, I-183). What it leaves open is spec §10.93.

**Phase 32** (2027-01-01) is D-58: how a tracker's tile on the board is drawn
is its owner's to pick, and a goal longer than a week starts as its progress
rather than this week's seven bars. Built on the web (P32.1, P32.2), its
lexicon field published by the push to `main`. Not in the iOS app (P32.3, iOS
spec 00, I-159). What it leaves open is spec §10.65.

**Phase 29** (2027-01-01) is D-56, the owner's ask: Friends' "You follow them
on Bluesky" reads your whole Bluesky follow list, shows on a phone too (a row
that opens a sheet) and has Follow all, which turns on D-36's setting in one
press; a Following feed with nobody in it says when none of them is here; and
a profile of an account that has never used the app says it isn't here yet,
with Invite them, in place of three empty tabs (P29.1 to P29.3; what it
leaves open is spec §10.63). The counts already counted only people here
(D-36), which the preview confirmed. Web only: no lexicon, SQL, consumer or
backend change. Not in the iOS app (P29.4), and not seen over a real account's
follows or a real host's answer (P29.5).

**Phase 31** (2027-01-01) is D-57: a challenge can count every kind of
tracker but a game, and you pick which of your own trackers counts for it, in a
private group too. Built on the web (P31.1 to P31.3), and `sql/036`,
the public board for every kind, is applied (P31.4). Left: nobody has used it
with a real account (P31.5); and it isn't in the iOS app (P31.6).

**Phase 34** (2027-01-01) is D-60, the ideas: a catalogue of 159 tracker
ideas in 23 groups that uses every kind of tracker, 35 of them starting with
a goal for the year (a total to reach by 31 December, planned from the day
the tracker is made); first run's chips each one of the catalogue's, with a
second line saying what it is, More ideas as the groups, and under each pick
on the last step what will be made; and New tracker listing the ideas of the
kind picked. Built on the web (P34.1 to P34.3; what it leaves open is spec
§10.70) and in the iOS app (P34.4: its core tested on Linux, its screens only
parsed). Every detail is a default the owner hasn't reviewed (D-60), the
lists of ideas and their figures first. Nothing server side changed: no
lexicon, SQL, consumer or backend change.

**The consistency pass** (2027-01-01, P7.10) is an audit of every screen in
both themes and sizes and its 3 High and 16 Medium findings mended on the web
(spec §10.56 lists them and what each departs from). Its 22 Low findings
followed the same day (P7.11, spec §10.66). Three of P7.10's changes are the
owner's to confirm: the not-encrypted sentence folded where a space is only
shown, titles sized by how far in a page is, and one label per button size.
Two of P7.11's are too: on a phone the tab bar no longer comes back on the
pages further in from a page with its own foot (a tracker's History and
Settings, a group's page), so another place is a Back away from there; and
Trackers' board draws a later tile in the gap a wide one would leave, out of
the list's order. Most of both is web only (iOS spec 00, I-150 and I-160).

**Whole numbers, and how precise** (2027-01-01, P7.15 and P8.8). Nothing is
written that atproto can't hold: the store, the queue and the lexicon lint
each refuse a fraction or a figure past 2^53. And a tracker that measures has
How precise beside its unit (D-54), so water can be kept in whole fl oz. The
lexicon change is published by the push to `main`. Web only (iOS spec 00,
I-155).

**Phase 40** (2027-01-01) is D-66: moderators act on reports in the app
(`docs/MODERATION.md` §4). A moderator, an account the backend's
`MODERATOR_DIDS` names, can hide a record for everyone, keep an account off
feeds or stop showing it, from the More menus that carry Report and from a
Moderation page in Settings; the index enforces it in its own read rules, so
every client honours it; the person isn't told. Built on the server, in SQL,
on the web and in the iOS app (P40.1 to P40.3), and on since 2027-01-02
(P40.4, `docs/SETUP.md` §9b). Left: a first look at it signed in as a
moderator (P40.6, the owner's), and what it leaves open, spec §10.78.

**Home with trackers and none to log day by day** (2027-01-01, P7.12). An
account whose only trackers count themselves, are Books or Films, are
projects or are past the free limit opened Home on a greeting and nothing
else, since today's lists leave those out and its check-ins had nothing to
ask. Home now lists them under Your trackers, each with its own button, over
a card that says what would wait there, with New tracker (spec §10.57). It
replaces the Your projects row. Web only (iOS spec 00, I-152).

**A card that leaves the feed** (2027-01-01, P7.13): a check-in of your own
deleted, or taken off your profile, from its card in Friends now leaves the
feed at once and its card closes up, with Undo to bring it back (spec
§10.59). One change is the owner's to confirm: taking a check-in off your
profile makes its card leave too, with Undo on its toast. Web only (iOS spec
00, I-154); other lists that lose a row don't move yet (P7.14).

**Phase 33** (2027-01-01) is D-59: a friend's card is one sitting, over after
15 quiet minutes, with a line and a time for each log, the same yes shown once,
and a day cleared of every record of it. Built on the web and in the MCP server
(P33.1) and in the iOS app's core (P33.2), which a Mac has still to build and
show (P33.3). What it leaves open is spec §10.67. And what someone's trackers
count by themselves is in the feed at the time it was counted, on a card of its
own (P33.4, spec §10.75).

**Phase 35** (2027-01-01) is D-61, the owner's ask: a Feedback board, as
Anisota has, where people send bugs and suggestions, vote and reply, and the
owner and the moderators set a status, pin, hide and close replies. It is in
userinput.app's `app.userinput.*` records, each in its author's repo; nothing
of ours keeps a copy. Built on the web and in the backend's scopes (P35.1 to
P35.3). The backend is deployed with the new scopes and the owner made the
board at userinput.app, with one moderator (P35.4, done 2027-01-01,
`docs/FEEDBACK.md`). Its reads were run against the real index and cache and
the real board's records; this app has written no real record yet (P35.5). What it leaves open is
spec §10.71. Not in the iOS app (P35.6, iOS spec 00's
I-161).

**Phase 36** (2027-01-01) is D-62: a press on what a friend logged opens it as
a sheet, with the tracker's details, the like, the replies and Track this too.
Web only (iOS spec 00, I-162). What it leaves open is spec §10.72.

**Phase 37** (2027-01-01) is D-63, the owner's ask: You is your profile as
others see it (your trackers, your check-ins, your badges), and the settings
list that filled it is on `/settings` alone, a press away. Web only (P37.1; iOS
spec 00, I-166). What it leaves open is spec §10.73.

**Phase 39** (2027-01-02) is D-65, the owner's ask: Friends opens on All when
nobody you follow has logged anything for three days, or you follow nobody,
with a line that says so; and the button at its top right says Invite and opens
the share sheet. Web only (P39.1; iOS spec 00, I-167). The three days are a
default the owner hasn't reviewed (P39.3). What it leaves open is spec §10.76.

Besides Phase 8, what is left is not code
the plan can schedule:

1. **The iOS app's first TestFlight build** (`docs/ios/README.md`, "Yours to
   do, in order"): the owner's. The app has the name, the lexicons' and Apple's
   identities since 2026-12-27 (D-14), and private spaces and Atmosphere Groups
   (D-34) since 2026-12-28.
2. **Deploy steps nothing in the code can do** (the SQL through
   `sql/026_routes.sql` is applied: `docs/SETUP.md` §1): set the VAPID
   keys and `CRON_SECRET` (and Supabase) for reminders (a `*/5` cron
   needs a paid Vercel plan, or an external scheduler: `docs/SETUP.md`); `ENABLE_SPACES` for private spaces and
   `ENABLE_GROUPS` (with `GROUP_HOST_URL` to start groups) for Atmosphere Groups
   (`docs/GROUPS.md`; what is on in production: `docs/SETUP.md`'s status),
   `sql/029` to `031`, then a first real run against a host that serves spaces
   and against a group host, which nothing here has had (the backend's checks
   run its signatures through `@atproto/space`'s verifier, and the harness fakes
   a group host, but neither is a real host);
   deploy the Jetstream consumer so the social surfaces leave their "coming
   online" state; redeploy the backend for the OAuth callback's error
   redirect (`callback.js#withError`). Check on a real deploy that the OG
   card's fonts load (it falls back to the bundled sans if Vercel's edge
   bundle leaves the `@fontsource` files out: `docs/OG.md`).
3. **Owner questions the work raised** (each is recorded where it lives):
   the dark
   manifest splash on a light device (spec §10.6); the store writes `share`
   on every tracker kind and `preferences.autoShareEnabled`, but only the
   time, game and project lexicons declare `share` (without `trigger`) and
   `preferences` declares neither; the 8 modules data-map §7.4 lists with no importer (keep or
   delete) and whether to archive `docs/tracker-framework*.md`; spec §10.20
   (the current-tab pill's fill under 3:1); the desktop toast band's 280px
   floor, which lets a brief toast reach over the main column between 1000
   and about 1240px; a review of the metric tiles, lines and editor, which
   no artboard draws, and the words of a form's duration Unit (min, h, s:
   spec §10.27).

**Known gaps** (none blocks a user; each is noted where it lives):
- D-50's: a tab still open on a build from before it reads the public preferences
  without the settings that moved, and takes their absence for the defaults until it
  is reloaded; a device that hasn't loaded since a time was set elsewhere reminds at
  the old one.
- P6.18's: the harness can't end a session, fail one page or one
  collection, hold the store's own retry, push another device's edit or hold
  a Bluesky post, so those states were checked by reading the code; after a
  refresh that fails, Home and Friends show the cache without a word; folders
  can't be ordered among themselves and D12's "Start any day" needs a rolling
  window (both need a lexicon field); the neutral boot for a flow address
  relies on this device's session hint.
- P6.19's (spec §10): a sign-in whose link had expired or was used already
  still lands on the bare origin (its state, which says where it began, is
  gone); the link rides router state, so reloading `/sign-in` loses it; a device
  with a stale session hint flashes the app's chrome before a public page.
- First run's A private space (2027-01-01; spec §10.48), in both apps (iOS
  spec 00, C-315): its words wait on the owner; only your own space is
  offered; met no real host.
- Pages under You going back to where they were opened (2027-01-01; spec
  §10.51): on the web only (iOS spec 00, I-145: the app's bell still opens
  Notifications on the You tab); whether Notifications should be a sheet, or
  the bell on more places than Home, is the owner's to say.
- The update gate's: an update's changed files are asked for six at a time since
  2027-01-01 (`public/sw-install.js`), so after a build that changes 41 files the app
  is there in about 4 s at 100 ms and 9 Mbps (7.5 before), and in about 8.2 s at
  150 ms and 1.6 Mbps, where the hold used to run out and open the old build. A
  deploy met while another tab's pictures are still coming takes up to 2 or 3 s more.
  Not yet checked on an installed iPhone.
- The second round of speed's (P22.8 to P22.12), none of which loses a log: signed
  in, a device whose outbox database never answers an open stays on the boot screen
  (`outbox.js` has no limit, `deviceCopy.js` has 3 s); a sign-in found ended just
  after the app has opened sends its first load once with the dead token; a connected
  tracker's count can be behind until the next load where a shelf read began before a
  load and lands after it, a load is asked for while the last one is still reading the
  source, or two saves on one day both fail to read back; a handle lookup that never
  answers leaves a page opened by a handle loading (`hooks/useResolvedDid.js`);
  Settings, Private spaces says "Nothing in it yet" until your trackers in the space are
  read, for good when that read fails, on a device that never held them; a profile or a
  followers list opened by its address can say there is nothing for one frame
  (`hooks/useUserProfile.js`); a tab closed in the milliseconds between writing its
  account's profile and hearing that another tab signed out can leave that profile on
  the device, with no token.
- `check-sync` and `check-routes` go by the clock in places: on a busy machine one
  case can fail. Run it alone before believing it.
- The snapshot's (data-map §2.1), with two tabs open: a page that ends within a
  tenth of a second of a tap while another tab has sent that tap's op leaves a
  snapshot without that log until the next load. An account whose old
  localStorage snapshot was already too long paints that old one once more, on
  the first launch after the update. Where the browser's IndexedDB never answers,
  the app says it is loading, or offline, rather than painting.
- Two tabs editing one record: one sends at a time (`src/utils/tabTurn.js`), but
  a request whose tab the system froze for over 35 s, or a browser without the
  Web Locks API, can still land an older write last. A page that still shows a tracker
  deleted in another tab can log into it, which leaves that one entry in the account
  with no tracker.
- The server's refresh lock gives up after 6 s (`SupabaseLock`, `maxWaitMs`), so a
  host slower than that to renew a sign-in can be sent one renewal twice and end
  it. Older than the speed work, which made it rare.
- **If the speed work is ever taken back** to a build from before the snapshot's
  rows, the build that follows must take another `DB_NAME` in
  `src/state/deviceCopy.js` and delete `tracker-snapshot-v1` (data-map §2.1).
- P7.3's (spec §10.25): axe's "needs review" items left are false positives
  (the ledger's `th-has-data-cells`, contrast it can't judge on a key hint or
  a ring); a few names contain their visible words without starting with
  them (the people picker's matches, the presets and +1); the tab bar's badge
  name reads "You , 5 new notifications" (not voiced); the check-in summary
  has no scroll padding for its sticky Done (no walk found a covered stop).
- P8.2's (spec §10.27): a metric repeating the head or the row shows only
  in settings; the per-period series each metric works out is drawn nowhere
  yet (the area page draws rows and metric lines, not the series); someone else's figures read all of the
  owner's entries, in ranges side by side where their host allows it, and past about
  100 pages say they didn't load.
  Removing a time category a metric reads has no confirm naming the metrics
  that stop counting, as removing a column or a total has (the category has
  Undo, and once saved the metric's row in settings says its category is
  gone).
- P8.3's (spec §10.28): the column controls, the repeated not-encrypted
  sentence, the exact words, columns following their tracker to Public, Track
  this too dropping a column's visibility and an off-your-profile column in a
  public challenge wait on the owner. Older, seen while verifying it: a form
  with no text column reads "Row 1" on a check-in's card and in its summary
  (`checkinFlow.js#sessionRows`); the Totals note under How you log it lists
  column keys, not names; a form's "Last session" repeats History's first
  row; axe notes heading-order (a column's h3 under the page's h1) on How
  you log it. Kept on purpose (never lose a private value): a row deleted on
  a device that doesn't hold its private part (spaces off there, or the
  parts not read yet) leaves the part in the personal space, private and
  read by nothing (no sweep deletes it); deleting the tracker removes it
  where the parts are read.
- P8.4's (spec §10.29): no artboard draws the area page, New area or a
  tracker's Areas choice, so they and their words wait on an owner review,
  as do a template's matching rule (the same kind and the same name, never
  a tracker in a space) and whether someone else's area becomes a page
  (D-27). Four more questions the build raised: the part's record key
  (`any`, as `entryPart`'s, though a folder's rkey is always a TID); the
  sentences the core added to the folder lexicon's description (its schema
  is unchanged); whether an area's heading on Trackers needs a mark at rest
  (its words are the link, underlined only on hover); and the group
  descriptor folders' XP (each still scores `XP.folder` on this device, now
  as its own "Groups you named" line, though the levels view never sees a
  space record and space activity otherwise earns none). Left as built: a
  reorder made where the part can't be read is lost where it can be
  (`docs/SPACES.md` "Areas"), and first run on a replay puts its picks in
  the area that already has the template's name. Delete area where the
  part isn't read yet keeps the part, and another device's whole load
  meanwhile may sweep it (its folder gone): the area's Undo then brings it
  back with its public members, and its private members would need adding
  again.
- Phase 8's final review (private parts across rows, routes and areas;
  `docs/SPACES.md` "Writes"): three things can still lose a private value,
  each named there: a second tab on the same outbox whose pass took an op
  this page queued, an outbox the browser evicts, and a part's own write
  refused for good (said by the dropped-write toast). Accepted costs: a
  stale or orphaned part (a row deleted where its part isn't held keeps the
  part, private and read by nothing), a part merged column by column after
  a write whose answer never came, no hard cap on a part op's versions, and
  a refused removal or add of an area's private member that sticks.

**How the build was run.** Each item was one group with file ownership: a
builder (or a few, each owning its files), then reviewers by lens (looks and
accessibility; behaviour and data; an adversarial pass for writes, hangs and
leaks; a signed-in regression diff against the previous main), a fixer, and
a verifier, with a second round when the verifier found leftovers. Every
screen is checked by shooting it with the harness in both sizes and themes
and reading the PNGs against its artboard; `--axe`, `--aria` and
`--focus-walk` (P7.3) check what a screen reader and a keyboard get. Commit
and push after each area: container restarts lose uncommitted work.

## How to use this plan

1. Read `spec.md`, then `decisions.md`, then this file.
2. Take the first unchecked item whose **Needs** are met. If it needs an open
   decision, ask the owner instead of guessing.
3. One PR per item, or a few small related items. Keep each PR shippable: the
   app builds and runs after every merge, even if parts of it are missing.
4. In the same PR: tick the box, add the PR number after the item (`(#160)`),
   and add a line to the session log at the bottom. If you changed the design,
   update `spec.md`; if you settled a question, update `decisions.md`.
5. If an item turns out bigger than it looks, split it here before starting.

**Done means** (for any item with UI):
- Shot with the preview harness (`scripts/preview/shoot.mjs`) at phone and
  desktop sizes, in light and dark, and compared with the artboard render
  (`docs/design/artboards/png/`, or `node scripts/design/shoot-artboards.mjs`).
  Note any deliberate difference in `spec.md`.
- No horizontal scroll at 390px wide.
- Works with the keyboard alone: visible focus, sensible order, Esc closes.
- Text alternatives on visual-only marks; correct roles and `aria-current`.
- Works offline for anything the store already handles offline (the store and
  outbox carry over, so this is mostly about not adding network-only paths).

**Rules for the new code**
- Never import from `src/components/mt/`, legacy screens or `src/styles/main/`
  (they're going away). If a legacy file holds logic worth keeping, move it to
  `src/utils/` or `src/hooks/` first (P2.11 lists the known cases).
- Primitives in `src/ui/` are presentational: no imports from `src/state/` or
  `src/services/`.
- Screens call the existing store (`state/trackerStore.js`) and services. They
  don't change data behaviour unless an item says so.
- Both paths stay complete: anything the check-in does can also be done from
  Trackers (spec §1, principle 9).

---

## Phase 0 · Foundation docs

- [x] **P0.1** (#155) Artboards in `docs/design/artboards/` with PNG renders and
  `scripts/design/shoot-artboards.mjs`.
- [x] **P0.2** `spec.md`, `plan.md`, `decisions.md`.
- [x] **P0.3** CLAUDE.md points at the new spec; Multitrack marked legacy.
- [x] **P0.4** Owner answers the blocking decisions. All decided except D-8
  (doesn't block until P6.10) and D-14 (deferred then; Ethogram since
  2026-12-27).

## Phase 1 · Check-in data (D-1, D-2, D-11 decided)

- [x] **P1.1** Lexicons (additive): an optional `prompt` on the tracker
  lexicons; `app.ethogram.checkins` (singleton, rkey `self`: each
  check-in's id, name, ordered trackers and schedule shape, never clock times);
  `app.ethogram.checkin` (one record per check-in occurrence, rkey
  `<checkinId>-<YYYY-MM-DD>-<n>`). Shapes in `decisions.md` D-1, D-2, D-11.
  Run `npm run lint:lexicons`; add the NSIDs to `TRACKER_COLLECTIONS`.
- [x] **P1.2** `utils/checkin.js` (pure), with `scripts/check-checkin.mjs`
  asserting it (like `check-timeline.mjs`):
  - occurrences for a day or week from a schedule (`anytime`, `times`,
    `random`, `count`) plus this device's times and windows;
  - random times drawn deterministically (seeded by check-in id and date) so a
    reload doesn't reshuffle them;
  - what's due, waiting or done now; the queue for an occurrence (what's still
    to ask, in order); Later;
  - the catch-up window (a `times` check-in not finished last night stays open
    until noon);
  - the streak per schedule period: daily check-ins allow one missed day a
    week; `count` check-ins count periods that met the count.
- [x] **P1.3** Store: load and save the check-ins record; this device's times,
  windows and reminder choices in local storage (keyed by DID); occurrence
  records, answers and skips through the outbox. Later stays on the device.
- [x] **P1.4** `preferences.defaultVisibility` (D-6), stamped onto new trackers.
- [x] **P1.5** Preview fixture (`scripts/preview/fixture.mjs`): morning and
  evening `times` check-ins, a `random` mood check-in, and a week of occurrence
  records matching the artboards' sample week (Alex Rivera, Run 14.1 of 20 km,
  and so on).
- [x] **P1.6** Consumer: make sure both new collections are ignored (they're
  personal, like `preferences`); no SQL.
- [x] **P1.7** Fix the space leaks the mapping found (`data-map.md`, store
  risks): project milestone edits on a space project are written to the
  public repo; the running-timer singleton stores a space tracker's URI in
  public; likes and comments on space entries land in public with the space
  URI. Each write must follow its subject into the space, or be refused.
- [x] **P1.8** Auth and sync robustness the new shell relies on
  (`data-map.md` §5.2): an offline cold launch with a saved session stays
  signed in and paints the snapshot; session expiry prompts sign-in instead of
  dropping the outbox; sign-out resets the stores; the onboarding gate waits
  for a successful online load; resync when the app comes back to the
  foreground.

## Phase 2 · Foundation UI and the swap (D-7, D-12 decided)

- [x] **P2.1** Tokens (`src/ui/tokens.css`) from spec §3 in light and dark
  (§3.3a), including the field-outline fix (§10.1); a script that checks every
  text pair for AA in both themes and that no hex appears outside the tokens
  file; the theme setting (System, Light, Dark) applied before first paint.
- [x] **P2.2** Fonts: self-host Gabarito and Rethink Sans (confirm their
  licences; both are on Google Fonts) so the offline PWA keeps its type; teach
  `scripts/preview/fetch-fonts.mjs` to cache them.
- [x] **P2.3** CSS approach. Proposal: CSS Modules next to each component
  (Vite supports them without a dependency) plus the global tokens file.
  Record the choice in `spec.md`.
- [x] **P2.4** Primitives, part 1: `Button`, `IconButton`, `Pick`, `Segmented`,
  `ChoiceCard`, `Checkbox`, `Swatches`, `ChipToggle`, `Field`, `Avatar`, `Kbd`.
- [x] **P2.5** Primitives, part 2: `ListRow`, `TrackerRow`, `Tile` (all seven
  drawings), `Ledger`, `Standings`, `LevelCard`, `Progress`, `UndoStrip`.
- [x] **P2.6** Overlays: `Sheet` (phone) and `Dialog` (desktop) with focus
  handling, `inert` background and Esc; `Toast`.
- [x] **P2.7** A dev-only gallery route that renders every primitive and state,
  so primitives can be shot and reviewed before screens use them.
- [x] **P2.8** The shell: `TabBar` under 1000px, `Sidebar` above, `FocusBar`
  for flows, a slot for the sync status, and the keyboard-shortcut layer with
  its on/off setting.
- [x] **P2.9** Routes (spec §6): keep every public permalink, redirect `/feed`
  and `/challenges`, and replace the `open*` helpers in `state/uiStore.js`.
  Tabs not built yet show a plain placeholder.
- [x] **P2.10** A minimal sign-in (handle field, Sign in, Create an account
  through the existing `login()`), so the app stays usable after the swap. The
  full landing page is P6.1.
- [x] **P2.11** The swap. Make the new shell the app's root and delete the
  legacy UI in the same PR. First move out anything still needed:
  - pure logic inside legacy components (field building in
    `CreateTrackerSheet.jsx`, goal parameter checks in `GoalParamsForm.jsx`,
    connection form state, the image upload flow, the Bluesky handle
    typeahead);
  - view-model utils worth keeping (read `homeView`, `soloView`, `profileView`,
    `leaguesView`, `createView`, `trackSettingsView` before deleting them).

  Then delete `src/components/mt/` and the legacy screens, `src/styles/main/`,
  `scripts/build-main-css.js` (and the npm scripts that call it),
  `public/theme.css`, the two stylesheet links and the pre-paint theme script
  in `index.html`, `chromeStore`, `useChrome`, `PageFrame`, `sheetRoutes`,
  `timelineStore`, and the timeline engine with `scripts/check-timeline.mjs`
  unless something reuses them. Update the preview harness targets so it still
  shoots the app.

## Phase 3 · The daily loop

- [x] **P3.1** Home on phone (D1) and desktop (DD1, with the week ledger and
  the friends and challenge rails).
- [x] **P3.2** Home's other states (not drawn; spec §6): no check-in due, a
  random or count check-in ("2 of 3 today", "One is waiting"), and no
  check-ins at all (today's trackers, each logged in one tap).
- [x] **P3.3** The next-morning state (D1b).
- [x] **P3.4** The check-in flow: progress, Back, Later, the real no, Leave
  (keeps answers), the undo strip, the next card peeking, and the keyboard
  model (DD2).
- [x] **P3.5** Cards: rating (D2), amount with quick picks and the
  goal-reaching pick (D2b), workout repeat (D2c).
- [x] **P3.6** Cards not drawn: yes/no, count, note, clock (spec §10.3). Add
  an artboard first if the result needs review.
- [x] **P3.7** The summary (D3): change any answer, what's public, streak.
- [x] **P3.8** Logging outside a check-in (D4b), including a past day.
- [x] **P3.9** Check-in setup (not drawn): list your check-ins; create and
  edit one (name, trackers and their order, schedule kind and count, this
  device's times or window, reminders on or off); delete. Reached from You and
  from a tracker's page ("Asked in").

## Phase 4 · Trackers, the direct path (D-4, D-13 decided)

- [x] **P4.1** List (D4): grouped by check-in or folder, one-tap actions, "Not
  in a check-in", search, archived trackers reachable.
- [x] **P4.2** Board (D5, DD3) with the inspector on desktop; custom
  dashboards as extra boards (D-4).
- [x] **P4.3** A tracker's page (D6) at the existing permalink, as the place
  for full control: log any day with an exact value, history, edit and delete
  past entries, goal progress, which check-ins ask for it.
- [x] **P4.4** New tracker: the four steps (D7–D10, DD4) with live previews,
  plus "Set everything on one page" for people who'd rather skip the steps.
  Cover every substrate the store supports (number, time, list, dataset, game,
  project).
- [x] **P4.5** Tracker settings (not drawn): rows for everything settable at
  create, goal edit, the locked fields with their reason, archive, export,
  delete (with the entry count). The one-page create (P4.4) reuses these rows.

## Phase 5 · Friends and You (D-3, D-9, D-10 decided)

- [x] **P5.1** Friends feed (D11, DD5): Following, All, Discover; likes;
  replies inline on desktop; paging.
- [x] **P5.2** Someone's profile (D15) with Track this too (`copyTracker`),
  follow, followers and following.
- [x] **P5.3** Groups and challenges (D12) and a challenge (D13) with
  standings.
- [x] **P5.4** Joining (D14): your tracker when compatible, else a copy;
  leaving; inviting from Bluesky.
- [x] **P5.5** You (D16): profile edit, level and badges, and settings rows
  (check-ins, pause, default visibility, who can like and reply, streak on
  profile, keyboard shortcuts, blocked accounts, your data).

## Phase 6 · Surfaces not drawn yet

Each one: draw it first (add artboards to `docs/design/artboards/`) or build it
straight from the primitives if it's just rows. Note which in the PR.

- [x] **P6.1** Logged-out landing page and create account (replacing P2.10's
  minimal sign-in).
- [x] **P6.2** First run (D0a, D0b) wired to the onboarding presets, plus the
  profile step. D0b's Mornings and Evenings become `times` check-ins.
- [x] **P6.3** Reminders: web push from the backend, so scheduled and random
  check-ins reach you when the app is closed. Until this lands, a due check-in
  only shows when you open the app (random check-ins suffer most).
- [x] **P6.4** Time tracking: the running clock anywhere in the app,
  categories, the cross-device timer, and reconciling double stops.
- [x] **P6.5** Projects and milestones, including linked milestones.
- [x] **P6.6** Games and scorecards.
- [x] **P6.7** Lists and journals: the composer with images.
- [x] **P6.8** Charts inside boards and dashboards (D-4). Sharing a board or
  a chart to Bluesky waits for the composer (P6.14).
- [x] **P6.9** Auto-tracking: connecting a collection, filters, preview,
  backfill.
- [x] **P6.10** Private spaces and groups: destination choice, members, the
  space leaderboard, the not-encrypted sentence (needs D-8).
- [x] **P6.11** Notifications.
- [x] **P6.12** Moderation: report, block, who can like and reply.
- [x] **P6.13** Achievements, badges and the level-up toast.
- [x] **P6.14** Sharing to Bluesky: the composer, auto-share settings, invites.
  Includes D3's "Share to Bluesky" beside Done on the check-in summary
  (left out of P3.7 until the composer exists).
- [x] **P6.15** Supporters and referrals.
- [x] **P6.16** Leaderboard.
- [x] **P6.17** Export and "Download my data".
- [x] **P6.18** (#158) Empty, loading, error, offline and syncing states everywhere.
- [x] **P6.19** (#159) Read-only public pages for signed-out visitors (D-22): a
  profile, a tracker, a challenge and an activity page render without a
  session from the public AppView and PDS, with one bar offering Sign in or
  Create an account and nothing that writes; the gate gains a signed-out
  branch for those routes, and signing in from the bar lands back on the page.
  Needs: P6.18.

## Phase 7 · Cleanup

- [x] **P7.1** (#159) Delete or archive `docs/multitrack.md`, `docs/multitrack/`,
  `docs/grain*` and `docs/observatory.md`; rewrite CLAUDE.md's design and
  status sections for the new UI.
- [x] **P7.2** (#159) PWA manifest colours and icons, the theme colour in
  `vite.config.js`, and the OG card (`api/og.js`) in the new look. The
  splash is the check-in ink (`#17161D`, a manifest takes one value), so a
  dark device no longer flashes white; the in-page `theme-color` meta follows
  the theme and the check-in's dark page (`app/theme.js#setChromeColor`).
- [x] **P7.3** (#159) A full accessibility pass (keyboard, screen reader spot checks,
  contrast) and a full set of phone and desktop shots.
- [x] **P7.4** (#160) Owner feedback from the installed app: the tab bar floated
  above the bottom edge on launch until the first scroll (iOS 26's
  short viewport, WebKit 301108; `ui/base.css`), and motion between pages,
  sheets and a flow's steps (spec §3.5: `app/pageTransition.js`,
  `app/viewTransitions.js`, the sheet's rise and scrim handoff).
- [x] **P7.5** (#162) Owner feedback: a more minimal landing that shows more than
  it says. Five directions were drawn (try a card, one week, a story, a
  board, a day as a sentence) and the owner picked the board: the headline
  as the board's first tile, the sample week's tiles and the challenge
  around it, and How your data works the one section of words left
  (spec §10, "Landing").
- [x] **P7.6** (claude/charming-archimedes-3huvtm) Owner feedback: the
  landing's board takes presses. Six of its sample tiles log when pressed and
  their figures add up, each press coming back to where it began, and
  Reading's clock is running when the page opens (`utils/landingPlay.js`,
  `hooks/useLandingPlay.js`; spec §6, "Landing"). Nothing is saved. In the iOS
  app too since 2026-12-31 (iOS spec 00, I-136 settled as (b), C-310).
- [x] **P7.7** (claude/inspiring-turing-xs4dda) Owner feedback: the words
  under the landing's board quieter, and more of what the app does shown. A
  second line under the headline ("You own the data. Other apps can use it
  too.", the owner's pick), a
  new section, What else it does (trackers that log themselves from another
  app, challenges, groups, then four shorter items; `utils/landingFeatures.js`,
  `screens/landing/Features.jsx`), and How your data works and Coming soon to
  iPhone and iPad each a heading beside one panel of rows, where each was
  three cards (`screens/landing/WordRows.jsx`; spec §6, "Landing"). In the iOS
  app since 2027-01-01 (iOS spec 00, C-313).
- [x] **P7.8** (#213) Owner feedback, with a shot of
  an empty page saying only "Updating the app": a better updating and
  loading screen, animated, with the new mark. Where nobody is known to be
  signed in the loading screen is the splash (spec §10.5 "Loading", §3.5):
  the mark with its sheets fanning out and the E's days ticked one after
  another, then a wave through them, the app's name, and the update's words
  under it. `index.html` carries it, so a slow first load draws it before
  the app's code, and it dissolves into the page (`ui/splash.js`,
  `ui/splash.css`, `app/splash.js`, `app/useBootReveal.js`). Signed in,
  loading keeps its page's shape with the words where the sync words go.
  In the iOS app since 2027-01-01 (iOS spec 00, C-312).
- [x] **P7.9** (#219) Owner feedback, with a
  recording: Home's bell opened Notifications under You, and its "‹ You"
  then went to You, not back to Home. A page under You now goes back to
  where it was opened and says where that is ("Home", "You", "Settings",
  else "Back"), and one opened from Home's own page stays in Home, its tab
  lit, until you go back (`hooks/useYouBack.js`, `app/nav.js#placeOf`,
  `openerOf`, `fromHere`; spec §10.51). Notifications stays a page and the
  bell stays on Home alone. Web only (iOS spec 00, I-145).
- [x] **P7.10** (#226) The owner asked for a design and UX audit of the app across
  its screens with sample data (inconsistencies, misalignments, contrast,
  scroll hints), then for its High and Medium findings to be mended. All 19
  are (spec §10.56): scroll hints (a tracker's and a challenge's page show
  the arrow, now a tab on the bar's edge; the log sheet's privacy sentence
  stays over its buttons), contrast (a sunken card's hairline on the canvas
  and in dark; a custom colour too near the page), layout (Trackers' one
  header, one column for desktop sub-pages, titles by page level), a
  tracker's row (the toggle's look, one button for Home and Trackers, the
  emoji everywhere, one group heading), primitives (one label per button
  size, the minus and plus, a pick's geometry, filled and outlined cards),
  the running clock's strip on a page with its own foot, someone else's
  tracker's head, the folded space note, and read only past the free limit.
  Web, with three changes carried into the iOS core (I-150 has the rest).
- [x] **P7.11** (#247) The audit's 22 Low findings (the report the owner has; none
  is in the repo), which the owner asked for whole: "proceed with the 22 low
  findings". Each is answered (spec §10.66). Mended by a change: the
  check-in hero's edge in dark, an ink dot on a notification not seen yet,
  an empty state's secondary button on its sunken card; one left edge for a
  form's labels, a desktop tracker page's Log row under 1150px and a
  session's hours kept together, even two-line titles and a line of parts
  with no hanging dot (`ui/DotLine`), Trackers' board with no hole, a
  tile's ring, the swatches and Home's greeting at 320px, the landing's
  foot, Trackers' search placeholder, New group's column; a session's
  category in the log sheet, first run's phone header and foot, a
  profile's Share, the legal pages' headings and a sheet's title, an icon on
  every empty state, one outline strength, a bar under every badge still
  to earn that counts, a tracker foot's second action, Track this too in
  the page's foot, and no tab bar on the pages further in. Answered by a
  rule written down, with no change to the drawing: which empty state
  offers an ink button (one a screen), bare and carded checkboxes and their
  legends, filled controls on a phone and outlined ones on desktop, earned
  badges as cards and the ones to earn as rows, and New group's title with
  no progress bar. One fault was found on the way and mended: a tab page's
  title broke a letter a line beside an open inspector from 1000 to 1250px.
  Web only (iOS spec 00, I-160).
- [x] **P7.12** (#237) The owner, with one tracker (Books) and a Home that
  showed a greeting and nothing else: "Should we have … an empty state that
  has some information about that and then directs people to create a
  tracker or track stuff?" Home has a state for trackers and none to log day
  by day (`homeModel.js#nothingByHand`, `NOTHING_BY_HAND`; spec §10.57):
  every live tracker under Your trackers with its own button (Add a book,
  Log a film, Open), then the card "Nothing to log each day yet" with New
  tracker. It covers trackers that count themselves, Books and Films,
  projects and ones past the free limit, and takes the place of the Your
  projects row. The harness has `only:<names>` to make such an account.
  Web only (iOS spec 00, I-152).
- [x] **P7.13** (#239) Owner feedback, with two shots
  of Friends' All: a check-in deleted from its card's More stayed in the
  feed under "Entry deleted". The index's row of your own entry now yields
  to the store (`utils/feedItem.js#ownRowGone`, `state/deletedHere.js`), so
  one deleted here or taken off your profile leaves the feed at once; its
  card fades as its place closes up and the cards under it move up, and
  Undo (on the off-your-profile toast too) opens the place again
  (`ui/Presence`, `utils/listPresence.js`; spec §3.5, §10.59). Web only
  (iOS spec 00, I-154).
- [ ] **P7.14** The same motion where other lists lose a row (a tracker's
  history and journal, an area's Edit, Notifications): `ui/Presence` is
  there for them and none uses it. And an entry leaving a card that stays
  (its chip) isn't animated. Ask the owner which are wanted.
- [x] **P7.15** Nothing is written that atproto can't hold (architecture
  rule 23): the store refuses a fraction, or a figure past 2^53, before the
  screen shows it, and the queue takes none; a lexicon field of a type
  atproto hasn't got (`float`) fails `npm run lint:lexicons`; a draft's place
  count is a whole number. `check-whole-numbers` is new and `check-sync`'s
  fake host refuses what a real one does.
- [x] **P7.16** (#250) Owner feedback, with two phone shots: tapping a check-in's
  reply field zoomed the page in. No field is under 16px on a phone (spec
  §8): the reply field and the small SearchField are 16px on touch, and the
  amount's figure stops shrinking at 16px. `scripts/design/check-field-zoom.mjs`
  is new. Not seen on an iPhone yet.
- [x] **P7.17** A lazy chunk's file that didn't come (the owner's phone,
  2027-01-01: Trackers as "This page didn't load" that Reload didn't clear,
  then the board with no styles of its own; spec §10.69, data-map §5.5).
  The build's loader never asks twice for a file on one page, so a
  stylesheet that failed once gave the error page to a screen opened cold
  and an unstyled screen to one loaded ahead. `utils/chunkFiles.js#loadChunk`
  (every screen, every app-wide sheet) fetches it again with `cache:
  'reload'`, links it again and makes the import once more; a file the
  server no longer has still reloads the page; no chunk is taken while a
  stylesheet is missing. `check-shell` (over the build's loader imitated),
  `check-build` (the built loader's words), and a real build in Chromium
  behind `scripts/preview/serve-built.mjs`, with the harness's new
  `--ahead`. Web only: the iOS app has no such files.
- [ ] **P7.18** What P7.17 leaves: see it in Safari (a kept 404 and its
  replacement were seen in Chromium only); a module Safari names no file
  for still has only the error page's reload; the worker's install still
  fails on a kept 404 until it runs out (`public/sw-install.js` asks with
  the browser's cache: a retry past it would need `check-build`'s cases);
  and a sheet that failed to open stays failed until a reload
  (`React.lazy` keeps a rejection), as before.
- [x] **P7.19** Owner feedback, with a phone shot of a group of 168: its
  members pushed Run the group far down. A group's page shows five and See
  all, and everyone is at `/friends/groups/members?group=`, with a search by
  name, handle or role and the same menus (`utils/groupMembers.js`,
  `screens/groups/members.jsx`, `GroupMembers.jsx`; spec §10.77). Both kinds
  of group; going in and back asks no member's host again. Web only (iOS spec
  00, I-169).
- [x] **P7.20** Waiting to join the same way (the owner, asked after P7.19:
  "yes"): the newest three on the group's page, a long message cut, and See
  all 24 to everyone waiting at `/friends/groups/requests?group=`
  (`GroupRequests.jsx`, `requests.jsx`; the page both lists share is
  `PeoplePage.jsx`; spec §10.77). Web only (I-169).
- [ ] **P7.21** What P7.19 and P7.20 leave: see both over a real group of that
  size, on a phone.
- [x] **P7.22** An older page under newer code (the owner's phone, 2027-01-02:
  You's tiles one a row with no space between them; spec §10.69, data-map
  §5.5). Opened as an update's worker took over, a page could be the build
  before's with the new `/app.js`, and nothing reloaded it. The entry carries
  its stylesheet's name (`vite.config.js#ownStyles`) and puts that one in the
  page before the first drawing (`utils/chunkFiles.js#pageStyles`).
  `check-shell`, `check-build`, and `serve-built.mjs`'s new `--page`. Web only:
  the iOS app has no such files. Not seen in Safari.
- [x] **P7.23** A person's feedback, with a phone shot: two trackers with "+26"
  buttons, where 26 was the goal they meant to set, and no way to take back a
  press. What each tap adds is a sentence with Change
  (`settings/InputFields.jsx#CountStep`), and a count's own plus goes through
  `hooks/logNow.js#stepNow`, with a toast and Undo (spec §6 "What each tap
  adds", §10.95). Web only (iOS spec 00, I-185).
- [x] **P7.24** No keyboard over a sheet that just opened (the owner, with a phone
  shot of New board). On a touch device a sheet takes focus itself, as it opens
  and as its steps change (`utils/mobileAutofocus.js#sheetFocus`, in
  `ui/Sheet.jsx`), and the sheets that were let off the rule no longer are; Add
  an account no longer opens on an error (spec §8, §10.96). Web only (iOS spec
  00, I-186).
- [x] **P7.25** Names and pictures where they were missing (the owner, twice on the
  feedback board, 2027-01-02): Home's phone strip, replies and a challenge's notes,
  the standings, New challenge's people search, and someone else's tracker's page
  (spec §10.100; web, iOS spec 00's I-189).

## Phase 8 · Units, metrics, Areas and workouts (D-24 to D-28)

From the owner's question (2026-11-02) about templates for runs and rides with
a map. Each item writes its record changes into the lexicons first (additive
only), then `spec.md`'s screens and words, then builds;
`docs/tracker-framework-build-spec.md` follows any change to the tracker model.

- [x] **P8.1** (#163) Units (D-24, D-25). `utils/units.js`: the dimensions, base
  units, conversion, parsing, formatting and the default system from the
  device's region, asserted by a new `scripts/check-units.mjs`. Lexicons:
  `preferences.units`; `dimension` and `unitOverride` on number trackers and
  on the dataset's `#field`. A Units row in settings. Every printed figure
  through the units module (the log sheet and `ui/AmountInput`, history, tiles
  and charts, feed cards, profiles, challenges and standings, check-in cards,
  share text, the OG card, exports) and every typed one converted on the way
  in. Challenge matching by dimension (`utils/challenge.js#compatibleTrackers`),
  the consumer promoting `dimension`, dimensions on the presets that measure
  something, and a unit for the MCP `log` tool and the Agent access
  instructions. Needs: nothing.
- [x] **P8.2** (#163) Metrics on a tracker (D-26): `metrics[]` (at most 8,
  the `#metric` def on the number, time and dataset lexicons), derived by
  `utils/trackerMetrics.js` and asserted by `scripts/check-metrics.mjs`; the
  Metrics section and its editor in a tracker's settings, the tiles on its
  page, the lines under its row in Trackers, a target per metric. Forms,
  number and time were built together. Needs: D-26.
- [x] **P8.3** (#163) Private fields (D-26): a visibility per field in settings and
  New tracker, the private part in the personal space (the lexicon, the
  space's declaration, the outbox, the owner's joins, delete), and the words
  beside a private field. Needs: D-26, P8.2.
- [x] **P8.4** (#163) Areas (D-27): a folder's page at its permalink, the members'
  figures and metrics, editing members there, the word Area wherever the UI
  said folder, area templates from the personas, first run making an area,
  and the private part for members in a space. Needs: P8.2.
- [x] **P8.5** (#163) Workouts (D-28): the form kind's `entryMode: "workout"` and
  `sport`, the workout fields with their dimensions, the workout's log body,
  check-in card and page (this week's distance, pace or speed, the longest,
  from P8.2's metrics), and New tracker's Workout choice. No new collection or
  SQL. Needs: P8.1, P8.2.
- [x] **P8.6** (#163) Routes (D-28): routes off until turned on in a workout's
  settings, then Public (the start and end trimmed before writing) or A
  private space (P8.3); the simplified line in the entry; the route drawn as
  an SVG line on cards, tiles, a workout's page and the OG card, no basemap;
  GPX and FIT import keyed by the source's id; `docs/design/companion-app.md`
  for the native app planned later. Needs: P8.3, P8.5.
- [x] **P8.7** (#163) Templates: Running, Cycling, Swimming, Walking, Hiking
  and Rowing workouts (`workout-run` to `workout-row`; Rowing's words are
  spec §10.30), and Running and Cycling areas. Needs: P8.4, P8.5.
- [x] **P8.8** How precise a measured tracker is (D-54, from the owner's
  phone shot of Water in fl oz). Lexicons: an optional `precision` (`{ unit,
  places }`) on number trackers and the dataset's `#field`. `units.js`
  (`placesOffered`, `cleanPrecision`, `precisionFor`, `decimalsOf`,
  `stepOf`), `figureHelpers.js#typedPlaces`, `trackerForm.js#setPlaces` and
  `setColumnPlaces`; the control is `FieldsEditor.jsx#MeasuredPair`. Spec §6
  "Units", §10.61. Web only (iOS spec 00, I-155). Needs: P8.1.

Not scheduled: the native companion app itself (D-28, decision 4); its design: `docs/design/companion-app.md`.

## Phase 9 · Signing in, accounts and pace (D-29, D-30)

- [x] **P9.1** Sign in as anisota does (D-29): the handle looked up before
  the trip ("Is this you?", "Continue at bsky.social"; `utils/signInIdentity.js`,
  `services/identityService.js`), Welcome back with the accounts this device
  has signed in with, and the Accounts sheet (switch, Add an account, sign out
  of or forget another; `screens/accounts/`) over the BFF client's several
  accounts (`oauth-client-backend.js`, `utils/accounts.js`, `useAuth`).
  Spec §6 "Sign in and accounts", §10.32. Needs: nothing server side.
- [x] **P9.2** Pace toward a goal (D-30): By when and Checkpoints in a reach
  goal's settings (New tracker too), the pace model
  (`utils/goalPace.js`, asserted by `scripts/check-goal-pace.mjs`), a
  number tracker's head (the bar's mark and the pace note), the Pace and
  Checkpoints sections on a tracker's page, the Goal row's date, and the
  challenge's pace on its page and Home's card. Lexicons: `startDate` and
  `checkpoints` (`#checkpoint`) on the shared `#goal`. Spec §6 "Pace
  toward a goal", §10.33. Needs: nothing server side.
- [x] **P9.3** Pace toward a goal, the follow-up (D-30 §8 to §13): a total
  or a count counting from a date (`goal.countFrom`, read by the goal
  engine), Start again (with Undo), checkpoints dated without By when and
  added from the page as they come, a toast when one is reached, the pace
  in a few words on Trackers' rows, the board's tiles, Home's rows and the
  check-in, and the goal form keeping a reach's cadence. Lexicons:
  `countFrom` on the shared `#goal`. Spec §6 "Pace toward a goal", §7
  "Pace words", §10.33. Needs: nothing server side.
- [x] **P9.4** This year (D-30 §14): a yearly goal with no date to pick.
  Counts' third choice, between Everything and From a date, is the goal
  counting from 1 January to reach by 31 December of the year it is picked
  in, its two dates not shown (`utils/goalForm.js#countsPatch`,
  `formCounts`, `formIsYearly`, `yearDays`, `yearGoal`;
  `settings/GoalPlanFields.jsx`), read back from a goal whose dates are this
  year's ends; Books and Films start their Reach on it
  (`GoalFields.jsx#startGoal`). No lexicon change: it is the goal P9.3
  already stores. Web only (iOS spec 00's I-151). Spec §6 "Pace toward a
  goal", §10.33. Needs: nothing server side.

## Phase 10 · Books and films (D-31)

- [x] **P10.1** The ground: `utils/library.js` (which trackers are Books or
  Films, the shelf and the diary, stars, the sheets' drafts and what stops a
  save, every record they write, the plan of a film's writes; pure,
  `check-library`), `services/catalogService.js` (Bookhive's search,
  Wikidata's films), `services/libraryService.js` (read whole, write in
  order with `swapRecord`, roll back), `state/libraryStore.js` (the records
  read, shared, the count synced from them), the Bookhive and Popfeed
  integrations in `backend/lib/scopes.js`, a bare `YYYY-MM-DD` read as the
  day it names (`connection.js#recordLocalDate`), and the two kinds in New
  tracker (`trackerForm.js#KINDS`, `pickLibrary`, `logsItself`).
- [x] **P10.2** Books: the shelf on the page (`screens/library/LibraryParts.jsx`),
  the book sheet (`BookSheet.jsx`: Bookhive's search, the shelf, dates,
  progress, stars, review, owned), the settings section in From another
  app's place (`LibrarySection.jsx`), `ui/StarRating`.
- [x] **P10.3** Films: the diary and watchlist on the page, the film sheet
  (`FilmSheet.jsx`: Wikidata's search, watched or want to watch, the day,
  stars, review, spoilers, a rewatch, off the watchlist), and the row, the
  tile and the one tap for both (`library.js#libraryRowWords`,
  `libraryTile`, `oneTap.js`'s `library`). Spec §6 "Books and films",
  §10.34. Needs: nothing server side (the step-up registers the NSIDs).
- [x] **P10.4** Your place by percent, and books in progress on the goal
  (D-31 §7, web; #251): the book sheet's "Keep your place by" Percent or
  Page (`library.js#BOOK_MEASURES`, `setBookMeasure`, `bookForm`'s
  `measure` and `percent`, `bookRecord` writing Bookhive's
  `bookProgress.percent`), and a Books tracker's head
  (`library.js#booksUnderWay` and `underWayWords`,
  `libraryStore.js#useBooksUnderWay`, `heroModel`'s `ctx.underWay` and
  `progress.partial`, `ui/ProgressBar`'s `partial`). `check-library`.
- [ ] **P10.5** The same in the iOS app: its book sheet keeps a place by
  page only, and its head draws no books in progress.
- [ ] **P10.6** A log of each update to your place, if the owner wants one
  (D-31 §7). Needs: a record of this app's own (a new lexicon, in
  `APP_COLLECTIONS` and `authFull`, published a day before the app writes
  it), and where it shows.

## Phase 11 · Delete account (D-32)

The contract is `docs/design/account-deletion.md`.

- [x] **P11.1** The server and the consumer: `sql/028_account_deletion.sql`,
  `POST /account/delete`, a session that remembers its data was deleted
  (`DATA_DELETED`), Stripe cancelled, an App Store purchase that belongs to
  nobody claimed by Restore alone, one account's events in order in the
  consumer, and what it does when an account leaves the network.
- [x] **P11.2** The web: the page, the held app and Done
  (`utils/accountDeletion.js`, `state/deletionStore.js`,
  `services/accountDeletionService.js`, `screens/settings/DeleteAccount.jsx`,
  `DeletingAccount.jsx`), Forget taking an account off the device whole, the
  policy's words. `check-account-deletion`.
- [x] **P11.3** iOS: the same (`docs/ios/port/00` §7 and `13`).
- [ ] **P11.4** Deploy it, in this order (contract §17; the owner's commands
  are in `docs/ios/README.md` "Yours to do, in order"): the five questions to
  the live database, then `sql/028`; the backend; the consumer; the web with
  the policy's lines and `POLICY_DATE` on that day; the iOS build with the notes
  for App Review. Each works with those before it and does no harm without the
  ones after. What nobody has seen yet is the contract's §21.

## Phase 13 · Bluesky follows and blocks (D-36)

- [x] **P13.1** The server: `sql/032_bluesky_graph.sql` (who counts what, the
  index of their Bluesky records, the views over both sources,
  `trackerapp_accounts_here`, the settling and its notifications), and the
  consumer's preferences entry and `graph.js` (a reading of each list, then a
  subscription for those accounts alone).
- [x] **P13.2** The web: `utils/bskyGraph.js` and the store's `graph`, first
  run's profile step, Settings' row and sheet, every reader of who you follow
  and block, the feeds' long lists in several reads. `check-bsky-graph`.
  Spec §10.38.
- [ ] **P13.3** Deploy it: `sql/032`, then the consumer (`docs/SETUP.md` §6).
  The web can go before or after: it offers nothing until both are there.
- [x] **P13.4** iOS: the same, over the same setting
  (`docs/ios/port/27-bluesky-graph.md`). Written in a cloud session, then built
  with Xcode and tested on an iPhone and an iPad simulator on 2026-12-28.

---

## Phase 12 · New trackers start Public (D-35)

- [x] **P12.1** The web: `utils/healthData.js` (what counts as health, what a
  new tracker starts as, what a copy asks), the store's default and its copies,
  New tracker, first run, New area, Track this too and Duplicate
  (`screens/shared/WhoCanSeeSheet.jsx`), a workout's heart rate column, the
  setting's words, the landing, the sign-in and the policy. `check-health-data`.
  Spec §6 "Health trackers ask", §10.37.
- [x] **P12.2** iOS: the same (`Util/Health/HealthData.swift`,
  `WhoCanSeeAsk.swift`, `Screens/Shared/WhoCanSeeSheet.swift`; 00's C-282).
  Built and tested on a Mac on 2026-12-27 (`docs/ios/README.md`, the session log).
- [ ] **P12.3** The preferences lexicon is published again (2027-01-01). Left for
  the owner: read the policy's two sentences (`constants/legal.js`); and have someone
  qualified look at a Public default against data protection law (D-35).

## Phase 14 · Emoji and any colour (D-37)

No artboard: built from a mock-up the owner approved (spec §3.3 "A colour of
your own", §6 "One emoji and colour per tracker" and "Emoji and colour",
§10.39).

- [x] **P14.1** Any colour. `utils/customColor.js` works a hex out to the
  fifteen `--l-*` roles in both themes, to the labels' contrast rules;
  `utils/labelStyles.js` writes them once per colour, so `data-label` carries
  the hex and no component changes. `check-tokens.mjs` sweeps 7,102 colours
  through every pair it asserts for a label. `ui/ColorField`, `Swatches`'
  Any colour, the colour sheet (`screens/shared/ColourSheet.jsx`), the share
  card's route in a custom colour.
- [x] **P14.2** The emoji is the mark. `utils/trackerGlyph.js#emojiFor` and
  `screens/shared/TrackerGlyph.jsx` draw a tracker's emoji everywhere a line
  glyph was (rows, tiles, the check-in card, heads, Home, Friends, charts'
  sheets, challenges); a tracker without one wears a stand-in. `ui/Emoji`.
- [x] **P14.3** Picking one. The emoji sheet (`screens/shared/EmojiSheet.jsx`:
  every emoji, searched; nine groups; suggestions from the name) in New
  tracker's Details and a tracker's settings; an emoji asked for at create
  (`trackerForm.js#createBlocker`), seeded for a workout, Books and Films,
  written by first run for every idea. `--variant colours` in the harness.
- [x] **P14.4** iOS. Written on 2026-12-28 in a cloud session, then built with
  Xcode the same day and tested on an iPhone and an iPad simulator, with what
  that found mended (`docs/ios/README.md`, the session log). It draws the emoji
  and a hex's own colour everywhere, asks for an emoji in New tracker, and has
  both pickers; the colour sheet is the system's picker (iOS spec 00, C-287 and
  I-135).

## Phase 15 · Old check-ins follow their tracker (D-38)

- [x] **P15.1** The web. The feeds and profiles read `trackerapp_feed_entries`
  (`sql/033`) in place of the entry table; `utils/feedItem.js#entryOnProfile`
  says the same of your own; a check-in's More offers who can see it only while
  its tracker is public; the note in a tracker's settings.
- [x] **P15.2** iOS. TrackerKit's `FeedService.entries` names the view;
  `FeedItem.entryOnProfile` is the web's rule, which your own items,
  `FriendCard.ownEntry` and `ActivityPage` ask; the card's menu leaves the choice
  out (`FriendCard.choosable`); `WhoWords.loggedBefore` takes the web's note;
  `PreviewAppView` answers the view, and the exporters ran again.

## Phase 16 · Trackers opens on the board (D-39)

- [x] **P16.1** The web. `app/nav.js#TRACKERS_PATH` is `BOARD_PATH`
  (`/trackers/board`), so the tab bar, the sidebar (`ui/shell/navIcons.jsx`,
  held to it by `check-shell`) and every plain way to Trackers open the board.
  The list keeps `/trackers` as `LIST_PATH`, where the switch, the links to
  archived trackers and `AREAS_PATH` go. Both views are the place's own page to
  a page transition and to the boot screen's shapes.
- [x] **P16.2** iOS (2026-12-31, on a Mac; the owner asked for what the web's
  session left open to be carried). `TrackersViewState()` starts on the board,
  `Paths.trackersPath` is `Paths.boardPath` and the list is `Paths.listPath`,
  `PageTransition`'s places follow the web's, and the router's
  `openTrackers()` opens the board, `openList()` the list. The tab still shows
  the view its scene last showed (iOS spec 00, C-307; 12 §1.3). The boot
  screen's sidebar went with it: `GatePhase.bootChrome`'s `.side` (C-308, 11
  §2.1).

## Phase 17 · The terms step and the account's email (D-40, D-41)

`docs/EMAIL.md` has how both work and what is unverified.

- [x] **P17.1** The server, on top of the email branch (#170: the address
  table in `sql/027_account_email.sql` and `028_email_sending.sql`,
  `lib/account-email.js`, `/account/email`, sending through Resend).
  `sql/034_terms_and_email.sql`: the private `trackerapp_terms_acceptances`,
  the `withheld` mark on `trackerapp_account_emails` with its trigger, and
  `trackerapp_account_dids` and `trackerapp_forget_private` again, so Delete
  account and an account that is gone take both tables.
  `backend/lib/account-terms.js` and `api/account/terms.js`
  (`/account/terms`, with the newsletter's tick); the `account:email` scope
  behind `ENABLE_EMAIL` (`lib/scopes.js`, `lib/config.js`, the fallback
  ladders in `api/oauth/login.js` and `step-up.js`); the callback reads the
  address, for four seconds at most, before it hands the session over;
  `/oauth/session` says `terms` and `email: { held }`, never the address.
  `check-account-terms`, and 034 run for real in `check-account-sql`.
- [x] **P17.2** The web. The gate's `terms` phase (`app/gate.js`,
  `AppRoot.jsx`), `screens/terms/AcceptTerms.jsx`, the legal pages open under
  it and lead back; Settings' Email newsletter and Email notifications rows
  (`hooks/useEmailChoices.js`, Settings only, asking `mayWrite`); the step's
  words in `utils/terms.js`, the sheets' in `utils/youSettings.js`; the
  client's `acceptTerms`; the policy's and the terms' lines, `TERMS_VERSION`
  and `POLICY_DATE`. `check-terms`; the harness's `--terms` and `--email`.
- [x] **P17.3** iOS. The step before first run (the gate's phase in
  `GatePhase.swift`), the two email rows and their sheets, the words through
  an exporter, and Email Address in `PrivacyInfo.xcprivacy` and the App Store
  answers (`docs/ios/app-review.md`). iOS spec 00, C-311. Written on Linux:
  not built or seen on a Mac yet.
- [ ] **P17.4** The owner's. Read the policy's lines (ideally with someone
  qualified); sign in once and look at the host's page and at Settings (the
  switch is on since 2026-12-31, and no sign-in has been finished with it).
  To send anything: verify `updates.ethogram.app` in Resend, then
  `RESEND_API_KEY` and `EMAIL_FROM` (`docs/SETUP.md` §9a).
- [ ] **P17.5** Not built: a sender for notices to every kept address (a
  change to the terms), an onboarding sequence for people who ticked the
  newsletter, and bounces and complaints fed back from Resend
  (`docs/EMAIL.md`, "What sending still lacks"). The daily digest begins with
  whoever has waited longest (2027-01-01), so a run that stops for time reaches
  everyone in turn; an address Resend refuses every day stays at the front of
  that line until bounces are fed back.

## Phase 18 · Free limits, lifted by supporting (D-43)

Everything stays off until P18.7 (`limits: null` limits nothing), so
each item can merge on its own.

- [x] **P18.1** The rule and where it comes from. `utils/limits.js`, pure: which
  trackers count, which stay usable (the oldest first), the same for boards,
  the 30 days after support ends, and the words. The numbers come from
  `/api/stripe/status` as `limits: { trackers, boards } | null`, set by the
  backend's environment, with when support ended. The last answer is kept on
  the device by DID (a new key in `utils/accountDeletion.js#DEVICE_KEYS`).
  `check-limits` asserts it, unknown and offline included.
- [x] **P18.2** Trackers. The store refuses a new or unarchived tracker past the
  cap (`createTracker`, `toggleArchive`), and every write of an entry to one
  that is read only, a connection's sync and an import with them; joining a
  challenge is let through. Each screen that treats an archived tracker as read
  only does the same for these, through one predicate in place of its own
  `archivedAt` test. New tracker, Duplicate, Track this too, New area's
  templates and first run say how many are left before anything is filled in.
- [x] **P18.3** Boards. New board past the cap, and editing or arranging one
  that is read only.
- [x] **P18.4** Words. The Support sheet ("Nothing you track depends on it." was
  no longer true), the Terms ("Supporters get a public badge."), the privacy
  policy if the status keeps anything new, with `POLICY_DATE`,
  `docs/SUPPORTERS.md`, and spec §6.
- [x] **P18.5** iOS. The rule ported to TrackerKit against fixtures from
  `utils/limits.js`, the store's refusals, the screens, the Support sheet, and
  the review notes (`docs/ios/app-review.md`): more than a badge is a better
  answer to guideline 3.1.2(a), "ongoing value". Shortcuts, widgets and Health
  sync log too, so they ask the same rule (iOS spec 00, C-304). Written with no
  Mac: TrackerKit is built and tested on Linux, the app's own files are only
  parsed, so building the app and seeing its screens is still to do.
- [ ] **P18.6** Group size, on groups at our own host. Waits for the owner (D-43,
  "Open"). An outsider asking to join may not be able to read `memberCount`, so
  the backend needs a way to count that doesn't depend on who is asking.
- [ ] **P18.7** Turning it on, the owner's: Stripe's prices, keys and webhook
  (`docs/SUPPORTERS.md`, "Setup"), the App Store products approved, one real
  purchase on each, then the limits in the backend's environment.
- [x] **P18.8** Support the app, where people see it and with its price
  (D-47; web and server). The backend reads the two Stripe prices and sends
  them with the status (`lib/stripe.js#planPrices`, `prices`); the Support
  card on You and first on Settings, the sidebar's link, the row kept for
  supporters; the sheet as a pitch (the free slots filled with your own
  trackers, what support gives, the badge beside your name, the plans with
  their prices; their buttons are P18.9's). `utils/supportPitch.js` (pure) has the
  rules and the words, `check-support` asserts them, and the harness takes
  `--prices`. The supporter badge is a mark with no word (`Icons.supporter`),
  and a press opens what it means (`openSupporter`,
  `screens/you/SupporterSheet.jsx`). Not in the iOS app (I-146). The owner's: look at it against the
  real Stripe prices once it is deployed, and read the words.
- [x] **P18.9** The Support sheet's plans are two buttons (D-47's 7 and 8;
  web). The sheet's foot, which is always in view, holds a button for each
  plan that says what pressing it costs, the monthly one the primary and the
  yearly one with what a year saves, then the line about stopping and tax
  (`supportPitch.js#planButtons`, `checkoutNote(prices)`; `planChoices` and
  `firstPlan` are gone). Before, the plans were a radio group in the part
  that scrolls, and on the owner's phone the yearly one was under the fold.

## Phase 19 · Link previews (D-44)

`docs/OG.md` has how it works, its limits and what is unverified.

- [x] **P19.1** A page's own address shows a preview. `src/utils/pagePreview.js`
  (pure: which card an address gets, each card as a model, the privacy
  rules), `og/read.js` (the public reads, with the host rule and the limits),
  `og/board.js` (the Board look), `og/tags.js` and `api/page.js` (the shell
  with a page's tags, for link readers), `api/og.js` (`?path=`, and the share
  links' cards in the same look), `vercel.json` (the readers' rewrites),
  `index.html`'s default tags, `APP_ORIGIN`. `scripts/check-link-previews.mjs`.
- [ ] **P19.2** After the first deploy. **Seen** on 2026-12-31, asked from
  outside with `curl` (`docs/OG.md`, "What the first deploy showed"): the
  build fits the edge size limit, the routing rule with seven readers' and
  two browsers' `User-Agent`, a group's address, the shell fetch, the emoji
  and the index at the edge, and cards for real profiles, trackers, entries
  and a group. **Mended after it**: a face is asked for as a JPEG (Bluesky's
  picture host answers a WebP, which the renderer can't draw, so every face
  was initials), and a text with a word led by `@`, `#` or `-` is laid out
  word by word (the renderer never starts a line with one, so a bio of
  handles ran off its tile). **Left**, the owner's: a real paste into
  Bluesky, Slack, Discord and iMessage; the two mends seen deployed; a
  challenge's card, a route and a custom colour from real records, once
  there are some.
- [x] **P19.4** Share on a profile gives the profile's own address
  (`ethogram.app/profile/<handle>`, no referral code), so the card is the
  page's, with the public trackers (`friends/share.js#profileLink`, and
  `ShareActions.profileLink` in the iOS app, parsed on Linux only).
- [x] **P19.5** Every other link the app gives is a page's own address too, with
  `?ref=` and nothing else: invites, challenges, boards, charts, check-in
  summaries and trackers' posts (`utils/shareText.js`, `shareBoard.js` and
  `friends/share.js` over `appLink.js#buildAppLink`; `og.js#shareUrl` is gone),
  and the same in the iOS app (`AppLinks.shareURL` is gone). `/s` stays for the
  links already out there. `docs/OG.md`, "The links the app gives".
- [x] **P19.6** Feedback and the plain public pages have cards of their own.
  `/feedback` the top of the board, `/feedback/:did/:rkey` what it says, its
  status and its votes (`pagePreview.js#feedbackCard`, `feedbackItemCard`,
  `og/read.js#boardOf` by the owner's and the moderators' word alone, a
  `feedback` layout in `og/board.js`), and `/privacy`, `/terms`, `/contact`
  and `/create-account` their heading (`plainCard`, no read); two rules in
  `vercel.json`. `docs/OG.md`; D-44. Not seen deployed, nor over real
  feedback: the board has none yet.
- [x] **P19.7** Share behind the three dots, for one tracker or one log: its own
  page's address, so the card is that page's (`utils/recordShare.js`,
  `friends/share.js#trackerLink` and `entryLink`, `shared/shareItems.jsx`). On a
  friend's card (`FriendCard`, a card of several asks which, `ShareSheet.jsx`),
  the sheet a chip opens, a tracker's page (yours and anyone's), a history row, a
  journal entry, today's sessions, and the tiles of a profile and Discover. Spec §6
  "Sharing a link", §10.98.
- [ ] **P19.8** Not in the iOS app (iOS spec 00, I-188).
- [ ] **P19.3** Not built, each the owner's to ask for: a tracker's own
  post opening its page rather than Home; a composed post's card in its
  tracker's colour and emoji; a group's card saying more than its handle (needs
  groups to publish a public profile).

## Phase 20 · Trackers suggested from your other apps (D-45)

- [x] **P20.1** The model and the read. `utils/appSuggestions.js`, pure: the
  catalogue of six, which collections to read and how deep, a suggestion by
  the dates inside the records, teal.fm's two collections and Rocksky as one,
  what is already tracked, three rows and Show n more, the words, how far back
  each starts. `trackerStore#readOtherApps` (`describeRepo`, then a few pages
  of each collection the account holds from the list) behind
  `hooks/useAppSuggestions.js`, which keeps the answer in memory for five
  minutes; `importPastFrom`, a history import of only the days from one on.
  `check-app-suggestions` asserts the model, `check-sync` the store over a
  fake host.
- [x] **P20.2** First run. From your other apps on the ideas step, none
  ticked; a suggestion in the setup step's list with the line saying how far
  back it starts, and the sentence for picks no check-in can ask about; Finish
  makes the tracker and brings in its past quietly (everything for Books and
  Films, 30 days for the rest).
- [x] **P20.3** New tracker. The same rows open From another app's details;
  a press fills the draft. A tracker's From another app says "The days
  before · From 1 Dec" after a part import. The privacy policy says what is
  read.
- [x] **P20.4** iOS. The suggestions, the part import, the setup step's two
  lines, Rocksky and Semble in the form's known sources, and "From 1 Dec" in a
  tracker's settings. iOS spec 00, C-314. Written on Linux: not built or seen on
  a Mac yet.
- [ ] **P20.5** A real account. Everything was checked against fakes. One
  sign-in with an account that has teal.fm plays, a Bookhive shelf and a
  Popfeed diary would show whether the figures, the 30 days and the two reads
  through the BFF hold on a real host, and how long the first step waits for
  them.
- [x] **P20.6** After the teal.fm fix lands (another session's work):
  `fm.teal.feed.play` gets its name in the form's known sources there, which
  turns New tracker's preview from "records" to "plays" for a tracker
  suggested from it. Then whether to suggest a tracker of distinct artists
  (D-45, "What this doesn't settle"). The fix landed on 2026-12-31 with the
  name; the owner's answer on artists is P20.7.
- [x] **P20.7** New artists and New albums (D-45 §11, 2027-01-01; web). Two
  more entries in `APP_SUGGESTIONS`, over the plays Songs played reads and
  no other request, each counting "How many new ones" over a name
  (`artists.artistName` and `releaseName` in teal.fm's plays, `artist` and
  `album` in Rocksky's scrobbles). An entry's `metric` and a source's
  `field`; the row's figure is the different names played in its window;
  `trackedSuggestion` goes by the way of counting too; `sameIdea` leaves
  the catalogue's own idea of new artists (`music-artists`) out of the ideas
  while New artists is suggested, by what it counts and not only its name. No lexicon, SQL, server or counting-code change
  (`COUNTED_AS` stays 1).
- [ ] **P20.8** New artists and New albums in the iOS app (iOS spec 00,
  I-200): `AppSuggestions.swift`'s catalogue and its `tracked`, and first
  run's More ideas. `Fixtures/first-run.json` holds no play with an artist's
  or an album's name, so the exporter wrote nothing and the app's tests
  stand; the oracle needs such plays when this is carried.

---

## Phase 21 · Levels (D-46)

- [x] **P21.1** Four faults, on the web and in TrackerKit. A log counts at once:
  your own total is the higher of this device's count and the server's, which
  was always one log behind (`leveling.js#ownLeveling`, `hooks/useLeveling.js`).
  What private spaces earn is added on top and counts for you alone, said on
  Achievements and over the leaderboard; before, one public record was enough to
  drop your level to what the server could see. Streak badges count every kind
  of tracker and check-ins, and are for the longest streak there has been, so a
  streak that ends takes none back (`metrics.js#longestStreak`). The level said
  is kept on the device beside the public one (`utils/levelClaim.js`, the
  snapshot's `levelSaid`), so the public record never holds a level private
  spaces lifted. `check-leveling`.
- [x] **P21.2** New scoring and a new curve (D-46, `docs/design/leveling.md`):
  `utils/leveling.js`, `sql/035_level_scoring.sql` and `Leveling.swift`,
  together. Achievements' XP rows say the caps ("The first 5 of 10 trackers ×
  20 XP") and what a day earns. A past day logged again keeps its `createdAt`
  (`trackerStore.js#logNumber`), which is how a late log is told from one made
  on the day. `check-leveling` runs both counts over the same people, the edges
  of every rule among them.
- [x] **P21.3** What a tracker reached (`utils/reached.js`): a goal, a checkpoint or a
  finished project is written into the tracker's own `reached` list as it happens
  (`#reached`, the six tracker lexicons; `app/effects/GoalWatcher.jsx`,
  `trackerStore.js#recordReached`), and comes off again if it is undone the same
  day. 100 XP for a goal or a project, 25 for a checkpoint; the best one a month on
  each tracker, and three a month in all, the limit the item asked for. The view
  reads the list from the tracker's record, which the consumer already keeps whole,
  so nothing changed there. A goal over a private column is never written down: the
  record is public (D-26). `check-reached`, `check-leveling`.
- [x] **P21.4** 38 badges, most of them in families (a streak of 7, 30, 100 and 365
  days; days logged; goals; workouts, journal days, timer hours, books and films),
  coming back after two weeks away, and `unstoppable` and `dedicated` renamed, since
  both were titles too. A streak is counted in days, so five weeks of a weekly goal
  is 35. Achievements shows the next badge of each family with how far along it is,
  nearest first; You and Achievements offer the furthest of each to wear. The
  check-in's summary says what it earned ("36 XP", "140 to level 8":
  `leveling.js#checkinXp`). `check-leveling`, `check-you`.

## Phase 22 · Speed

What was measured, how, and the whole list: `docs/performance.md`.

- [x] **P22.1** The server: a token read takes the account's lock only to renew it
  (`backend/lib/refresh-lock.js`), `/oauth/session` reads its parts together and
  says `pds`, preflights are kept two hours, and a push that changes nothing the
  backend runs isn't built. `check-refresh-lock`, `check-session`,
  `check-skip-build`.
- [x] **P22.2** The build and the launch: the commit and build time in `index.html`
  alone, the entry always `/app.js`, internal exports keeping their names, a
  missing `/assets/` file a 404, PostgREST's client alone for the index, the other
  screens loaded after the first. `check-build`, `check-shell`.
- [x] **P22.3** How the account is read: your own public records straight from your
  host (`services/ownRepo.js`), long lists in ranges, a space in one listing, one
  whole read a launch, and a load that brings nothing new changing nothing
  (`utils/keepHeld.js`). `check-sync`.
- [x] **P22.4** The device's snapshot in IndexedDB rows (`state/deviceCopy.js`), an op
  leaving the outbox only once the snapshot holds it, and sending again by itself.
  The old one stopped being saved past about 5 MB, and a tap on the out-of-date
  screen it painted could write over a day's figure. `check-sync`,
  `check-account-deletion`.
- [x] **P22.5** What a redraw works out: formatters kept, history rows put into words
  only when drawn, streaks and periods once a record, a clock's second redrawing
  its own figure (`useLiveSeconds`), no page-wide `:has()`, `useOnline()`.
  `check-selectors`, `check-tracker-models`, `check-checkin`, `check-goal-pace`.
- [ ] **P22.6** Look at it where it runs: `docs/performance.md`, "After a deploy of
  this work". An iPhone with the app installed, Safari, and an account with a real
  host (the owner's).
- [ ] **P22.7** What is left, in `docs/performance.md`'s order: an entry of its own for
  visitors (built and tried, not in: why is there), then the small ones. The iPhone app's launch is built and waits for a Mac
  (`docs/ios/README.md`, what to do first on a Mac, 10 and 11).
  The database items there need the owner's word first.
- [x] **P22.8** The launch: the app opens on the saved session and sends nothing with
  the token until the session check has answered, the look for a new build starts in
  the page's head, and its last wait is 100 ms (data-map §1.1 and §5.5).
  `check-shell`, `check-services`.
- [x] **P22.9** The service worker: one file, an update's files six at a time, and the
  public pictures this device has shown kept for 30 days (`public/sw-install.js`,
  `public/sw-pictures.js`). `check-build`, `check-account-deletion`.
- [x] **P22.10** Books and films: a save shows what the host took and counts only the
  days it changed, an edit is refused over what the other app changed meanwhile,
  covers and faces at the size they are drawn (`utils/bskyPictures.js`,
  `ui/usePicture.js`). `check-library`, `check-sync`.
- [x] **P22.11** In the background: a connected tracker's source read once, and not at
  all when its proofs haven't moved (`state/countedSources.js`), groups' members read
  only when shown, a space read from 28 places at once and 6 at any one host.
  `check-connection`, `check-sync`, `check-groups`.
- [x] **P22.12** A shared link opened by a stranger: its first reads from the address
  before the app's code is here (`app/earlyReads.js`), side by side, a person's host
  and profile remembered for five minutes, `/s` kept at the edge for a day.
  `check-page-reads`, `check-build`.
- [x] **P22.13** What a page shows of other people: a feed page's rows beside who blocked
  you, kept two minutes (`utils/blockMemory.js`) and failing closed, only the columns a
  card draws; Home's friends at once; a profile a part at a time; someone else's entries
  in ranges, kept for their next tracker (`services/theirEntries.js`); groups asked for
  once. Nobody the index names is drawn before the block read has answered.
  `check-services`, `check-bsky-graph`, `check-atgroups`, `check-friends`.
- [x] **P22.14** The feel of it: a deleted tracker's entries and an import's days go
  together (`state/outboxBatch.js`), each record's turn taken first; pictures go up as
  they are; the import sheet, custom boards, the emoji sheet and long shelves draw only
  what changed or is in reach (`hooks/useSteps.js`, `hooks/useChartModels.js`); Back
  from a book's or film's form keeps the search. `check-sync`, `check-services`,
  `check-library`, `check-sharing`.
- [x] **P22.15** A deployment carries the files of up to two days' builds, so a page
  opened before it still finds the screens it hasn't loaded (`scripts/keep-files.mjs`);
  and a file's name says what is in it, so no device keeps an old one under a name that
  is still in use (`vite.config.js#namesHold`). `check-build`.
- [x] **P22.16** The iPhone app's launch, what it reads and what Apple Health starts it
  for, as `docs/performance.md` says under "The iPhone app" (iOS spec 00's C-330 to
  C-333). Tested on Linux; the app itself is still to be built and seen on a Mac.
- [x] **P22.18** The app's first file without Home's, a profile's and a tracker page's
  models, the legal pages’ words and a deletion’s run: 493 KB compressed to 447
  (`utils/homeWords.js`, `profileTabs.js`, `whyMissing.js`, `constants/legalFacts.js`,
  `services/accountDeletionRunner.js`; `MonthSection.jsx` out of `TrackerBody.jsx`, so
  someone else's tracker doesn't bring your own page's code). `check-terms`.

## Phase 23 · Group names under our domain (D-48)

- [x] **P23.1** The rules (`group-host/names.cjs`, copied to
  `backend/lib/group-names.js`), the gate in front of the group host
  (`group-host/gate.cjs`, its container, the Caddyfile's and the console's way to
  it, five new groups a day for one person), the backend's refusals
  (`InvalidHandle`, `NameNotAllowed`), New group's words and focus on the web and in
  iOS. `check-group-names`, `check-atgroups`, the backend's `check-groups`.
- [x] **P23.2** The gate on the droplet, and the three questions that show it works:
  `group-host/README.md`, "Putting the gate in" (by the owner, 2027-01-02; no session
  can reach the droplet).
- [ ] **P23.3** Report on a group's page, so that what gets past the lists is heard
  of (`docs/GROUPS.md`, "Left out"). Not asked for yet.
## Phase 24 · Search and commands, and the keys (D-49)

Spec §6 "Search and commands", §8 "Keys", §10.53; architecture rule 20.

- [x] **P24.1** The models, pure: `utils/palette.js` (what is listed, before a
  search and for one; how a search ranks; people only when asked; the words)
  and `utils/shortcuts.js` (every key and its words, the one list the
  bindings, the hints and the sheet read). `check-palette`.
- [x] **P24.2** The key layer (`app/keyboard.js`): a chord (`Mod+k`: ⌘ on
  Apple's, Ctrl elsewhere; from a text field and with single keys off, never
  over a sheet) and a sequence (`G` then a letter, within 1.5 s). The shell's
  keys: `Mod+k`, `/`, `N`, `L`, `?`, `G` then a letter; a tracker's page:
  `L`, `E`, `H`. `check-shell`.
- [x] **P24.3** The sheets: Search and commands (`screens/palette/Palette.jsx`
  over `hooks/usePalette.js`, run by `app/commands.js`) and Keyboard
  shortcuts (`ShortcutsSheet.jsx`), both app overlays; New area and New board
  as app overlays too; New tracker taking `?kind=` for every kind.
- [x] **P24.4** The ways in: the sidebar's Search (`ui/shell/Sidebar`'s
  `search`), Settings' Keyboard shortcuts row ("See every shortcut"), and a
  scrolling sheet body as a Tab stop (`ui/Sheet`).
- [ ] **P24.5** A way in on a phone (spec §10.53): where its button goes is
  the owner's to say. Also theirs: D-49's numbered defaults (the name, the
  keys, what is listed first, that nothing destructive is a command).
- [ ] **P24.6** The iOS app (iOS spec 00, I-147): nothing, or the system's
  `⌘` shortcuts for an iPad with a keyboard, or a palette of its own.
- [ ] **P24.7** Look at it where it runs: a Mac (the `⌘` path is asserted,
  not seen), Safari and Firefox, and a screen reader on the combobox.
- [ ] **P24.8** Later, if wanted: recents, entries and journal text in the
  search, `J` and `K` through lists.

## Phase 25 · What else the private space keeps (D-50)

- [x] **P25.1** The words under a check-in's times, in both apps and the policy.
- [x] **P25.2** Set times and the settings nobody else needs in
  `app.ethogram.privateSettings` (`utils/privateSettings.js`), with the public
  record's `inPrivateSpace`. `check-private-space`, `check-sync`.
- [x] **P25.3** Private check-ins (`utils/privateCheckins.js`), first run's too, and
  their reminders (`backend/lib/push.js`). `check-private-space`,
  `check-checkin-setup`, backend `check-push`.
- [x] **P25.4** The running clock and boards of private trackers.
  `check-private-space`.
- [x] **P25.5** Photos on private entries: `GET /spaces/blob`
  (`backend/lib/space-blob.js`), `services/privatePhotos.js`. Backend `check-spaces`.
- [x] **P25.6** The Swift core knows the new collections; the app holds back where the
  settings are kept privately.
- [x] **P25.7** Publish the lexicons. `.github/workflows/lexicons.yml` does it from
  `main` since 2027-01-01 (`docs/SETUP.md` §7): its first run wrote 14, and all 29
  live schemas match `lexicons/`.
- [ ] **P25.8** Look at it on a real account: that a token refresh brings the new
  collections, a settings move, a private check-in on two devices, its reminder, a
  photo (the owner's).
- [ ] **P25.9** The iOS app: read and write all of it (iOS spec 00, I-148).

## Phase 26 · Trends and Insights (D-51)

No artboard: a mock-up of seven boards the owner picked from (spec §6 "Trends
and Insights", §10.55). Everything is derived on the device and nothing is
stored; nothing server side changed.

- [x] **P26.1** The models and the charts. `utils/trend.js` (what a trend
  counts, a day's figure, the ranges, the chart's buckets and axis, the goal
  line, the weekdays, the shaded month), and six primitives under
  `ui/charts/`: `SeriesChart`, `MonthHeat`, `WeekdayBars`, `SparkPair`,
  `WeekGrid`, `LinesChart`, with the motion tokens `--dur-chart` and
  `--chart-stagger` (still under reduced motion). The gallery's `25-Trends`
  draws them from the real models. `check-insights`, `check-tokens`,
  `check-controls`.
- [x] **P26.2** A tracker's page: Trends under the head and the metric tiles
  (`screens/tracker/Trends.jsx`), the month shaded by amount
  (`TrackerBody.jsx#MonthSection`), By day of the week and Keep on a board
  (`KeepOnBoard.jsx`, the one write). Someone else's
  tracker and the signed-out page have the same three from public values
  (`RemoteTracker.jsx`, which now reads the entries of any tracker with days
  to chart). A trend over a private column waits for the private parts.
- [x] **P26.3** Insights, Trackers' third view (`screens/trackers/Insights.jsx`
  over `utils/insights.js`; `app/nav.js#INSIGHTS_PATH`, `insightsPath`): the
  switch List · Board · Insights, `/insights` redirecting there, the boot
  screen's shape, Home's This week card and an area's More leading to it.
  Three figures, What changed and Your week; Seen together was built with
  them and taken out (P26.8). `check-shell`.
- [x] **P26.4** A challenge's How it’s going (`screens/challenge/HowItsGoing.jsx`
  over `utils/challengeLines.js`, `hooks/useChallengeLines.js`,
  `challengeService.loadChallengeDays`): the lines against the pace, each
  standings row's note (`ui/Standings`' `note`, `groups.js#boardRows`), and
  a private group's Together. `check-groups`.
- [x] **P26.5** The audit and the docs: `scripts/check-insights.mjs` (132
  checks, worked by hand, in three locales), axe and the focus walk on the
  three screens, both themes and sizes read against the mock-up, what the
  audit mended (the session log), D-51, the spec, the data map and iOS spec
  00's I-149.
- [ ] **P26.6** The iOS app (iOS spec 00, I-149): the three models to
  TrackerKit with fixtures from an exporter, the charts in Swift Charts, a
  third segment in Trackers' switch. Needs a Mac.
- [ ] **P26.7** Look at it over real data: a public challenge's lines over
  what the consumer indexed (`loadChallengeDays` has only met the harness's
  fake), Insights on an account with a year of logs, and the owner's read of
  the words.
- [x] **P26.9** Insights in Search and commands (the owner, 2027-01-01,
  once both had merged): a Go to row, "Insights", found by a search for its
  name or for trends, charts, stats or analytics, with the mark an area's
  See insights wears; no key and not in the list before a search, as
  Trackers as a list and Areas (`utils/palette.js`' `PLACES`,
  `nav.js#PLACE_PATHS.insights`). `check-palette`.
- [ ] **P26.8** Seen together, when the owner asks for it again (D-51's
  decision 5: out "for now", 2027-01-01). It was whole and checked in the
  commit before the one that removed it, so bringing it back is reverting
  that one commit (the log names it: "Seen together taken out of
  Insights"): `utils/insights.js#seenTogether` and `togetherDefaults`, the
  card and its two Selects in `Insights.jsx`, `?a=` and `?b=` on
  `insightsPath`, a tracker's Compare in Insights, six checks in
  `check-insights` and one in `check-shell`. What it left open then: it
  compared days with no lag (last night's sleep against today's mood), and
  said how sure it was only by asking for 5 days a side.

## Phase 27 · Counting visits (D-52)

No artboard and no screen: nothing is drawn. Web only.

- [x] **P27.1** Vercel Web Analytics, on for the `habit-tracker` project.
  `app/visits.js` asks for the package and Vercel's script once the page has
  loaded, only at the app's own address; `utils/visits.js` is what a visit
  says of an address (the route it matched, no query), and the filter every
  event passes; `index.html` and the share page name only the site as the
  referrer. The privacy policy's short version and its Vercel line say what
  is counted. `check-visits`.
- [ ] **P27.2** See it count on the deployed app: a visit shows in Vercel's
  dashboard under its pattern, and nothing of an address is in what the
  browser sends (the Network tab's `view` request). Seen already, on
  2027-01-01: the deployed site answers `/_vercel/insights/script.js` with the
  script, not with the app's page, which `vercel.json`'s last rewrite gives
  any other address. Vercel's script does nothing in an automated browser, so
  this takes a person's.
## Phase 28 · Trackers grouped by area (D-53)

No new artboard: D4, D5 and DD3 draw the list and the board by check-in,
which is now the other choice (spec §10.58). One default changed; nothing is stored and nothing server
side changed.

- [x] **P28.1** The web. `utils/boardGroups.js` says which grouping an address
  names (`DEFAULT_GROUP`, `groupFrom`, `groupQuery`, `GROUP_CHOICES`): by area
  unless it says `?group=checkin`, so `/trackers`, `/trackers/board` and the
  older `?group=folder` (`AREAS_PATH` still writes it) are all by area, and a
  value nobody wrote is too. `useTrackersView` reads and writes the address
  through it, the switch carries the choice between the list and the board,
  and Group by lists Area first. `check-trackers`, `check-shell`; the
  harness's `--all` shoots both groupings of both views
  (`check-preview-social`).
- [x] **P28.2** iOS, written on Linux (iOS spec 00, C-320; 12 §1.3).
  `TrackersViewState.Grouping` starts by area (`start`, `init(address:)`,
  `query`, `choices` and the select's words, held to the web's by
  `Fixtures/trackers-grouping.json`, which the exporter writes from
  `boardGroups.js`), `DeepLink` reads an address through it and
  `GroupSelect` lists Area first. A scene still keeps the grouping it last
  showed. The package's tests ran; the app, `TrackerTests` and
  `TrackerUITests` were only parsed.
- [ ] **P28.3** On a Mac: build the app and run `TrackerTests` and
  `TrackerUITests` (`TrackersTests`, `TrackerPageTests` and `ShellTests`
  were changed blind: the ones written against the check-in grouping now
  open `?group=checkin`, and `testAreas` opens a plain `/trackers`), then
  shoot the list and the board in both groupings. The UI tests' reference
  shots of a plain `/trackers` will differ, as meant.
- [x] **P28.4** "Not in a check-in" alone has no heading (the owner, from
  the board by check-in with every tracker under it: "I don't even know if
  we need a header for not in a check-in"; spec §10.68).
  `boardGroups.js#checkinGroups` titles the trackers no check-in asks only
  under another group, so check-ins that ask no live tracker leave one
  group with no heading, on the list and the board, as no check-ins did.
  `check-trackers`. iOS (C-323): `BoardGroups.checkinGroups`, with
  `BoardGroupsTests.theRestAloneIsUntitled`; the core's suite ran on Linux
  and no file of the app changed.

## Phase 29 · Bluesky follows from Friends, and a profile that isn't here yet (D-56)

The owner's ask of 2027-01-01; how it works is D-56's numbered decisions and
its defaults. Spec §6 "Friends", "Someone who isn't here yet", §10.63.

- [x] **P29.1** Friends. `utils/friendsBluesky.js` (`blueskyHere`: who of the
  people you follow on Bluesky is here and whom you don't follow here yet,
  out of the whole list; `blueskySuggestions`' `here`; the words),
  `hooks/useFriendsBluesky.js` over `useBskyGraph` (its `keep`), and
  `screens/friends/BlueskyCard.jsx`: the rail card with See all and Follow
  all, a phone's row, their sheet, and `BlueskyNone` in a Following feed
  with nobody in it. Follow all is `friends/followAll.js` → `setBskyGraph`
  (D-36's setting, your blocks as they were; no follow is written here or
  on Bluesky). `ui/AvatarStack` takes pictures (`srcs`).
  `friendsService.loadBskyFollows` went with the old card.
- [x] **P29.2** A profile that isn't here yet.
  `friendsService.loadAccountHere(did)` (its own host's `describeRepo`, no
  sign-in; true, false, or null for no answer), `useUserProfile`'s `here`
  and `hereAsked`, `friendsBluesky.js#notHere` and `notHereWords`, and
  `screens/profile/Profile.jsx`: the head without level, streak or counts,
  one state with Invite them in place of the tabs, and the tabs holding
  their loading shapes up to 2.5 s for the host's word.
- [x] **P29.3** The checks, the harness and the docs. `check-friends` (the
  model, the words, Follow all writing no follow), `check-services`
  (`loadAccountHere`), `check-preview-social` (Greta, the `no-follows`
  variant). The harness: Greta Lindqvist, on Bluesky and not here
  (`person:Greta`), and `--variant no-follows`. Shot in both themes and
  sizes, with `--axe`: the card, the row, the sheet, Follow all pressed,
  the empty feed's line and its switch, the profile signed in and out;
  `--social --variant bluesky` for the counts (You reads 5 following: three
  here, two from Bluesky, and not the one who isn't here).
- [ ] **P29.4** The iOS app (iOS spec 00, I-157): its card is still the
  earlier one (`FriendsBluesky.swift`, the newest 200 follows, a public
  tracker needed), with no row on a phone, no Follow all, and three empty
  tabs on a profile that isn't here.
- [ ] **P29.5** Look at it over real data: a real account's Bluesky follows
  on Friends (how many are here, how long the whole list takes on a phone),
  Follow all and its undoing, and `describeRepo` asked of real hosts,
  Bluesky's and others', for an account that is here and one that isn't.

## Phase 31 · Challenges count more, with the trackers you have (D-57)

No artboard (spec §10.64).

- [x] **P31.1** Every kind but a game in Start something together
  (`utils/groups.js#SCRATCH_KINDS`, `utils/challengeMake.js`), set up with New
  tracker's editors; Counts for a form or a workout; `#template.connection` in
  the challenge lexicon, so a joiner's new tracker fills itself in.
- [x] **P31.2** Count it with: `groups.js#countModel` as you start one,
  `joinModel` as you join, and Count it with another tracker in a challenge's
  More; your public trackers in a group, its board reading them
  (`services/memberTrackers.js`).
- [x] **P31.3** `sql/036`: the public board scores averages, rows, columns and
  steps, held to the app's rules by `check-challenge-board`.
- [x] **P31.4** `sql/036` applied to production, 2027-01-01, at the owner's word
  (`docs/SETUP.md`'s status). There was no public challenge there to look at.
- [ ] **P31.5** See it with two real accounts: a Books challenge one starts and
  the other joins with a new tracker, a public challenge on a workout and its
  standings, and a private group where a member counts with a public one.
- [ ] **P31.6** The iOS app (I-158). Games, if the owner wants them (a lexicon
  change).

## Phase 30 · Full access without paying (D-55)

No artboard (spec §10.62).

- [x] **P30.1** The database and the server. `sql/037_full_access.sql` (the
  `grant` provider, `trackerapp_anisota_members`, the public view again with
  both in it, `trackerapp_set_access`, Delete account), `backend/lib/access.js`,
  `GET`/`POST /admin/access`, and the status, the support line and the
  limits reading both. `check-access` (run against the real SQL).
- [x] **P30.2** The web. `/settings/access` (`screens/settings/Access.jsx`,
  `hooks/useFullAccess.js`, `services/accessService.js`,
  `utils/fullAccess.js`), its row in Settings for an admin, and what the
  Support sheet, its row, the limits and your own badge say to someone who
  doesn't pay. The privacy policy. `check-full-access`; the harness's
  `--access` and three more `--stripe` modes.
- [x] **P30.3** iOS, written on Linux: the Support sheet says how they came by
  it instead of "You support the app on the web" (iOS spec 00, C-322).
- [x] **P30.4** `sql/037` applied and the first admin made, 2027-01-01, at the
  owner's word (`docs/SETUP.md`).
- [ ] **P30.6** The owner: look at the page signed in, and at the limits and the
  badge of someone who is an Anisota member.
- [ ] **P30.5** The page that keeps the list, in the iOS app (I-156), if it is
  wanted there.

## Phase 32 · How a tile is drawn (D-58)

No artboard: built from D5's and DD3's tiles (spec §10.65). One optional field
on the six tracker lexicons; nothing server side.

- [x] **P32.1** A goal longer than a week starts as its progress.
  `boardTiles.js#outlastsWeek` says which goals, `goalTile` is the tile: the
  goal engine's figures in the words of a tracker's page, held to its head by
  the check. New tracker's preview draws it too (`create/Preview.jsx#firstTile`).
- [x] **P32.2** Edit on the board. `utils/tileViews.js` has every picture and
  which are offered, `trackers/TileSheet.jsx` the sheet, `shared/TilePicture.jsx`
  the drawing, `trackerStore.js#setTileView` the write; `ui/Tile` gains
  `badge`. `check-tile-views` (new), `check-tracker-models` (the write, a copy),
  `validate-lexicons` (the field's parity); the harness's `--variant tiles`.
- [ ] **P32.3** iOS: the better start first, which needs no field, then the
  pick (iOS spec 00, I-159).

## Phase 33 · A friend's card is one sitting (D-59)

No artboard changed: D11 and DD5 draw one check-in's card, which is as it was.
Nothing is stored and nothing server side changed.

- [x] **P33.1** The web and the MCP server. `utils/friendsFeed.js`:
  `SESSION_GAP_MIN` 15, measured from a card's earliest entry; `foldRepeats`;
  `cardWords`' line for each log. `trackerStore#clearDay` deletes every record
  of the day and says which, so Undo restores each (`entryActions.js`), and
  takes `{ own: true }` for a check-in's Undo (`useCheckinFlow.js`). The MCP
  server's `clear_day` does the same. `check-friends`, `check-sync`,
  `check-tracker-models`, `check-you`; `--variant sittings`.
- [x] **P33.2** iOS's core, written and tested on Linux (`FriendsFeed`,
  `ActivityPage`, `EntryActions`, `CheckinFlowEngine`, the store's `clearDay`;
  iOS spec 00's front matter). No view changed: a card's lines were text
  already.
- [ ] **P33.3** On a Mac: build the app, and look at Friends and a profile
  with two sessions of one timer in a sitting, and at a friend's counted songs
  (P33.4).
- [x] **P33.4** Owner feedback, with two phone shots of Friends: some cards had
  no time, and the order looked wrong. An automatic figure is when it was
  counted, in its words and its place (`utils/dates.js#countedAt`, `dayEnd`;
  `friendsFeed.js#itemTime`, `clusterItems`, `firstLead`; `homeModel.js`'
  Friends today), on a card of its own; spec §10.75. And one of them is
  singular wherever it is someone else's ("1 post", `connection.js#unitFor` over
  `figureHelpers.js#itemTracker`), every unit the app writes among them
  (`check-connection`). In the iOS app's core too (`Dates`,
  `FriendsFeed`, `HomeModel`, `FeedItem`, `FriendsProfile`), tested on Linux.
  `check-friends`, `check-home`.

## Phase 34 · The ideas (D-60)

First run's chips are D0a; the rest has no artboard (spec §6 "Ideas",
§10.70). Nothing server side changed.

- [x] **P34.1** The catalogue and a goal for the year.
  `constants/onboardingPresets.js` (159 presets, 23 groups, each group's
  `starter`), `utils/yearGoal.js` (the plan from today to 31 December, a
  figure's share of the year, `roundFigure`), `utils/presetGoal.js` (a
  preset's goal as the tracker holds it, in the maker's units, counting from
  the start where it reads another app), built in
  `trackerDraft.js#presetFields`; `utils/presetNotes.js` (a chip's second
  line); three more health words (`utils/healthData.js`). `check-presets`
  (new), `check-tracker-models`, `check-health-data`, `check-goal-pace`.
- [x] **P34.2** First run. The fifteen chips are catalogue presets
  (`utils/firstRunIdeas.js`' `presetId`), each with its second line
  (`ui/ChipToggle`'s `sub`); More ideas is the groups as chips
  (`onboarding/IdeasStep.jsx`); the last step says what each pick will be
  (`SetupStep.jsx` over `trackerForm.js#ideaLine`); a chip counts toward an
  area as its preset does (`areas.js#presetIdOfIdea`). `check-welcome`,
  `check-areas`, `check-controls`; shot in both themes and sizes with axe
  and a Tab walk.
- [x] **P34.3** New tracker and New area. The ideas of the kind picked under
  the kinds (`create/Steps.jsx` over `trackerForm.js#ideasForKind`,
  `kindIdeasTitle`, `IDEAS_SHOWN`, `moreIdeasWords`), the kinds' new
  examples, and an area template ticking its starter few
  (`constants/areaTemplates.js`, `areas.js#templateDraft`).
  `check-tracker-form`, `check-areas`.
- [x] **P34.4** iOS, written on Linux (iOS spec 00, C-324): the core ported
  (`YearGoal`, `PresetGoal`, `PresetNotes`, the catalogue, the kinds'
  ideas, the templates' starters) and held to the web by `ideas.json`, which
  the web's code writes; the screens (the chip's second line, More ideas,
  the last step's line, New tracker's ideas) only parsed. The app's two
  web-writes fixtures were pressed through the web's harness again.
- [ ] **P34.5** The owner: read the lists (which ideas, which groups, which
  figures) and D-60's open questions, and say what to change.
- [ ] **P34.6** On a Mac: build the iOS app and run `FirstRunViewModelTests`,
  `NewTrackerViewModelTests`, `ChoosingTests`, `SuggestionTests` and the
  first-run UI tests, then look at first run and New tracker in a simulator.
- [x] **P34.7** Personal care, a group of ideas someone asked for on the feedback board
  (2027-01-02): seven new ones and Floss (spec §10.70). Web only (iOS spec 00, I-190).
## Phase 35 · Feedback (D-61)

No artboard (spec §6 "Feedback", §10.71). No lexicon, SQL or consumer change:
the records are userinput.app's, and the only server change is the list of
scopes the backend declares.

- [x] **P35.1** The model, the service and the store. `constants/feedback.js`
  (the nine collections, the board's owner and fixed key, who writes what,
  the two public services), `utils/feedback.js` (pure: the records, the
  statuses, who moderates and what counts, the board's and a thread's views,
  the form's blockers, every word), `services/feedbackService.js` (the reads
  from the owner's, the moderators' and your own host, the link index and the
  record cache; the writes, over the network) and `state/feedbackStore.js`
  (in memory, one entry an account; votes shown at once and put back on a
  failure; a moderator's and the owner's writes refused for anyone else).
  Architecture rule 25.
- [x] **P35.2** The screens (`screens/feedback/`): the board at `/feedback`
  (Top, New, Yours; Kind and Show; the vote; a moderator's status select on
  each row with Undo), one piece of feedback at `/feedback/:did/:rkey` (its
  status, the vote, the replies, More), Send feedback and Edit feedback as
  an app overlay (`openFeedbackForm`), Set status and the owner's Moderators
  sheets, the Allow sheet before a first write. Settings' Feedback row,
  Search and commands' "Feedback" and "Send feedback".
- [x] **P35.3** Around it. `backend/lib/scopes.js`: `INTEGRATIONS.userinput`,
  the nine collections declared and asked for by step-up, never at sign-in
  (`check-oauth-scopes`). The privacy policy: a Feedback line, a sentence
  under access to other apps' data, Microcosm under the services relied on;
  `POLICY_DATE` and `TERMS_VERSION` as they were. Delete account's page says
  feedback stays (`accountDeletion.js#staysLines`, the contract's §3.3 and
  §13.1). `scripts/check-feedback.mjs` (the model, every record against the
  lexicons copied into `scripts/fixtures/userinput/`, the store over fake
  hosts) and the harness's `--feedback [mode]` (`scripts/preview/feedback.mjs`).
- [x] **P35.4** The owner's, before anyone can use it (`docs/FEEDBACK.md`;
  done 2027-01-01): (1) the backend deployed with #260, and its live client
  metadata declares the nine `repo:app.userinput.*` scopes; (2) the board
  made, by the owner at userinput.app rather than with Set up feedback, so
  its key is that record's (`FEEDBACK_SPACE_RKEY`, `3n63bh3nzgg2q`; the
  build before this looked at a key of its own and said "Feedback isn’t
  open yet"); (3) one moderator named there. The record has no tags, so the
  app offers its own three kinds.
- [ ] **P35.5** Seen whole against the real services: a piece of feedback
  sent, voted for and replied to from two accounts, a status set, the same
  board opened in userinput.app. So far only the reads have met them: the
  app's `readBoardPage`, `readCounts` and `readReplies` were run against the
  real Constellation and Slingshot over Anisota's public board (2027-01-01:
  a page of 40, their counts, a thread of 2, the next page), and both answer
  a browser at `https://ethogram.app`. No write, and no real host's step-up
  for these collections.
- [ ] **P35.6** iOS (iOS spec 00's I-161; default: not carried).
- [ ] **P35.7** Left out, each a decision first (D-61's 12): pictures on
  feedback, banning, what a duplicate is a duplicate of, a notification when
  your feedback gets a status or a reply (nothing of ours indexes these
  records), a way in from a phone's Home or You (the plus is one since P50.5).

## Phase 36 · What a friend logged, as a sheet (D-62)

No artboard draws it; it borrows Discover's sheet (spec §10.46). Nothing is
stored and nothing server side changed.

- [x] **P36.1** The sheet, `screens/friends/LoggedSheet.jsx`, opened by
  `FriendCard.jsx` from a chip, a note or a route (`ui/FeedCard`'s
  `items[].onClick`, `notes[].opens`, `mediaOpens`; `FeedLike`). What it says
  is `utils/friendsFeed.js#cardLog`; a feed item carries its tracker's public
  record (`trackerRecord`). Track this too and its line are shared with
  Discover's sheet (`TrackTooFoot.jsx`). `check-friends`.
- [ ] **P36.2** The owner's look at the defaults (D-62), and the sheet over a
  real friend's card.

## Phase 37 · You is your profile (D-63)

D15 is the artboard, pointed at yourself; D16's level card is its Badges tab.
Nothing is stored and nothing server side changed.

- [x] **P37.1** The web. `screens/you/You.jsx` over a profile's own pieces
  (`profile/ProfileHead.jsx`, `CheckinList.jsx`, `PublicTiles.jsx`, taken out of
  `Profile.jsx`, which draws as it did), `hooks/useYouFeed.js`,
  `friendsFeed.js#ownWindow`, `friendsProfile.js#ownPublicTrackers` and
  `notShownWords`, `nav.js#youPath`; `SettingsRows.jsx` is Settings' alone;
  the loading shapes. `check-friends`, `check-you`, `check-shell`,
  `check-terms`, `check-full-access`; the harness's `/profile?tab=…` rows.
- [ ] **P37.2** The iOS app (iOS spec 00, I-166): the owner's to say.
- [ ] **P37.3** Seen with a real account: the index's likes and replies on your
  own cards, and a check-in logged on another device.

## Phase 38 · Times of day (D-64)

No artboard: every one draws 24-hour times. One optional field on the
preferences and private settings lexicons; nothing server side.

- [x] **P38.1** The web. `utils/timeOfDay.js` (`clockTime`, `clockSpan`, the
  reader's format) is the one place a time is put into words, and the four
  earlier ones are gone (`hhmm` three times, `timeLabel`);
  `trackerStore.js#setTimeFormat`, `privateSettings.js#PRIVATE_KEYS`, the row
  and its sheet (`SettingsRows.jsx`, `youSettings.js#timeFormatOf`);
  `useReader()` names it for the memos that word a time. `check-time-format`
  (new; it also finds a time worded anywhere else in `src/`), `check-units`'s
  memo rule, `check-you`; the harness's `--time-format`.
- [ ] **P38.2** iOS: the same words and the row, or the system's own 12 or 24
  hours (iOS spec 00, I-163).

## Phase 39 · Friends opens on All (D-65)

No artboard: D11 opens on Following and draws the invite as a round glyph.
Nothing is stored that wasn't, and nothing server side changed.

- [x] **P39.1** The web. `hooks/useFriendsScope.js` (the view, kept on the
  device; when All stands in, judged once a visit) over
  `utils/friendsFeed.js#quietFollowing`, `newestTime`, `standInWords`;
  `useFriendsFeed.js` gives `newest` and `others`; `Friends.jsx` draws the line
  and the Invite button, one press over `share.js#shareInvite`, in place of the
  menu. `check-friends`; the harness's `--appview quiet`
  (`check-preview-social`).
- [ ] **P39.2** The iOS app (iOS spec 00, I-167): the owner's to say.
- [ ] **P39.3** The owner's look at the defaults (D-65), three days first, on
  a phone with the real index.

## Phase 40 · Moderators' controls (D-66)

`docs/MODERATION.md` §4 is the design; spec §6 "Moderators" the words.

- [x] **P40.1** The server. `sql/038_moderation_actions.sql`: the private
  table of what moderators did, the read rules of sixteen index tables made
  again to leave out hidden records, stopped accounts and what points at
  either (through three functions in `trackerapp_private`, never exposed),
  the feeds' views less the accounts kept off them, five new views, the
  challenge leaderboard closed to the app's key and read through its view,
  the probe `trackerapp_moderated`, the two functions that write (a limit
  never lowering a stop), and account deletion knowing the table (what still
  stands is kept). `backend/lib/moderators.js`, `api/moderation/review.js`,
  `capabilities.moderator` in `/oauth/session`, the email digest leaving out
  what was taken down (`lib/email-runs.js#moderatedFor`).
  `check-moderation-sql` (the real SQL in PGlite), `check-moderation`,
  `check-account-sql`, `check-account-delete`, `check-session`,
  `check-oauth-scopes`.
- [x] **P40.2** The web. `utils/moderator.js` (the model and every word),
  `services/moderationService.js`, `state/moderationStore.js`,
  `hooks/useModerator.js` and `useModerated.js`, the menus' items
  (`screens/moderation/items.jsx#moderatorItems`), the confirm
  (`ModerateSheet.jsx`, the `moderate` overlay), the taken-down states
  (`TakenDown.jsx`) on a profile, a tracker, a check-in and a challenge,
  `/settings/moderation` and its Settings row, the reads moved to the new
  views with a fallback (`services/views.js`), link previews asking the probe
  (`og/read.js#standing`), the two short addresses resolving a handle before
  they ask (`RecordRoute.jsx#ShortRecordRoute`), and the lists of challenges
  you joined asking too (`useTakenDown`). The harness's `--moderator` and
  `--moderated`.
  `check-moderation`, `check-link-previews`, `check-preview-social`,
  `check-shell`, `check-you`.
- [x] **P40.3** The iOS app: the same controls, model and words
  (`docs/ios/README.md`'s session log says what was run where).
- [x] **P40.4** Turn it on (`docs/SETUP.md` §9b), in this order: deploy this
  work, apply `sql/038`, keep `trackerapp_private` out of Exposed schemas, set
  `MODERATOR_DIDS`, Redeploy the backend. Done 2027-01-02.
- [ ] **P40.5** Not built: telling the person and an appeal; a note with an
  action; a count on the You tab or a push for a new report; a menu that
  scrolls within itself on a phone (spec §10.78); the Moderation page in
  Search and commands (D-49).
- [ ] **P40.6** See it on a real account (the owner's: it takes a moderator's
  sign-in): hide a check-in and see it leave All for another account; open its
  address signed out; paste a hidden tracker's link somewhere that previews;
  undo it.

## Phase 41 · Won by the longest streak, or by the weeks that count (D-67)

No artboard. One optional field on the challenge lexicon (`winBy`) and one
view made again; no table, no consumer or backend change.

- [x] **P41.1** The rules and the boards. `utils/challengeStreaks.js` (new,
  pure: runs, periods, the days that count) behind `challenge.js`, `groups.js`,
  `challengeView.js` and `challengeLines.js`; `sql/039_challenge_streaks.sql`,
  the same rules for the public board; the grid of weeks or months and the
  streak's lines (`HowItsGoing.jsx`, `WeekGrid`'s `corner`).
- [x] **P41.2** Starting and joining one: the two ways to win and their fields
  (`NewChallenge.jsx`, `groups.js#winPatch`, `datesNote`, `tooShort`), Another
  of your trackers (`challenge.js#dayTrackers`, `DayTrackers.jsx`), the
  owner's edit held to dates that can count.
- [x] **P41.3** Once it is over: who won (`groups.js#resultNotes`,
  `resultLine`) and Do it again (`AgainSheet.jsx`, `utils/challengeAgain.js`,
  `hooks/useStartGroups.js`). The harness's `--variant streaks`.
- [x] **P41.4** `sql/039` applied to production on 2027-01-02, just before the
  web app went out (`docs/SETUP.md` has what was checked there).
- [ ] **P41.5** iOS: the rules, the boards and the sheets (iOS spec 00, I-170).
- [ ] **P41.6** To ask for: one target a group reaches together (D-9), a day
  off that doesn't break a run, a notification when a challenge ends.

## Phase 42 · Updates, the news about the app (D-68)

No artboard (spec §6 "Updates", §10.80). No lexicon, SQL or consumer change:
the records are standard.site's, and the only server change is the list of
scopes the backend declares.

- [x] **P42.1** The records and the reads. `constants/news.js` (whose repo, the
  publication's fixed key, the limits), `utils/news.js` (which records are
  updates, the rows they make in Notifications), `utils/newsEdit.js` (the
  records, the form's rules, every word), `utils/markdown.js` (a small Markdown
  reader of our own: blocks as data, never HTML), `utils/graphemes.js` (taken out
  of `utils/feedback.js`), `services/newsService.js`, `state/newsStore.js` (the
  newest ten kept on the device) and `state/newsWriter.js`. Architecture rule
  27. `oauth-client-backend.js#agentFor`: an agent for another account signed in
  on this device.
- [x] **P42.2** The screens (`screens/news/`): the page, one update, writing and
  editing one, Set up updates, the Allow sheet and the switch to
  `@ethogram.app`. Notifications' row, Settings' row, the landing's foot,
  Search and commands.
- [x] **P42.3** Around it. Scopes (`INTEGRATIONS.standard`, by step-up, never at
  sign-in), link cards and tags for the page and each update, the address that
  vouches for the publication (`public/.well-known/`), a second rule in
  `vercel.json` for programs that aren't browsers, the privacy policy's line
  (`POLICY_DATE` and `TERMS_VERSION` as they were), `scripts/check-news.mjs`, the
  harness's `--news [mode]`.
- [ ] **P42.4** The owner's: deploy the backend and the web app, sign in as
  `@ethogram.app`, Set up updates, the first update (`docs/UPDATES.md`,
  "Setting it up").
- [ ] **P42.5** Seen for real: the two `curl`s in `docs/UPDATES.md`'s "Not seen
  yet", an update signed by each account, its row in someone else's
  Notifications, its card where a link is pasted, and the publication in an app
  that reads standard.site.
- [ ] **P42.6** iOS (iOS spec 00's I-171; default: not carried).
- [ ] **P42.7** To ask for, each a decision first: a push for those who turn it
  on, the newsletter sent from an update, a schedule, the Bluesky post named in
  the record so its replies can be shown.

## Phase 43 · Trackers that count records naming you (D-69)

No artboard. One optional field on `#connection` (`linkPath`, the number and
challenge lexicons); no table, no consumer or backend change.

- [x] **P43.1** The count. `utils/linkSources.js` (new, pure: the links we can
  name, a record's day from its key, what is never offered),
  `services/linkIndex.js` (new: every question to Constellation, the feedback
  board's too), `connectionService.js#listLinkedRecords`, `readSource` and
  `sourceMark`, `trackerStore.js#readFor`; `tid.js#tidMillis`. `check-links`
  (new), and four cases in `check-sync`.
- [x] **P43.2** The screens: From other people and See what else names you in From
  another app (`ConnectionFields.jsx`, `connectionForm.js`), the two ideas, New
  followers and Mentions (`onboardingPresets.js`), the privacy policy. The
  harness's fake index in every run, `--links`, `--variant followers`.
- [ ] **P43.3** iOS: counting them (iOS spec 00, I-172). Built so far: it never
  takes one for the owner's own records.
- [ ] **P43.4** The owner's look at the defaults (D-69), with a real account: a
  new follower counted, one who leaves, Bring in past history.
- [ ] **P43.5** To ask for: how many followers you have as a reading; more
  special trackers.

## Phase 44 · Groups we host (D-70)

No artboard. No lexicon, SQL or consumer change, and nothing kept anywhere.

- [x] **P44.1** The count, on the droplet. `group-host/census.sql` and
  `census.sh` with their timer, `gate.cjs`'s `GET /gate/census` behind
  `GROUP_HOST_CENSUS_KEY`, and the setup, upgrade, compose and Caddy files that
  carry it (`group-host/README.md`, "Counting the groups").
- [x] **P44.2** The server: `backend/lib/group-census.js`, `GET
  /api/admin/groups` for a moderator or an admin, `capabilities.hostsGroups`,
  and the host's public list where there is no count.
- [x] **P44.3** The web: `/settings/groups` (`screens/settings/HostedGroups.jsx`,
  `hooks/useHostedGroups.js`, `services/hostedGroupsService.js`,
  `utils/hostedGroups.js`), its row in Settings, the policy's line;
  `scripts/check-group-census.mjs` and the harness's `--hosted-groups`.
- [ ] **P44.4** The owner's: the gate and the count are on (2027-01-02;
  `docs/SETUP.md`'s status). Left: look at the page signed in.
- [ ] **P44.5** iOS: the page and its row (iOS spec 00, I-173).
- [ ] **P44.6** To ask for: taking a group down from the page, how the figures
  change over time, a group nobody has used in a while, the page in Search and
  commands (with P40.5's).

## Phase 45 · Admin, and how much the app is used (D-71)

No artboard (spec §6 "Admin", §10.83). No lexicon and no consumer change.

- [x] **P45.1** The counting. `sql/040_usage.sql`: `trackerapp_account_seen` (an
  account's first and last day) and `trackerapp_usage_opened` (a number for each
  day, week and month), both private; `trackerapp_seen`, which counts an open once
  a day; `trackerapp_usage`, every figure the page shows in one answer; and the two
  deletion functions again. `backend/lib/usage.js`: the open is counted beside
  `/oauth/session`'s other reads, never in a launch's way. `GET /api/admin/usage`,
  an admin's alone. `backend/scripts/check-usage.mjs` runs the SQL for real.
- [x] **P45.2** The page. Settings' Moderation, Groups we host and People with full
  access rows are one, Admin, and their pages go back to it (`nav.js#YOU_PARENTS`);
  `screens/settings/Admin.jsx` and `Usage.jsx` over `utils/usage.js` (every word
  and figure), `services/usageService.js` and `hooks/useUsage.js`. A measure's
  chart is a tracker's Trends section, with its model. `scripts/check-usage.mjs`,
  the harness's `--usage <mode>`.
- [x] **P45.3** The privacy policy says what is kept for it and how long
  (`POLICY_DATE` January 4, 2027; `TERMS_VERSION` as it was).
- [x] **P45.4** `sql/040` applied and the days set to Eastern time, at the owner's
  word (2027-01-02, `docs/SETUP.md`'s status). Left: the owner's look at the page
  signed in.
- [ ] **P45.5** To ask for: by kind of tracker, by app, who came back, who joined;
  the iOS app (iOS spec 00's I-174).

## Phase 46 · Which Bluesky app things open in (D-72)

No artboard (spec §6 "Which Bluesky app", §10.84). One lexicon field; no SQL,
consumer or backend change.

- [x] **P46.1** The list and the opener: `constants/bskyApps.js` (ours to curate),
  `utils/bskyApps.js` (the pick and every word), `utils/bskyLinks.js` and
  `screens/bluesky/marks.js` (the only files that load `@aturi.to/waypoints`),
  `screens/bluesky/AppSheet.jsx`, `app/bluesky.js#openOnBluesky`; a profile's
  More, View on a post, and the composer's Open in another app;
  `scripts/check-bsky-apps.mjs`.
- [x] **P46.2** The setting: `bskyApp` on the preferences and the private settings,
  `trackerStore.setBskyApp`, the Bluesky app row; the privacy policy's line; the
  iOS model reads and keeps the field.
- [ ] **P46.3** The owner's: open a profile, a post and a draft in each of the
  seven, and say which stay on the list and in which order.
- [ ] **P46.4** iOS: the list, the setting and the three places (iOS spec 00,
  I-175).

## Phase 47 · Who may start a group on our own host (D-73)

No artboard. One private table, one column and one function; no lexicon and no
consumer change.

- [x] **P47.1** The rule, on the server: `sql/041_group_starts.sql` (who started
  which group, the day each log first came, `trackerapp_group_room`),
  `backend/lib/group-room.js`, `/groups/room`, `/groups/gate`, and `/groups/rpc`
  asking before it starts one.
- [x] **P47.2** The gate asks it (`group-host/gate.cjs`) before all five ways a
  group gets onto the host, once the host has said who is calling, and tells the
  server whose each new one is.
- [x] **P47.3** New group says how far along you are (`utils/groupRoom.js`,
  `screens/groups/NoGroupRoom.jsx`), the Support sheet's point, the harness's
  `--group-room`.
- [x] **P47.4** Turning it on (`docs/SETUP.md`'s status): `sql/041` applied,
  `GROUP_GATE_SECRET` on the backend, #284 merged, and the gate on the droplet with
  the same secret, all 2027-01-02.
- [ ] **P47.5** iOS: New group and the Support sheet (iOS spec 00, I-176).
- [ ] **P47.6** See it with a real account: a start refused in the app and in the
  host's console, and one made.

## Phase 48 · So many times a month (D-74)

No artboard (spec §10.86). Nothing stored and nothing server side.

- [x] **P48.1** The web: `utils/timesGoal.js` (where the period stands, and every
  word), asked by the tile (`boardTiles.js`, its Progress in `tileViews.js`), the
  page's head (`trackerPage.js#heroModel`, `ui/SolidHero`'s `slots`), the rows, Home
  and the check-in's card; `check-tile-views`; the harness's `--variant times`.
- [ ] **P48.2** iOS: the same on the board, the page, the rows and the widgets (iOS
  spec 00, I-177).
- [ ] **P48.3** To ask for: a count or an amount to keep so many weeks or months, and
  what others see of such a tracker on a profile and a link card.

## Phase 50 · A plus in the middle of the tab bar (D-76)

No artboard: the owner picked from drawings. Nothing server side, no lexicon.

- [x] **P50.1** The web: the bar's `action` (`ui/shell/TabBar`), the sheet
  (`screens/add/AddSheet.jsx`, `logNow.js`) over `utils/addSheet.js` (pure:
  the tiles, what a press does, the order, the words, what Undo writes),
  `openAddSheet` in `app/overlays.js`, the boot chrome's quiet plus, and the
  phone's headers without + Log and + New. `check-add-sheet` (new),
  `check-shell`.
- [x] **P50.2** iOS, written on Linux (iOS spec 00, C-335; 11 §2.20): the
  core (`Util/Trackers/AddSheet.swift`, `Store/TrackerStore+AddSheet.swift`)
  held to the web's file by `Fixtures/add-sheet.json`, and the app
  (`PlaceTabs`, `TabPressGuard`, `Screens/Add/AddSheetView.swift`).
- [ ] **P50.3** iOS, on a Mac: build it, run its tests, and look at the plus
  in the system's bar in light, dark and at the largest text sizes.
- [ ] **P50.4** The owner's look at the defaults (D-76), the order and the
  seven tiles first, on a phone.
- [x] **P50.5** Send feedback among what the plus can start, and "See what
  others sent" in the form, which leads to the board and keeps what was typed
  (the owner, on the feedback board; spec §10.101; web, iOS spec 00's I-191).
  What can be started is a word a button, Tracker across the row and the rest
  in one under it (the owner, of the first drawing).
  `check-add-sheet`, `check-feedback`.

## Phase 51 · The emoji and colour follow the name (D-77)

No artboard (spec §6 "Emoji and colour", §10.89). No lexicon or server change: what
is written is the `icon` and `color` there always were.

- [x] **P51.1** What a name means. `constants/trackerWords.js` (our word list, and
  the colours set by hand), `constants/emojiColours.js` (a colour for every
  emoji, written by `scripts/build-emoji-colours.mjs` from the emoji's own
  picture) and `utils/trackerMark.js` (pure: reading a name, whose pick wins);
  `scripts/check-tracker-mark.mjs`.
- [x] **P51.2** New tracker: `hooks/useCreateTracker.js` wears the mark and keeps
  what is picked by hand (`pickMark`), `hooks/useSettled.js` waits for the typing,
  `ui/Emoji`'s `changes` crossfades one into the next, and the step never asks.
  The emoji sheet takes one press.
- [x] **P51.3** First run's typed ideas by the same rules (`firstRun.js#ideaMark`),
  with a colour. The same in the iOS app's core (`TrackerMark`, held to the web's
  by `Fixtures/tracker-marks.json`).
- [ ] **P51.4** iOS: New tracker and the one-press sheet (iOS spec 00, I-179).
- [ ] **P51.5** To ask for: word lists in other languages; picking a colour your
  other trackers don't wear.

## Phase 52 · Inviting friends (D-78)

No artboard. No lexicon or consumer change: who invited whom is the
`…referral` record there has been since `sql/018`.

- [x] **P52.1** The server: `sql/042_invite_rewards.sql` (who counts, kept once
  they do; the months as a row of the supporter entitlements, provider
  `invites`; what deleting your data does to both), `backend/lib/invites.js`
  (the steps and the days), the supporter status's `invites`, and
  `check-invites` in the backend's checks.
- [x] **P52.2** Links and cards: `/invite/<handle>[/challenge/…|/group/…]`
  (`utils/inviteLink.js`), a card for each (`docs/OG.md`, "Invites"), and the
  address remembered on the device until it is answered.
- [x] **P52.3** Inviting: the sheet (`screens/invite/InviteSheet.jsx`,
  `app/overlays.js#openInvite`), the card on Friends and You, the sidebar's
  link, Share on a challenge, a group's Invite, after making a challenge, the
  check-in's summary, the Support sheet and the invites page; the words in
  `utils/invites.js` and `utils/inviteTargets.js`.
- [x] **P52.4** Being invited: who it was, on the public pages, the landing and
  the sign-in; first run's first question; the one later asking
  (`app/effects/InviterPrompt.jsx`).
- [ ] **P52.5** Look at Invite friends signed in, and open a real invite link
  signed out (`sql/042` applied 2027-01-02, with the owner's OK).
- [ ] **P52.6** Look at it after a month: how many links are opened, how many
  say who invited them, how many count. The index has the last two.
- [ ] **P52.7** iOS: the sheet, the card, the question, the words for support
  earned this way (iOS spec 00, I-180).
- [ ] **P52.8** To ask for: telling a friend's inviter as a notification when
  they count; an invite to a tracker ("track this with me"); a leaderboard of
  who brought whom (`loadReferralLeaderboard` has no screen).

## Phase 53 · Which publications count (D-79)

No artboard (spec §6 "Which publications", §10.91). One lexicon field
(`orEquals`); no SQL, consumer or backend change.

- [x] **P53.1** The count: a condition with more than one value
  (`connection.js#valuesOf`, `cleanConnection`), which sources can be split and
  the pick as a condition (`utils/publications.js`, new, pure), its place in the
  form's model (`connectionForm.js#pickPublications`), copies and challenges that
  leave it behind; `COUNTED_AS` is 2. `check-connection`, and two cases in
  `check-sync`.
- [x] **P53.2** The screens: Which publications in From another app
  (`ConnectionFields.jsx`, `hooks/usePublications.js`), Only in on a connected
  tracker's settings; the privacy policy's line; the harness's `--variant
  publications`.
- [x] **P53.3** The iOS app's core counts by it and says it (iOS spec 00, C-339).
- [ ] **P53.4** The owner's: pick one of your own publications on Articles
  published, save, and Bring in past history again for the days before.
- [ ] **P53.5** iOS: the picker (iOS spec 00, I-182).
- [ ] **P53.6** To ask for: several values for any condition; the publication named
  on the tracker's page; a tracker for each publication in one press.

## Phase 54 · Trackers dragged into your own order (D-80)

No artboard (spec §10.92). One lexicon field, `position`, on the six trackers;
nothing on the server.

- [x] **P54.1** The order. `utils/trackerOrder.js` (pure: what a move writes),
  `trackerStore.js#arrangeTrackers` for the trackers in no group, and
  `screens/trackers/moveTile.js`, which writes a move where its group keeps its
  order; the board and the list draw it (`boardGroups.js`).
- [x] **P54.2** The drag. `hooks/useTileDrag.js` over `utils/tileDrag.js` (pure:
  where a tile would land), Move earlier and Move later in the tile's sheet, the
  words "displayed", and the harness's `--drag`. `scripts/check-tile-order.mjs`.
- [ ] **P54.3** iOS: reading `position`, and the drag (iOS spec 00, I-181).
- [ ] **P54.4** Owner: try it on your phone.

## Phase 55 · Community challenges (D-81)

No artboard. No consumer or backend change: a community challenge is a public one
in the app's own account, read straight from its host, and its board is any public
challenge's. The target reached together is one optional field on the challenge
lexicon (`sharedTarget`) and one function in the database (`sql/043`).

- [x] **P55.1** The page, the section on Groups and challenges, Friends' featured
  card and strip, a challenge's own line, the line in Notifications, and the
  page's address, its card and its place in Search and commands
  (`constants/community.js`, `utils/community.js`, `utils/communityView.js`,
  `services/communityService.js`, `state/communityStore.js`,
  `hooks/useCommunity.js`, `screens/community/`).
- [x] **P55.2** Making one: the button for whoever has the app's account here,
  What it's about on every new challenge and on a challenge's page, Take part
  off in that account, the words of its who step. `check-community`, the
  harness's `--community`, `docs/COMMUNITY.md`, the privacy policy's line.
- [ ] **P55.3** The owner's: start the first one, and look at it from another
  account.
- [ ] **P55.4** iOS: the page, the section, the card, the line in Notifications
  (iOS spec 00, I-183).
- [ ] **P55.5** To ask for: a line as one begins or is about to end, or as a
  target is reached together; featuring a challenge someone else made; a nudge on
  Home; the total on a link's card.
- [x] **P55.6** A target everyone reaches together (D-81 §14), for any challenge:
  `sharedTarget` on the record, its words and its place in New challenge and the
  owner's edit (`groups.js#hasShared`, `asOne`, `sharedFigure`,
  `challengeView.js#sharedNote`), the total from the index
  (`challengeService.loadChallengeTotal`, `hooks/useSharedTotal.js`) or a group's
  board, and the bar with it (`screens/shared/SharedTotal.jsx`).

## Phase 56 · Coffee, kept in Arabica (D-82)

No artboard (spec §6 "Coffee", §10.94). No lexicon of ours, SQL, consumer or
storage change; the backend declares six more collections (`scopes.js`'
`INTEGRATIONS.arabica`), so it is deployed with the web app.

- [x] **P56.1** The records: Arabica's six collections as a library
  (`utils/library.js`), what the page reads (`utils/coffee.js`, new, pure) and
  every write (`utils/coffeeEdit.js`, new, pure). `check-coffee`, new, which holds
  each write to Arabica's fields and limits.
- [x] **P56.2** The screens: the page's brews, beans and gear (`CoffeeParts.jsx`),
  Log a brew (`BrewSheet.jsx`), a bag and the gear (`BeanSheet.jsx`,
  `GearSheet.jsx`), New tracker's thirteenth kind, the cup, the idea Coffee brews,
  the suggestion (D-45), and every place that said "Books and Films".
- [x] **P56.3** The permission asked at the first save, Delete account's line, the
  privacy policy and the terms; the harness's `--variant coffee` and `coffee-new`.
- [ ] **P56.4** The owner's: with a real account, allow it, log a brew with a new bag,
  look at it in Arabica, change it there and see it here, then delete it here.
- [ ] **P56.5** To ask for: making and saving a recipe ("save this brew as a
  recipe"); photos once Arabica keeps them; a metric over brews (average stars,
  grams of coffee a week); someone else's brews on their tracker's page.
- [ ] **P56.6** iOS (iOS spec 00, I-184).

## Phase 57 · A check or a cross by a group's address (D-83)

No artboard (spec §5 "Fields", §6's New group, §10.97). No lexicon, SQL or storage
change, and nothing new for the droplet: `names.cjs` changed only by an option its
gate doesn't pass.

- [x] **P57.1** The server: an admin of D-55 may start a group with what is kept for
  us (`group-names.js`' `ours`, `checkNames` in `api/groups/[action].js`), and `GET
  /groups/address` says whether an address is free, taken or refused. Ten cases in
  the two name checks and the backend's `check-groups`.
- [x] **P57.2** The web: `Field`'s `status`, `hooks/useAddressCheck.js` over
  `atgroups.js#addressView`, and a refusal said at the field it is about. The harness
  holds its fake host to the real rules, and `--access list` makes the account an
  admin there too.
- [ ] **P57.3** The owner's: type an address in New group on the phone and see the
  mark, then start a group at a reserved one. If the host refuses it, add the account
  to `GROUP_HOST_ADMINS` on the droplet.
- [ ] **P57.4** iOS (iOS spec 00, I-187).

## Phase 58 · A group or a circle (D-84)

No artboard (spec §7 "A group or a circle", §10.99). No lexicon, SQL, server or
storage change, and no address moved.

- [x] **P58.1** The web: `utils/groupKind.js` (which kind a space is, and its words)
  and `hooks/useSpaceKind.js`, and every screen that names one. Friends and Search
  list an Atmosphere Group as itself and not as the space it tracks in; Delete account
  says what of an Atmosphere Group stays. Asserted in `check-groups`, `check-home`,
  `check-palette`, `check-spaces`, `check-account-deletion` and the others that quote
  the words.
- [x] **P58.2** The iOS app: the same words and the same rule (`GroupKind`, C-336),
  in the core, its tests and its screens.
- [ ] **P58.3** On a Mac: build it, run `TrackerTests` and `TrackerUITests`, and look
  at Groups and challenges, New group, Start something together's last step and a
  challenge in each kind. The screens were only parsed.

## Session log

Newest first. One line per session or PR: date, PR, items, anything the next
session should know.

| Date | PR | Items | Notes |
|---|---|---|---|
| 2027-01-02 | #302, claude/feedback-in-plus | P50.5: feedback behind the plus (D-76, D-61; web) | **The owner, on the feedback board**: "add feedback submission to action button", "surface feedback board so more people will use it". **Built**: Send feedback is the last of what the plus can start and opens the form over the page; the form begins with See what others sent, which opens the board, so one entry does both. **The owner, shown it**: too many buttons with too much in them, and the biggest "should definitely be new tracker", so each is a word, Tracker has a row to itself and the other four share one; a screen reader still hears the whole names. What was typed is kept in memory for that account and is there when the form is next opened. **Worth knowing**: the link isn't drawn over the board itself, over an edit or while the board is empty; the iOS exporter leaves the entry out of `add-sheet.json`, since the app has no board (I-191). **Checked**: a real build, every check script but the two that need the backend's packages or a browser, and the markup of both sheets rendered in each state. **Not checked**: nobody has seen it in a browser or on a phone. |
| 2027-01-02 | #300, claude/names-and-avatars | P7.25: names and pictures where they were missing (web) | **The owner, on the feedback board, twice**: "Avatars and usernames aren't appearing" ("in some areas like replies, on the home page where it shows who else has checked in, etc") and "when opening someone else's tracker page it doesn't show their name and avatar". **Found**: nothing failed to load. The names and pictures were read and then not handed on: Home's phone strip gave `AvatarStack` the names alone, `FeedReplies` and `Standings` had no way to take a picture, New challenge's people search dropped its own, and a tracker's page wrote "Someone else's tracker" over a profile it had already read. **Built**: each is handed on; the strip says who under its count; a tracker's page has its owner's picture and name over its own, and by name in Whose it is; a circle's standings name a member who joined without one. **Worth knowing**: `hooks/useMyFace.js` is your own name and picture for a row among others (your reply was named by Bluesky's name even where you have one here). `check-home` now fails on a face given a name and no picture. **Not checked**: no browser here and the project's packages weren't installed, so the harness and `npm run build` were not run; see the PR. iOS has the same faults (I-189). |
| 2027-01-02 | #298, claude/charming-wozniak-wghfdw | P58.1, P58.2: a group or a circle (D-84; web, and iOS on Linux) | **The owner, with a phone shot of New group**: "I think it's confusing that both of these things are called groups." **Built**: an Atmosphere Group is a group, a private group is a circle, on every screen that names one; words only. **Found on the way and mended**: Friends and Search listed the space an Atmosphere Group tracks in as a private group of its own; Delete account told its members that only an owner could remove them. **Worth knowing**: the code, the records and the addresses still say group and private group, and `utils/groupKind.js` is the one place that turns a space into a word. #291 (D-81) and #297 came in from main and clashed in nine files. **Checked**: every check script, real builds, the backend's, the changed screens in the harness. **Not checked**: a real account, and the iOS screens, which were only parsed (P58.3). |
| 2027-01-02 | #301, claude/hygiene-ideas | P34.7: Personal care among the ideas (D-60; web) | **Someone on the feedback board**, marked planned by the owner: "some suggested trackers for personal hygiene things such as nail clipping, showering, brushing teeth, brushing hair, etc." **Found**: only Floss was there. **Built**: a 24th group, Personal care, with seven new ideas and Floss, and its area's template. **Worth knowing**: the new ideas sit near the end of the catalogue, so the first five New tracker lists under each kind are the ones it listed before; they aren't health by D-35's words, so they start Public as any tracker does. The iOS exporter leaves the group out (`isCare`), since a group more needs Swift. **Checked**: `check-presets`, `check-areas`, `check-glyphs`, `check-welcome`, `check-tracker-form`, `check-tracker-models`, `check-tracker-mark`, `check-trackers`, `check-whole-numbers`, `check-social-models` over stand-ins for the packages, and the exporter, which wrote only the new names' marks. **Not checked**: no browser here, so first run and New tracker were not looked at. |
| 2027-01-02 | #297, claude/tender-davinci-chhr5f | P19.7: Share behind the three dots (D-44; web) | **The owner, with two phone shots of the menus**: "I think you should be able to tap 3 dots on entries and trackers and stuff to share a link to that specific entry, log, or tracker. And it needs to have a dynamic OG image." **The cards were there already** (P19.1): a tracker's page and a log's each show their own, and nothing in the app gave the links. So this is the links and the menus, and nothing in `og/` or `api/` changed. **Built**: the item, first in each menu that has one; a card of several logs asks which; the system's share sheet where there is one, else the link is copied and the words say "Copy link". **Only where the link has a card of its own**: never off a profile or in a space. **Found on the way**: a history row's words can hold a form's private columns (your own screens join them), and a share sheet hands its title to another app, so a log is named as a friend's feed names it (`entryShareName`). **Checked**: `check-sharing` (three new), the checks over the files touched, `check-build`; each menu shot with axe; Share pressed over a stand-in share sheet in the harness from five places, each giving the right address while the press still counted; and, on the live site, a real tracker's and a real log's address asked as Slack's and iMessage's readers, both pictures looked at. **Not checked**: a phone's own share sheet, and a link pasted into a real service. **Left**: a menu near the foot of a phone's screen still opens downward and can run under the tab bar; it is one row longer now, with Share nearest the button. |
| 2027-01-02 | #296, claude/funny-thompson-p46kys | P7.24: no keyboard over a sheet that just opened (web) | **The owner, with a phone shot of New board**: "The inputs shouldn't get automatically focused on mobile because it causes the keyboard on mobile to come up and it covers the sheet initially." **Found**: the rule was there and some sheets were let off it by `data-tap-focus` (New board and Rename, a check-in's note, a journal's words, New area's second step); others got past it by focusing a moment late (Back to a book's or film's search, a tracker picked in the log sheet, Add an account); and where it did hold (Add a book) focus fell to `<body>`. **Built**: the sheet itself decides (`sheetFocus`), so a screen passes its field as `initialFocus` and needn't ask about touch. **Worth knowing**: `check-shell` now holds the list of files that may use `data-tap-focus`. **Found on the way**: Add an account opened on "Type your handle": React kept the one button as it turned into Continue, a submit button, under the press, so the press sent the empty form; the two have keys now. **Checked**: what has focus after eleven ways into a sheet as a touch phone, eight of them before the change too, and the same with a mouse, where nothing changed; a board named and made by tapping the field; `check-shell`, `check-controls`, `check-build` and the checks over what it touched. **Not checked**: an iPhone, where the keyboard is. iOS unchanged (I-186). |
| 2027-01-02 | #295, claude/ecstatic-ritchie-iza2cx | P57.1, P57.2: a check or a cross by a group's address, and reserved names for admins (D-83; server and web) | **The owner, with a phone shot of New group refusing `community`**: "i as an admin should be able to make a group that's name is reserved like this", and "the name checker or confrimation should be more visual and have a check or x maybe if it's available?" **Found**: `community.ethogram.app` is taken, not only kept: it is the group the operator started on 2026-12-31, so the field says so, to an admin too. **Worth knowing**: the gate on the droplet goes by its own operators (`GROUP_HOST_ADMINS`), so an admin who isn't one is refused by the host and told where to look; the gate calls every kept address unavailable, so whether one is really taken is asked by `resolveHandle`; a group started with an official name needs its DID in `OWN_GROUPS` before its details can be saved again. **Checked**: `check-group-names` (43), `check-atgroups` (65), the backend's `check-groups` (29, the rename rule seen to fail when broken), New group shot free, taken, refused and as an admin in both themes with axe, a reserved group made and an official name refused through the harness. **Not seen**: a real account, or the real host refusing or taking a kept name from our app; whether its own `GROUP_HOST_RESERVED_ADDRESSES` holds its operators too, which its source would say. |
| 2027-01-02 | #292, claude/gracious-keller-bp1nn4 | P56.1 to P56.3: Coffee, kept in Arabica (D-82; web) | **The owner: "lets add nicer fuller support for tracking coffee via the same framework and lexicons as @arabica.social, similar to our richer integrations with" Bookhive "and such".** Built: a Coffee kind in New tracker, its page (your brews, your beans, your gear, under an ordinary count's head, trends and month), Log a brew, which starts from the last one, a bag's and the gear's sheets, an idea and a suggestion. **Worth knowing**: it is a third library by D-31's rules, so nothing of ours is stored beyond the day counts; permission is asked at the first save and not at sign-in; whatever reads Books and Films by the year now asks `yearlyLibraryOf`. **Found while building**: a planner that returned an object instead of a list made every save say "Logged." and write nothing, which only the harness's `--writes` showed, so `check-coffee` holds every plan to being a list that isn't empty. **Checked**: every check script, the backend's, real builds, the screens in both sizes and themes, axe on the page with no violation, and the iOS exporters, which leave Coffee out. **Not checked**: a real account, a real host, or a brew of ours opened in Arabica (P56.4). D-81, Phase 55 and §10.93 are an open pull request's. #289 (D-80) came in from main before the merge, and everything was run again over both. |
| 2027-01-02 | #293, claude/modest-goldberg-rcvcv9 | P7.23: a goal typed as what each tap adds (web) | **A person's feedback, passed on by the owner with a phone shot**: "this would have a tap adding 26, but 26 was the goal that I wanted to set", then "it did actually add 26. Is there a way to delete?" **Found**: New tracker's details had one large figure, "Each tap adds", beside the unit, and the step that asks for the goal comes after it and says Optional; and a count's plus logged in silence, with History's row menu the only way back. **Built**: a sentence, "Each tap adds 1", with Change, in New tracker, its one page and How you log it; and a toast with Undo from a count's plus in a row, on a tile, on its page and on Home, through the code the tab bar's plus had (`logNow.js`, moved to `hooks/`). **Worth knowing**: a field that opens with focus on a phone needs `data-tap-focus` on its wrapper, or `utils/mobileAutofocus.js` takes the focus away and what is typed is lost. **Checked**: `check-add-sheet`, `check-tracker-form` and the others over what it touched, `check-build` (`/app.js` no larger), axe over the details, How you log it and the toast, and shots in both themes and sizes, the whole way from a new tracker to 26 this year. **Not checked**: a phone, a real account, or the person who wrote. Trackers made with a goal as their step keep it. iOS unchanged (I-185). |
| 2027-01-02 | claude/intelligent-gauss-axoolu | P7.22: an older page under newer code (web) | **The owner, with a phone shot of You: "somehow my profile displayed my trackers as one per row and no spacing between them".** The shot is from two minutes after #289, which changed the grid's file, was merged. **Found**: `/app.js` holds the grid and the page's own stylesheet its rule, whose class name changes with the file; the page was the build before's and its code the new one's. Made again with that day's two builds, and with the real worker in Chromium: 24 of 375 pages opened round its take-over were so, with no change of worker heard by any of them, so nothing reloaded them. **Built**: the entry carries its stylesheet's name and puts that one in before the first drawing (`vite.config.js#ownStyles`, `utils/chunkFiles.js#pageStyles`); data-map §5.5, spec §10.69. An edit to the page's stylesheet alone now changes the entry too, so it is three files and not two. `check-build` reads the loader's own words and no longer `chunkFiles.js`'s copy of them, which it met first once the names fell otherwise. **Checked**: `check-shell`, `check-build`, `check-names`; `serve-built.mjs --page` (new) before and after; the whole app through the worker's take-over, where each page that came out mixed was drawn with the new styles. Not seen in Safari or on a phone. |
| 2027-01-02 | #289, claude/wonderful-knuth-7mzqwv | P54.1, P54.2: trackers dragged into your own order on the board, and "displayed" (D-80; web) | **The owner, with a phone shot of the sheet "How Books is drawn"**: "This should read “displayed” instead of drawn", and "I'd like to be able to drag trackers to reorder on there also". With Edit on, a tile is held and dragged to another place in its group, and its sheet has Move earlier and Move later; the sheet, its tiles' names and the line over the board say displayed. **Worth knowing**: a move is written where that group keeps its order, so by check-in it changes the order that check-in asks in, and the line says so; the trackers in no area or check-in had no order of their own (the last edited came first) and get a `position` on their record, one lexicon field published by the push to `main`; a tile isn't dragged from one area to another (D-80.1). **Found on the way**: a tile held against the right edge of a 320px screen made the page 2px wider, so a held tile keeps inside its grid. **Checked**: `check-tile-order` (new), `check-tracker-models` with a move in each kind of group, every check over what it touched, and the places it works out against Chromium's own grid (728 of 728); dragged in Chromium with a mouse and with touch events through the harness's new `--drag`: both themes, phone, desktop and 320px, offline, over the Esc key, a swipe, two in a row, an area with a private part, and against a production build; axe and the focus walk clean. **Not seen**: a real phone, Safari, a screen reader, a real account. Not in the iOS app (I-181), whose model keeps the field |
| 2027-01-02 | #290, claude/quirky-davinci-p7hmf5 | P53.1 to P53.3: which publications an articles tracker counts (D-79; web, and the iOS core) | **The owner: "I have a couple of different publications and I want my tracker to only count blog posts that are for a specific publication. Or we could have it also optionally allow people to have it be across multiple publications."** Built: Every publication, or Only the ones I pick, in New tracker and on a tracker that already counts; the settings then say "Only in" with the names. **Worth knowing**: in the record it is a condition (`site is …`) whose other values are in a new `orEquals`, so the counting knows nothing of publications; an article can name its publication by its record or by its web address, and the two are one row; someone else's publication is named from their host, five seconds at most; a copy for someone else drops the pick. **Checked**: `check-connection` (349), two new cases in `check-sync` and the whole of it, the other scripts over what it touched, both apps' suites on Linux; the form in the harness in both themes and sizes with axe and a Tab walk, offline, loading, failed, nothing picked, and what a save writes. **Not checked**: a real account (P53.4); the iOS screens, which changed by one line, only parsed. |
| 2027-01-02 | #291, claude/epic-euler-laqdfm | P55.1, P55.2, P55.6: community challenges, and a target reached together (D-81; web, one SQL function) | **The owner: "a special kind of challenge that is … app-wide that the entire community could participate in and join if they want … specific challenges that we curate and host, and any of our users can join them … maybe there's like a community section or something."** Built on what was there: a community challenge is a public one in the app's own account, so joining, the board, notes, who won and Do it again came with it, and nobody else's can pass for one. **New**: the page at `/community`, a section on Groups and challenges, a place on Friends, a line in everyone's Notifications, a button to start one for whoever has the app's account on the device. **Found while building**: what a challenge is about could be edited but was never shown anywhere, nor asked for as one is made; now both, for every challenge. **Checked**: `check-community` (90 assertions) and the other checks, every route shot, the page in each of its states read in both themes and sizes with axe and a Tab walk. **Not checked**: a real host, a real board; there is no community challenge yet (P55.3). **Then, asked whether there should be a shared total ("run 10,000 km together"): "yes!"** Built for every challenge, a group's too: the page opens on what everyone has added up against the target, with the pace, and nobody wins. The goal in the record stays a plain "most", so older builds and iOS read one as that race. Its sum is `sql/043`'s, checked in PGlite against the sum of the app's own figures for every kind that adds up, with a hidden challenge and a stopped account left out; it is applied. iOS unchanged but for the policy's date and keeping the new field (I-183). |
| 2027-01-02 | #283, claude/practical-brahmagupta-lg45wf | P50.1, P50.2: a plus in the middle of the tab bar (D-76; web, and iOS written on Linux) | **The owner asked what the phone's bar would look like with a fifth button in the middle, a plus to log or start something, saw it drawn, then: "let's go ahead and get this fully added to the app … on the web it should sit inside in the middle, and then on the iPhone I think it should be in the middle as well. And yeah, tapping a simple tracker could log it right away."** Built: the plus inside the bar, and a sheet with your trackers as tiles (a count or a yes or no is logged by the press, with Undo) over New tracker, New challenge, New group and Invite friends. Home's + Log and Trackers' + New are gone from a phone's header. **Found while building**: the toast read "1 glasses today" (a unit is left out beside a 1 now), and a tile's "+1" was read out as part of its name, which axe refused. **Checked**: `check-add-sheet` (345 assertions), the shell, Home, Trackers and build scripts, and the sheet shot in both themes with axe. **iOS**: the package is built and tested on Linux (6,502 tests, all but the four that fail there only); the app was only parsed, never built or seen (P50.3). **Mended beside it**: Trackers' empty card on a phone left making one to the header's New; it has New tracker now. |
| 2027-01-02 | #288, claude/intelligent-meitner-f6u25w | P22.18 | **A smaller first file** (the third round's last part, in so far as it goes in; each part merged as its review passes). The part was an app of its own for a visitor's first page, built, then attacked by a second and a third reader, and it did what it should: about a second sooner on slow 4G. It is not in: every public screen would have had a second place to keep in step, and a name missing there stopped the whole build, twice in one day. What it was built on is in, and serves everyone: 45 KB less to fetch and read before the app starts. Moved as they were, each function held against `main`'s own text; the first stylesheet is the same bytes. `POLICY_DATE` and `TERMS_VERSION` are written once, in `constants/legalFacts.js`. |
| 2027-01-02 | #287, claude/dreamy-davinci-slpzl8 (after #284) | P47.4, P23.2; P44.4 but its last look | **The owner: "do all 4 of those things for me to get this live and working."** `sql/041` applied, the secret set, #284 merged, both deployments checked from outside, and the gate put on the droplet by the owner from a block to paste, since no session can reach it. **Worth knowing**: the first paste stopped at `setup.sh`'s question to our server, because the secret on the droplet wasn't the server's; a second block compared the secret with the first 12 characters of the right one's SHA-256 before doing anything, which tells a bad paste at once and gives nothing away. A refused call to `/groups/gate` leaves no line in Vercel's logs; the gate's own log says why (`docker compose logs --tail 5 gate`). **Not seen**: a group started, or refused, with a real account (P47.6), and Groups we host signed in. Docs only |
| 2027-01-02 | #285, claude/laughing-wozniak-w6tlqr | P52.1 to P52.4: inviting friends (D-78; SQL, the server and the web) | **The owner: "figure out a way to make the invite … loop more successful and front and center, and make it so that you can unlock paid supporter status by inviting a certain number of friends", then "3 months for 3 friends, or a year if they can get to 10 … only counts as a friend … if the person uses the app … let's make it easier to find, and … there's like different invites".** **Found first**: in the index, no referral record at all, from anyone: one link, hard to come by, whose card didn't say who was asking, and a question asked late. **Built**: an invite is an address of its own, to the app, a challenge or a group, each with its card (`/invite/…`); one sheet makes every one; Invite friends is on Friends, You, the sidebar, challenges, groups and a good streak's summary; whoever was invited is told by whom, and asked first in first run. Three friends who use the app give three months as a supporter, ten a year, counted and given by the server with nobody claiming anything. **Live**: `sql/042` was applied that day, with the owner's OK. Nobody has looked at it signed in yet (P52.5). **Two faults found on the way**, mended: a handle that leads nowhere was printed as whoever invited you, for anyone who typed one; and one failed lookup threw a pending invite away, where now only an address nobody has does. **iOS**: only how someone who earned their support is spoken to (C-338); it would have said they support the app on the web. |
| 2027-01-02 | #286, claude/serene-davinci-2j9lfp | P48.1: a yes or no to do so many times a month shows this month (D-74; web) | **The owner, with three phone shots of a yes or no at "0 months" with the goal 4 times a month**: "the default visualization of the tracker, should be better like reflect the current state of it." Its tile said "0 month streak" over the week's days. Now it says "0 of 4 this month" over four empty slots that fill, and its page, row, Home and the check-in's card say the same count (`utils/timesGoal.js`). **Worth knowing**: the streak is said only once a whole period is behind this one; once a period reads Done or Not yet; the week's days are still a pick in Edit on the board; a daily goal is untouched, and so are counts, amounts, journals, forms and clocks (P48.3). **Checked**: `check-tile-views` (five groups new) and the other checks over what it touched, every route shot with `--variant times`, the board, page, Home, inspector, tile sheet, settings preview and check-in card read in the harness. **Not checked**: a real account. iOS unchanged (I-177). |
| 2027-01-02 | #284, claude/dreamy-davinci-slpzl8 | P47.1 to P47.3: who may start a group on our own host (D-73) | **The owner: free people should have to earn a group on our host, and supporters have up to five; "we just need to make sure that, yeah, someone can't easily generate groups arbitrarily on the host."** Built as days and not XP: a made-up year of logs reaches any level in a minute, and its logs all first reach the index on one day. **Found**: group-host's invite codes can't count, so its gate asks our server instead; a group can get onto the host five ways, not one; and the host checks a token before it reads what came with it, so it can say who is calling before anyone is asked about. **Checked**: `check-group-room` (new, 324, `sql/041` run for real), `check-group-names` with the gate between a host and a server in memory (42), every other web and backend check, the SQL ones with PGlite, `npm run build`; the gate's settings in a real `docker compose config`; New group's states shot in both themes and sizes with axe; asked of the live host: a forged token is refused before its body is read, and `getRepoStatus` names an account that isn't there. At the owner's word, `sql/041` was then applied and read back, and `GROUP_GATE_SECRET` set on the backend, before the merge. **Not done**: the gate isn't on the droplet, so it has never stood before the real host, and no real account has met the rule. |
| 2027-01-02 | #282, claude/adoring-johnson-mpw7jm | P46.1, P46.2: which Bluesky app things open in (D-72; web) | **The owner: "Can we add the Aturi waypoints package … when you tap to share something to Blue Sky or post to Blue Sky or copy or like open in Blue Sky, it would offer a pre-built list of client options that we curate, as well as a setting that would allow someone to choose their default."** Built: a list of seven apps (`constants/bskyApps.js`, ours to change), opened from a profile's More, View on a post just made, and a new Open in another app in the composer; each row copies that app's link; Always use the one I pick, and a Bluesky app row in Settings, kept with the account. **Worth knowing**: with an app picked no list shows; posting still happens in this app's own composer; the address is made before the press, or a browser blocks the window; the package's addresses and marks are 60 kB in chunks of their own, and `/app.js` holds neither. **Checked**: `check-bsky-apps` (new), the other checks over what it touched, the build, and the whole path in the harness (the list, the tick, the setting, and the address each press opened, for a profile, a post and a draft), in both themes and sizes with axe and a Tab walk. The iOS model reads and keeps the field (I-175). **Not checked**: the seven apps themselves, most of which this container can't reach (P46.3 is the owner's), and a phone with one of them installed. |
| 2027-01-02 | #279, claude/practical-cray-wkf4zl | P45.1 to P45.3: Admin, and how much the app is used (D-71; web and server) | **The owner: "improve the admin side of the app … different sections … a little dashboard of trackers that are basically like internal trackers … usage of the app over time … number of active users … day, week, month … top users".** Built: one Admin row in Settings, its page with a row for each part, and Usage for an admin: eight tiles drawn as the board draws a tracker, each with a page drawn as a tracker's. **Worth knowing**: more than half of the people who opened the app on 2 January had logged nothing in public, so opens are counted apart (a first and a last day for each account and a number for each period, never which days). The figures are the server's, in its own time zone, and distinct people are never added up on the client. A new row for whoever looks after the app goes on Admin, and `check-you` fails on a second one in Settings. Numbered D-71, P45, §10.83 and I-174, since #276 and #278 had the ones before; #276 was merged first and its row moved onto Admin here. `sql/040` applied the same day, at the owner's word, its days in Eastern time. Open: the page seen signed in. |
| 2027-01-02 | #281, claude/modest-hypatia-mzz1g7 | P51.1 to P51.3: a new tracker's emoji and colour follow its name (D-77; web, and the iOS core for first run) | **The owner: "I'd like the picking emoji flow to be a lot simpler or smarter, as well as like the color … when someone is typing in a tracker name, it maybe like auto picks an emoji for them based on the keywords … picks a color that complements the emoji automatically … subtly animated … But then they can customize the emoji and the color if they wanted to."** Built as asked. **The words are our own**: the emoji set's keywords, which the sheet searches, gave 26 of the catalogue's 159 ideas the emoji chosen for them by hand, and the new list gives 141. **What went**: "Pick an emoji" holding Details, the sheet's Cancel and Use, and `emojiForWords`. First run's typed ideas get a colour too; every one of them was grey. **Checked**: `check-tracker-mark` (new) and every other check script, the design checks, the lexicon lint, a build; the harness in both themes and sizes, with the crossfade shot mid-way, axe, a Tab walk, the sheet by keyboard, a pick by hand kept over a new name, Books, a suggestion from another app, a tracker's settings left alone by a rename, and the record it writes. iOS: the core built and its 6,490 tests run on Linux, where the usual four `TypedNumberTests` checks fail; `SetupStepView` parsed only. **Not seen**: a phone, Apple's emoji (the colours were worked out from Google's), a screen reader. |
| 2027-01-02 | #280, claude/festive-thompson-n19uch | P19.6: link cards for feedback and the plain public pages (D-44; web) | **The owner: "some of our pages or routes in the app are missing their own OG image. Like we now have the feedback board … and its routes probably need it as well, like dynamic to reflect the content."** Asked from outside first (`curl` as Slackbot): `/feedback`, each piece of feedback, the legal pages and Create an account all answered with the app's default. Built: the board's card is its top four with votes, kind and status; a piece of feedback's is what it says, by whom, with its status and votes; the other four have their heading and a line. **The same rules as the page**: only the owner's and the named moderators' repos say what is pinned, hidden or decided; hidden gets the app's card byte for byte; a failed read is never "no feedback". **Left with the app's card**: the sign-in, Groups with no group named, and the leaderboard, which names people and is for someone signed in. **Checked** with `check-link-previews` (seven new cases over the harness's board), every card drawn and looked at, long titles and handles too, and `vercel.json` put through Vercel's own route compiler. **Not checked**: a deployment, Microcosm's answers from Vercel's edge, and a real piece of feedback (the board has none). |
| 2027-01-02 | #278, claude/zealous-einstein-t2cpk8 | P43.1, P43.2: trackers that count records naming you (D-69; web) | **The owner: "in addition to being able to … make a tracker that is linked to a specific lexicon, we could probably also do this for backlinks using microcosm or constellation … the ability to track how many new followers that they get and have a goal for new followers on Blue Sky".** **Built** (D-69, spec §10.81): a connection may say where in other people's records you are named (`linkPath`), and counts those from Constellation; New followers (a goal for the year, 100) and Mentions as ideas; From other people and See what else names you in From another app; the privacy policy, its date moved on. **Two things the index taught**: a follow's own date can be wrong (one of four real ones said January for December), so a day comes from the record's key; and a page can be short with more to come, so a read goes by the cursor. **Checked**: `check-links` (85, new), `check-sync` whole (193, four new cases), and every check script over what it touched; the catalogue's counts in five of them moved by the two ideas. Seen in the harness in both themes and sizes, axe and the Tab walk clean, and the whole flow with its writes. **Not done**: the app's code has not asked the real index (this container can't reach it; its answers for a real account were read another way), and nobody has used it signed in (P43.4). The iOS app leaves such a tracker alone (C-334, I-172), its core tested on Linux and its two screens only parsed. Numbered after #277, which took D-68 the same day. |
| 2027-01-02 | #276, claude/upbeat-wozniak-91rxtn | P44.1 to P44.3: Groups we host (D-70; the group host, the server and the web) | **The owner: "I need to have some sort of way to monitor atmosphere groups that are created and hosted on our host … within the admin side of the app for the brand account and any moderators or admins maybe … how many people are in the groups, while still respecting their privacy, obviously."** Built as a page in Settings for a moderator or an admin: each group on our host, how many people are in it, when it came and whether it is running; People in them, each counted once. **Never who**: the host counts for itself with one query and only its answer leaves the droplet, so there is no key of ours that opens a group, and a group that keeps its profile to its members is listed by its address. Which groups there are was public already (`listRepos`). **Found while building**: `census.sql` gave its list of groups as a string in a newer sqlite than Ubuntu 24.04's; it is right in both now, and the check runs it in Node's own. **Checked**: `check-group-census` (new, 25: the query over the release's own tables, the gate, the backend over fakes, the words, the policy), every other web check, the backend's `npm run check` (without the SQL ones that need PGlite; no SQL changed), `npm run build`; the page's eight states in the harness, the list in both sizes and themes with axe and a Tab walk; `--all` on a phone; the gate's route through a real Caddy with this Caddyfile; the two public questions asked of the real host, which named its one group. **Not checked**: the count over the real host's file; `setup.sh` and the timer, for want of systemd; the page signed in. The iOS core's tests on the policy date passed on Linux. Written as D-68 and P42; #277 (Updates) took those, so it was merged over and every check run again. **Next**: P44.4, the owner's, with P23.2: the droplet has neither the gate nor the count yet. |
| 2027-01-02 | claude/blissful-planck-fkdxpd | P42.1 to P42.3: Updates, the news about the app (D-68; web) | **The owner: "some sort of system in place by which I'm able to send out announcements about new features and things added to the app … create those and post them from my account or the brand account from within the app itself … appear maybe in everyone's notifications … a page for all app-related updates and news, and we could use standard site".** Built: `/updates`, writing, editing and deleting one in the app, a row in everyone's Notifications, all as standard.site's records in the brand account's repo; a person's update is signed in the record, since a publication's documents live in one repo. **Worth knowing**: who may write is whoever has `@ethogram.app` signed in on their device, with no list; `oauthClient.agentFor(did)` is new, and the one place the app acts with an account that isn't in use; `utils/graphemes.js` came out of `utils/feedback.js` and `hooks/useRevealField.js` out of Edit profile. **Checked**: `check-news` (new, 244 assertions), every other check script with `check-shell`, `check-palette`, `check-link-previews` and `check-feedback` taught the new pages, the backend's, `check-build`; every new screen read in both themes and sizes, axe and a Tab walk on each (two faults mended: the text box named twice, and Tab landing on it under the Publish bar), and what Set up, Publish, Edit and Delete write. **Not checked**: a real account, a real host's permission, the address that vouches for the publication and the new rule in `vercel.json` once deployed, another app showing one. **The owner's next** (P42.4, `docs/UPDATES.md`): deploy, sign in as `@ethogram.app`, Set up updates. iOS: not carried (I-171). |
| 2027-01-02 | claude/lucid-ptolemy-bng4ke, after #271 | P41.5, its first step only: the iOS model keeps `winBy` | #271 put `winBy` on the challenge lexicon and nothing in Swift read it, so three of the iOS core's tests failed on `main` (`LexiconFixtureTests`' items 11 and 13, `LensRoundTripTests`' item 14). `ChallengeValue.winBy` is `ChallengeWinBy` now, read and kept as `tile` and `precision` are. No screen and no rule changed: the app still ranks these challenges by days logged (I-170). |
| 2027-01-02 | #271, claude/lucid-ptolemy-bng4ke | P41.1 to P41.4: challenges won by the longest streak, or by the weeks that count (D-67; web) | **The owner, with a reply to the launch post on Bluesky ("Yes/No but longest streak/number of weeks wins - so you answer every day but the week(/month?) is what gets counted. Could also work nicely with existing trackers"): "can we do this and other engancements to challenges and groups?"** Built: Longest streak and Most weeks or months (a week counts with 3 days, say), counted with any tracker you have; the grid of who made which week; who won, once it is over; Do it again. **Two faults found in what was there**: "Every day" said the longest run wins while the public board ranked by days logged, a No among them; and a private group's streak board fell to 0 for everyone the day after it ended. Both are mended by the same rules. **Checked**: every check script (`check-groups`, `check-insights`, `check-social-models`, `check-sharing` and `check-challenge-board` with new cases, the last holding `sql/039` to the app's figures in PGlite), `check-controls`, the lexicon lint and the build; every screen read in the harness in both themes and sizes, axe and a Tab walk on the new ones, and what New challenge, Do it again and Join write. A second reader scored 401 made-up challenges three ways (the app, `sql/039`, the harness) with no difference, and found eight smaller faults. Six are mended, most with a check of their own: a far end date or a half-typed year froze the page (periods were listed to be counted), dates left behind by a way to win no longer picked, a winner where nobody had logged, and three more. Two are written down instead: an empty board before `sql/039` is in, and someone you blocked left out when a winner is named (D-67, detail 9). **Not checked**: a real account, a real index, a phone. **The owner then: "do the sql and get this live".** `sql/039` applied to production after `038` and before the merge (P41.4; `docs/SETUP.md` has what was checked). **With #227** (merged meanwhile): its `sql/038` closes the board to the app's key and reads it through a view, so `sql/039` puts that view back word for word and keeps the board closed; either may be applied first (`check-challenge-board`, both orders and with a challenge hidden). iOS: only the sample account's board changed (I-170). |
| 2027-01-02 | #272, claude/sleepy-cannon-xqt8ql | P40.4: moderators' controls are on | **The owner: "two separate lists, go ahead and merge and run the sql and do all the other things to get this live".** #227 merged and deployed, `sql/038` applied as one migration, `MODERATOR_DIDS` set to the brand account and the owner's, the backend redeployed. The people with full access (D-55) stay a list of their own. **Checked** (`docs/SETUP.md` §9b): the project's functions, read rules and views are the repo's, by hash; the app's key reads what it read before and can't see or change the moderators' list; hide, limit, stop and undo each did what they say, in a transaction rolled back; profile previews still draw; no new kind of runtime error on either project. **Not done**: nobody has used it signed in (P40.6), and the iOS screens have never been built. **Found**: the project's `trackerapp_referrals` view leaves out someone who named themselves their own inviter, as `sql/035` does, and `sql/018`'s text doesn't: a re-run of `018` would lose that. |
| 2027-01-02 | #273, claude/intelligent-meitner-f6u25w | P22.16 | **The iPhone app's speed** (the third round's third part; each part merged as its review passes). `docs/ios/README.md`'s log has it. The launch opens on the saved session and reads the account once, straight from its host; Apple Health's starts ask for 3 things; the phone's copy is written seven times as fast. **Found by the two reviews and mended**: a call could leave with a token nobody had confirmed while the launch was still on its loading screen (no caller did it); someone just let into a group was held as not having confirmed; Track this too copied how the owner's tile is drawn, and a challenge a column's precision, which the web drops; the lexicons' `precision`, `tile` and `timeFormat` had no Swift beside them, so main's own core tests were red. **The policy** says now that the app, not only in a browser, reads your records straight from your host. **Checked on Linux only**: the whole package, the exporters writing nothing, every app file parsed. **A Mac has to build it**: seven app files changed, and main's own of the day weren't compiled either. |
| 2027-01-02 | #269, claude/charming-mayer-dkw6s3 | P39.1: Friends opens on All when Following has nothing new, and Invite in words (D-65; web) | **The owner, with a phone shot of Friends, its top right menu open over an empty Following: "this button in the top right corner of the friend page doesn't make any sense", "also if the following tab is empty or nothing new maybe it defaults to showing All?".** **The button** was a person and a plus that opened Copy invite link and Share invite link; it is a pill that says Invite now, and a press opens the share sheet, or copies the link where there is none (`share.js#shareInvite`, which a profile that isn't here uses too). **All** stands in where nobody you follow has logged anything for three days, or you follow nobody, and a line over the feed says why; it is never saved, a press on Following is kept to until the app is closed, and a failed, offline or dark read never counts as nothing new (rule 9). From Home it is known before the page is drawn, from the page of Following Home read; opened cold, the loading shapes stay until Following's first read says. **Harness**: `--appview quiet` (the people you follow logged nothing in five days). **Checked**: `check-friends` 102, `check-preview-social` 106, `check-build` 296, `check-shell`, `check-social-models`, `check-home`, `check-sharing`, `check-referrals`, `check-page-reads`, `check-bsky-graph`, `check-account-deletion`, `check-group-names`, `check-names`, the token, selector and field-size checks; shot quiet and with nobody followed in both themes and sizes, at 320px, from Home, with Following pressed and come back to, offline, and with the AppView failing and empty; `--axe` and the Tab walk clean. The three iOS exporters wrote nothing. **Not checked**: a real phone's share sheet (a stand-in for it was called with the right link), the real index. **Not in the iOS app** (I-167). |
| 2027-01-02 | claude/gracious-lovelace-r83wt5 (after #270) | P7.20: people waiting to join a group (web) | **The owner, asked whether Waiting to join should also be cut to a few with a See all: "yes".** **Built** (spec §10.77): the newest three on the group's page, each message cut at about 120 characters, and See all 24 to a page of everyone waiting, for whoever lets people in and is signed in as the group; anyone else gets the group's page. The members page's frame (search, count, list, loading, failed, no match) is `PeoplePage.jsx` now, read by both. `seeAllLabel` moved from `friendsBluesky.js` to `format.js`. **Two faults in the old rows**, mended: names were matched to people by position, so once one was answered the next could wear the wrong name until names were asked for again; and answering a second request gave the first its buttons back. Focus no longer falls to the top of the page after an answer. **Harness**: `--group-requests <n>`, and the fake host forgets a request once its membership is written, as a real one does. **Checked**: `check-atgroups` 61 (the rows, the three, the cut, the search), `check-shell`, `check-visits`, `check-link-previews`, `check-friends`, `check-names`, `check-groups`, `check-group-names`, `check-spaces`, `check-bsky-graph`, `check-palette`, `check-page-reads`, `check-preview-social`, `check-moderation`, `check-metrics`, `check-time-format`, `check-build`, the design checks; the harness with 24 waiting in both themes and sizes and at 320px, `--axe` and `--focus-walk` clean: several answered from the keyboard, the last one, none, a search, no match, offline, a failed and a refused read, and the address opened with no session, in a group that isn't yours, an unknown one and a private one; the members page again in the same ways. **Not seen**: a real group's requests, a phone. iOS: nothing changed; the three exporters wrote nothing. |
| 2027-01-02 | #270, claude/gracious-lovelace-r83wt5 | P7.19: a group's members (web) | **The owner, with a phone shot of a group of 168: "group members should only show a certain number and a way to dive in to the full roster, currenrlt it shows so many the settings are way down".** **Built** (spec §10.77): five on the group's page, whoever runs it first, and See all to a Members page with a search; one page and one set of rows and sheets for both kinds of group, so the remove and role sheets moved out of the two group pages into `members.jsx`. `palette.js`'s word matching is `utils/searchText.js` now, read by both. **Found on the way**: opening a group reads every member's own host, so a page further in would have asked 168 of them three times over; it asks once (counted in the harness: as many reads with the trip as without). **Checked**: `check-atgroups` (59, the order, the rows, the search), `check-shell`, `check-visits`, `check-link-previews`, `check-groups`, `check-palette`, `check-spaces`, `check-names`, `check-page-reads`, `check-preview-social`, the design checks, a build; the harness with its new `--group-members 168` in both themes and sizes and at 320px, with `--axe` and `--focus-walk`: a search, no match, a role's sheet, someone removed, offline, a private group of 40 and of three, and an address whose group isn't yours. **Not seen**: a real group or host, a phone. **Numbers**: §10.76, I-167, I-168 and Phase 39 are left to the branches open that day (#227, #258, #269). iOS: nothing changed. |
| 2027-01-01 | #227, claude/sleepy-cannon-xqt8ql | P40.1 to P40.3: moderators' controls (D-66; the server, SQL, web and iOS) | **The owner asked whether a moderation queue in the app, seen by the brand account and admins, with Hide on an item's three dots and a way to keep someone off feeds, made sense, then: “let’s go ahead and build this out in app on our server. I don’t think the person should be told … I think for the moderator controls, I think it should still be in web and iOS.”** Built as asked, on our own server and index rather than a labeller (`docs/MODERATION.md` §4 is the design, D-66 the decision and its defaults). **What it is**: a moderator is a DID in the backend's `MODERATOR_DIDS`; the session only says so to draw the controls, and `/moderation/review` checks the list on every call. Three actions, each undone the same way, and Dismiss: hide one record for everyone, keep an account off feeds, stop showing an account. The items are under Report in every More menu that carries it, and a Moderation page in Settings (Reports by subject, Hidden, Log) is drawn only for a moderator. **Enforced in the index** (`sql/038`), in the read rules of sixteen tables, so every client honours it; a page read straight from someone's host and a link preview ask the index first, and a failed answer is never read as “not hidden”. **The person isn't told**, and nothing asks the index about the viewer's own account. **Defaults the owner may change** (D-66's list): one level per account; acting closes the reports about the thing; everyone else is told “It was hidden by a moderator.”; link previews fail closed while the index doesn't answer; deleting your data keeps a hide, a limit or a stop that still stands as one mark. **An independent review of the first build found ten faults, all mended and each held by a check** (among them: the two short addresses asked the index with a handle, which never matches; a list's filter compared a record with a word; a moderator's page went by the older of two answers; `docs/ios/web-faults.md` has those three). Two findings are accepted and written down (`docs/MODERATION.md`, Honest limits): “kept off feeds” can be worked out from the index by someone who reads it directly, and other people's XP reads a little lower while a hide or a stop stands. **Nothing is on.** `sql/038` was run only in PGlite and is not applied; no moderator is named. Turning it on is P40.4, the owner's, in this order (`docs/SETUP.md` §9b): deploy this, apply `038`, keep `trackerapp_private` out of the API's Exposed schemas, set `MODERATOR_DIDS`, Redeploy the backend. Until `038` is in, the apps ask each new view once, find it missing and read what they read before (one extra request a page load, then none for five minutes). **iOS**: the agent that wrote it ran out of credits part way through its second pass; the session finished it (four tests it hadn't written, its log corrected) and read its spec, `port/28-moderation.md`. Only TrackerKit was built and tested; **the app was only parsed and has never been built, run or seen with this**. **Checked**, over the last merge with `main`: `cd backend && npm run check` (check-moderation-sql 205, check-moderation 120, check-account-sql 760); `check-moderation` 43, `check-feedback` 181, `check-names`, `check-shell`, `check-preview-social`, `check-page-reads`, `check-link-previews`, `check-you`, `check-friends`, `check-account-deletion`, `check-terms`, `check-build`, `check-controls`, `check-tokens`, `check-selectors`, `main`'s `check-challenge-board` (14, with the backend's PGlite) and the rest this touched, all passing; the harness's `--all --moderator` and `--all --moderated "stop:Jonas,limit:Sam,hide:detail:Mira/Run,hide:activity:Mira"`, 90 routes each with no failure, and the moderator's pages read in both themes and sizes; TrackerKit's whole suite on Linux, 6,369 tests in 526 suites: `TypedNumberTests`' four Linux-only issues, and 36 in `LexiconFixtureTests` and `LensRoundTripTests` that are `main`'s lexicons' (30 fail on `main` alone just the same, `6dabc01a`: `tile`, D-58, and `precision`, D-54, have no place in the iOS model's tables yet; six more came with D-64's `timeFormat` on the two settings lexicons, which this branch doesn't touch), none of them this work's; the exporters run, nothing left to write. **Not checked**: anything against production or a real account; a real moderator acting; the iOS app on a simulator or a device. **Numbers**: written as D-49, Phase 24 and spec §10.53, then D-52, D-53, D-54, D-55, D-59, D-61, D-64 and D-65, and renumbered each time `main` took them while this was open (`main` was merged eighteen times); it is D-66, Phase 40, spec §10.78 and iOS C-325 to C-329, and its migration, written as `sql/036`, is `sql/038`, since `main` has a 036 and a 037 of its own. **Met while merging**: `main`'s ranked challenge board is read through the board's moderated view, and `check-page-reads` is held to that with a case for an index without the view; `main`'s consistency pass took `.column` out of Settings' styles, so the Moderation page wears `ui/SubColumn`; `main`'s feed lets go of your own deleted check-in at once, so the feed's rows pass that rule and the moderator's both (`hooks/useFriendsFeed.js`); a fresh checkout needs `npm install` for `@vercel/analytics` before the harness boots the app. **`main`'s `sql/036`** (D-57) makes the challenge leaderboard again with a `measure` column and is applied to production, so this migration is `038` and goes in after it: the board's view is made over 036's leaderboard (its `b.*` carries `measure`), the web and link previews ask `measure` through the view with the leaderboard as the fallback, and once 038 is in a re-run of 036 is refused while the view stands (drop the view, run 036, run 038 again: both headers and `docs/SETUP.md` §9b say so, and `check-challenge-board` and `check-account-sql` do it). **`main`'s admins** (D-55, `/settings/access`) are a list in the database; moderators stay the backend's `MODERATOR_DIDS`, two lists kept apart on purpose until the owner says they are one. **`main`'s profile, which shows its parts as they come** (P22.13): nothing of theirs is read until the block read and the moderation read have both answered (`useUserProfile`'s `open`); the tiles' new light read (`feedService.loadRecentEntries`) goes through the profile's own view as its check-ins do, so someone kept off feeds still has their tiles; a stopped account's followers and following lists name nobody either; `check-bsky-graph` and `check-services` are held to the profile's views, with and without `sql/038`. **`main`'s feedback board (D-61) reports through the same private sheet**, so a report about feedback is in the moderators' queue, and its record is userinput.app's, which the index never holds: Hide for everyone isn't offered for another app's record and the endpoint refuses one (400 `not_indexed`), the queue says "Feedback by …", and its sheet says where it is hidden and opens it (D-66's detail 11, `docs/MODERATION.md` "Feedback"; the same in the iOS core, with its fixture). **`main`'s You as your profile (D-63)**: Settings' rows are on Settings alone now, so the Moderation row lost its switch, and the moderator's line about what stands sits under the handle in the head every profile shares. Search and commands doesn't list the Moderation page (P40.5). Next: P40.4, the owner's. |
| 2027-01-01 | #268, claude/vibrant-hawking-29hqxv | P19.5: every link the app gives is a page's own address | **The owner, after P19.4: "yes lets update all links then merge".** Invites are `ethogram.app/?ref=<handle>`; a challenge is `/challenge/<did>/<rkey>`, the address the app shows for it (its link named the record's permalink before); a chart is its tracker's page; a board and a check-in's summary are your profile. Each keeps `?ref=`, so a sign-up is still credited, and carries nothing else: a title, a figure or a route no longer rides in a link. **A post on Bluesky looks the same**, since it carries its own title and picture (`/api/og?kind=…`, unchanged). **Different when pasted**: an invite shows the app's own card, not "Join @… on Ethogram". `og.js#shareUrl` and the iOS app's `AppLinks.shareURL` are gone; `api/share.js` stays for the links already out there, and the iOS app still reads one. **Checked**: `check-link-previews` (a new check: each of these links carries `ref` alone, doesn't go through `/s`, and opens a page with the card its page has), `check-sharing`, `check-social-models`, `check-sync`, `check-names`, `check-shell`, `check-you`, `check-friends`, `check-groups`, `check-insights`, `check-goal-pace`, `check-referrals`, `check-page-reads`, `check-preview-social` and a build. iOS: the core built and its suite run on Linux; every sharing test passes, and the 40 issues it has are the four `TypedNumberTests` ones Linux always has and 36 about lexicon keys `main` has without Swift beside them (I-155, I-158, I-159, I-163); the app itself only parsed. **Not checked**: the links deployed, or one pasted into a real service. |
| 2027-01-01 | claude/vibrant-hawking-29hqxv | P19.4: Share on a profile gives its own address | **The owner, with the link Share gave them (`/s?kind=profile&title=…&to=…&ref=…`): "the url is ridiculous and also og image isn't showing any of the trackers i have … should be ethogram.app/profile/dame.is".** One cause: Share still made a `/s` link, whose card is drawn from the link's words alone, though a profile's own address has had a card with its trackers since P19.1. `friends/share.js#profileLink` is that address now, on You, on anyone's profile and signed out, and `ShareActions.profileLink` in the iOS app (parsed only). **It carries no referral code**, as the owner wrote it, so only the invite link credits a sign-up. Old `/s` links still work. **Checked**: a new group in `check-link-previews` (31), `check-shell`, `check-sharing`, `check-referrals`, `check-you`, `check-friends`, `check-names`, `check-page-reads`, the build; Share pressed on You and on a friend's page in the harness; and on the live site, as a link reader, the owner's real address answers with its own tags and a card with four trackers and their face. **Not changed** in this part: invites, challenges, boards and posts (P19.5, the row above). |
| 2027-01-01 | #263, claude/happy-bell-9ngid9 | P38.1: times 12-hour, and a Time format setting (web) | **The owner, with a phone shot of Notifications reading "New · 16:47": "i think time should default to be formatted in 12 hour time rather than 24. and be based on their time zone and a setting to change this optionally".** **Found**: four functions wrote a time, each 24-hour, all already on the device's own clock, so the zone needed nothing. **Built** (D-64, spec §10.74): one module, `utils/timeOfDay.js`, read by every screen; 12-hour until the account picks; the pick kept as the theme is, private where it can be. **Two faults caught on the way**, both in the change itself: a number was first taken as minutes where Notifications passes milliseconds, and a notification with no time would have shown one. `useNextCheckin`'s memo, which words a time, wasn't keyed on the reader; it is. The checks whose cases spell times out are pinned to 24-hour, and `check-time-format` runs each surface both ways. Merged over #252 the same day, whose new lines on a friend's card print times: they follow the setting too. Seen in the harness, phone and desktop, both themes; not on a device or with a real account. The `TrackerKit` lexicon tests fail on `main` already for fields the app doesn't read (`precision`, `tile`, …), and `timeFormat` joins them (I-163). |
| 2027-01-01 | #267, claude/intelligent-meitner-f6u25w | P22.15 | **A page open across a deployment keeps its screens** (owner: yes to keeping the files of earlier builds, and "we should make updates to the app smoother": the rest of that is being designed, and comes next). Two faults behind "This page didn't load", the second found by the reader of the first's fix. **(1) Gone at once**: each deployment held only its own build's files, so a page still open on the one before lost every screen it hadn't loaded. This is why the phone's stylesheet failed, which #257 left as not known: Vercel's request log has `NewArea-D0uoWYFv.css` answered until 18:33 UTC and nine 404s for it between 18:30 and 18:40 from the deployment that renamed it (#238); 40 to 45 such 404s that day, minutes after each merge, from phone and home networks. Now a build also carries what the builds of up to two days before had, 60 MB at most, handed on in `node_modules/.cache` by Vercel's build cache. **(2) Kept for good**: `items-*.js`, which every screen with a More menu loads, lists the files the report sheet needs, and Vite writes that list after the file has its name; the entry's name never changes, so a change to the page's own stylesheet changed the file and not its name. `items-BFtzZa8Z.js` went out with four different contents that day. A device with the app kept the first it saw, and wherever a Report item was drawn asked for a stylesheet long gone (`index-B6f-oUKq.css`, 404 after each of four later deployments); since #257 no screen not yet loaded opens after that until a reload, and the next launch has the same file. Made again in Chromium over two real builds: the next screen is an error and a reload; with the fix, nothing is asked for that isn't there, on a device that holds the old file too, which gets a new name once. With (1)'s fix alone it would have been worse: the old stylesheet would have loaded over the new one. **Checked**: `check-build` changes the stylesheet and builds again (two files to fetch, and no file with its name and other bytes), and five of the day's merges built with the fix, every pair compared; three builds deployed one over another and every way the folder handed on can come back spoiled; Vercel's own code for what its cache keeps, read and run by the second reader. **Only a deployment can show** that Vercel hands the folder on: the build's log says "Files of earlier builds: n carried", 0 in the first and not in the next. **Not checked**: Safari, a phone. |
| 2027-01-01 | #262, claude/adoring-cerf-7gh4lc | P36.1: what a friend logged opens as a sheet (web) | **The owner: "i think ideally when tapping on a tracker or log in the friends feeds it would open as a sheet maybe with the tracker's details? maybe also the comments and stuff and a track this too option?"** Built as asked (D-62; spec §6 "What a friend logged", §10.72): a chip, a note or a route on a friend's card opens `LoggedSheet.jsx`; a card still has one like and one thread, so each sheet over it shows the same ones and says "Replies to this check-in". **Changed beside it**: Track this too and its line are one file shared with Discover's sheet; replies you post are heard by every thread of the same entry (`useThread.js`), since a card's can be open under it and in the sheet at once; pulling down inside a sheet no longer refreshes the feed. **Checked**: every check script, `check-controls` (322), and the harness in both themes and sizes with `--axe` and `--focus-walk`: a run with a note, a total of two sessions, a form with a private column, a route, a yes, a limited thread, your own, signed out, 320px; a like, a reply and a copy each pressed through. Merged over #252, whose card this opens from, and over #259 and #261. **Not seen**: a real friend's card, a real phone. **Numbers**: I-161 is #260's, and #258 needs another; D-62 and Phase 36, since #256 and #260 merged first with the two before. Merged over #264: your own cards on You open the same sheet. iOS: nothing carried (I-162). |
| 2027-01-01 | claude/adoring-thompson-tmofhr (after #260) | P35.4 | **The owner made the board at userinput.app** (“it's made”, with its address) rather than with Set up feedback, so the deployed app, which looked at a key of its own, still said “Feedback isn’t open yet”. `FEEDBACK_SPACE_RKEY` is now that record's key, `3n63bh3nzgg2q`. The record has no tags, so the app offers its own three kinds; its one `member` record names a moderator. **Checked**: the record and the member record read from the owner's host, and the app's own `readSpace`, `readModeration` and `readBoardPage` run against them (the board, three kinds, the owner and one moderator, no feedback yet); that host allows a browser at `https://ethogram.app`; `check-feedback` 181, `check-names`, `check-shell`, `check-palette`; `--feedback empty` is what it shows now. **Not checked**: the deployed app over it, and any write from this app (P35.5). |
| 2027-01-01 | #264, claude/elegant-hamilton-gc1ia1 | P37.1 | **You is your profile** (owner: "currently when you click the you tab, you don't get to see what your profile and feed looks like, it's mostly settings"). You had a head, a level card and some twenty settings rows, and your own address led to it, so nobody could see their own profile. It is now a profile pointed at yourself: Trackers, Check-ins and Badges, with Settings and the bell beside the picture. Your check-ins come from the device, so they are there at once and offline, and the index adds the likes and replies. Someone else's profile is drawn by the same pieces and, shot before and after on one base, is the same to the pixel. Five source assertions in `check-you`, `check-terms` and `check-full-access` held that a row was "Settings only" by a flag that is gone; they now hold that You draws no settings row at all. **Checked**: every check script, the screens in both themes and sizes, loading, failed, offline, with no trackers, with private spaces, the index failing, as a supporter and with the free limits, axe and a Tab walk. **Not checked**: Safari, a phone, a real account. **To know**: Settings' rows are one press further than they were; opening on Check-ins rather than Trackers is one word (spec §10.73). |
| 2027-01-01 | #260, claude/adoring-thompson-tmofhr | P35.1 to P35.3 (D-61; web) | **A feedback board** (the owner: “I'd like to add a user feedback and bug reporting area and suggestions box … similar to what we have in Anisota, in that you can use those lexicons to submit feedback and bugs and such, and upvote on issues or leave comments, and I can go in and flag them and change the status of them really easily”, then “get this one merged”). `/feedback` from Settings' new Feedback row and Search and commands: send a bug, a suggestion or a question, vote, reply; the owner and the moderators the owner names set a status from the board's own rows (one tap, Undo), or with a note, and pin, hide and close replies. **The records are userinput.app's** (`app.userinput.*`, as Anisota uses them), each in its author's repo and the board in `ethogram.app`'s: no lexicon, table or server of ours, nothing kept on the device. Read through Microcosm's Constellation and Slingshot, your own from your own host, the moderators' from theirs (never an index, so a stranger's status counts for nothing). **Sign-in doesn't ask for it**: the nine collections are an integration, asked for by step-up at the first write. The privacy policy has three new lines (`POLICY_DATE` and `TERMS_VERSION` as they were) and Delete account's page says feedback stays. Architecture rule 25; `docs/FEEDBACK.md`. **Checked**: `check-feedback` (new, 181: the model, every record against the nine lexicons, the store over fake hosts), `check-oauth-scopes` (174), `check-shell` (1346), `check-palette` (270), `check-preview-social` (103), `check-account-deletion`, `check-you`, `check-visits`, `check-terms`, `check-moderation`, `check-names`, `check-tokens`, `check-selectors`, `check-build`, `check-link-previews`, `check-welcome`, the backend's `npm run check`; the harness's new `--feedback [mode]` on the board, an item, the form, the moderator's and owner's sheets, the Allow sheet and every state, read in both sizes and themes; `--all` (87 shots, no problems, its three new rows on their screens); the production build (`/app.js` 1.5 kB larger, the feature in its own chunks). **Against the real services**: the app's own reads (`readBoardPage`, `readCounts`, `readReplies`) run from Node over Anisota's public board on the real Constellation and Slingshot (a page of 40 pieces of feedback, their counts, a thread of 2, the next page), a missing record read as missing, and both services allowing a browser at `https://ethogram.app`. **Not checked**: no real record has been written, and no real host has been asked to allow these collections (P35.5). **The owner's, before anyone can use it** (P35.4): the backend deployed, then `ethogram.app` signed in once to press Set up feedback and add moderators. **Numbers**: `main` gave D-54 to D-60, Phases 29 to 34, rules 23 and 24, spec §10.60 to §10.70 and I-155 to I-160 to other work while this was open (it was merged with `main` four times, twice renumbered), so it is D-61, Phase 35, rule 25, §10.71 and I-161. **Open** (spec §10.71): no notification when your feedback gets a status or a reply, no way in from a phone's Home, hidden means hidden in this app only, and every numbered detail of D-61 is a default. Not in the iOS app (I-161). |
| 2027-01-01 | #256, claude/great-archimedes-ggb1vg | P34.1 to P34.4: the ideas (D-60; web and iOS) | **The owner: update the tracker ideas on first run and under each kind in New tracker so they show what the app does, are richer, come in more groups, and many default to a goal for the year; maybe a chip shows a second line, or a tap previews it.** No details were given, so everything is a default recorded as D-60 for the owner to change. **The catalogue** (`constants/onboardingPresets.js`) went from 77 presets in 15 groups to 159 in 23, using every kind of tracker; no name carries a target. **A goal for the year** (35 presets) is D-30's pace goal, built on the day the tracker is made: a total by 31 December, planned from today, its target the share of the year's figure the rest of the year asks for, rounded in the maker's own unit; in December it runs to the end of next year (`utils/yearGoal.js`, `utils/presetGoal.js`, new). **First run**: the fifteen chips are catalogue presets, each with a second line (`ui/ChipToggle`'s `sub`, `utils/presetNotes.js`); More ideas is the groups as chips; the last step says under each pick what will be made. **New tracker** lists the ideas of the kind picked, five then Show n more. An area template ticks a starter few; therapy, vitamins and smoking words ask who can see them (D-35). **Checked**: `check-presets` (new, 2236), every other check script, `check-build`, `check-sync`, `check-tokens`, `check-selectors`, `check-controls`; first run and New tracker shot in both themes and sizes, axe and a Tab walk clean. **iOS** (C-324): the core ported and held to the web by `ideas.json`, its suite passing on Linux but for the four known `TypedNumberTests` issues; the screens written and only parsed, never built or seen (P34.6). `main` moved 170 commits meanwhile, in four stretches, and took D-52 to D-59 and Phases 27 to 33, so this was renumbered three times (from D-52, then D-58, then D-59) and merged over it each time; every web check was run again over the first three merges and passed (`check-build` failing once beside two other builds and passing alone), and over the fourth the ones nearest this change and `check-build`; the backend's `npm run check` was not run; the Swift suite was run over the first two merges and has 30 issues that are `main`'s own, the lexicons' `precision` from D-54 and `tile` from D-58 having no Swift lens yet (iOS I-155 and I-159), and was not run over the last two. **Left**: the owner's read of the lists and figures (P34.5); a small yearly figure made late in the year reads "1 outings in all" (D-60). |
| 2027-01-01 | #257, claude/dazzling-tesla-qecnng | P7.17, P28.4 | **The owner, with three phone shots of Trackers grouped by check-in**: the board with Walk, Films and Books under one big "Not in a check-in" flush on the tiles ("there's not enough padding or like gap between the trackers and that header. But I don't even know if we need a header for not in a check-in"), and "Something went wrong. This page didn't load" ("when I click refresh, it still isn't loading. But then if I go to home and then back to trackers, it appears, but then if I refresh, it sometimes goes away again"). **Both shots are one fault, made again here**: against a production build of the `main` that was live, with the Trackers stylesheet (`assets/NewArea-….css`, which only the Board and Insights chunks ask for) failing, a cold `/trackers/board` is that error page, and Home first, then Trackers, is the board drawn with none of its own styles, the heading on the tiles and the two selects packed left, as in the shot. Why: Vite's loader in `/app.js` asks for a chunk's stylesheets beside its module and never asks twice for a file on one page, and `preloadScreens` swallows a failure, so the screen's own import later resolved with the module alone. And a 404 under `/assets/` carries `max-age=600` (`vercel.json`; Vercel sends a 404 with the file's header), which Chromium was seen to keep and reuse across reloads, so Reload couldn't clear it. **Not known: why the phone's stylesheet failed.** Four deployments went out in the 45 minutes before the shots, #238 among them (it edited a comment in `Trackers.module.css`, which renamed that stylesheet), so a phone between builds keeping a 404 fits, but nothing on the phone was read. **The repair** (`utils/chunkFiles.js#loadChunk`, through which every screen, every app-wide sheet and the warmed report sheet now load): a stylesheet that failed is fetched with `cache: 'reload'`, which replaces what the browser kept, linked again beside the failed link (which stays: Vite's promise on a removed link would never settle), at `?again=1` where that fails too, and the import made once more; a module the failure names the same way; and no chunk is taken while a stylesheet the page asked for is missing (each tried again first, at most every 5 s), so nothing is drawn unstyled. A link that got a 404 has an EMPTY `sheet` in Chromium, so "loaded" is a sheet with rules. **The heading** (P28.4, spec §10.68; iOS C-323): with the stylesheet it has its 10px gap, and it is left out where it is the only group (check-ins that ask no live tracker), as it was with no check-ins. **Checked**: `check-shell` (a page with Vite's loader imitated: 10 groups; six deliberate breaks each failed it), `check-build` (the built loader's words; one deliberate break failed it), `check-trackers`; a production build in Chromium behind the new `scripts/preview/serve-built.mjs` (a 404 the browser kept: the board, styled, no reload, cold and after loading ahead; a file the server lacks: the error page after one reload, never an unstyled screen); the heading shot in both themes and sizes, alone and under check-in groups; the iOS package's suite on Linux (with `main` merged in it has 30 more issues, in `LexiconFixtureTests` and `LensRoundTripTests`, which fail without this change too, as #255's session found: the lexicons' new keys, `precision` and `tile` among them, have no place in the Swift lenses yet; `docs/ios/README.md`'s log). The harness has `--ahead` (a run with steps holds the other screens' code off, which is why no harness run had met this). **Not checked**: Safari (no WebKit here; its cache and its `sheet` after a 404 are unknown), a real phone, the deployed site. **Left** (P7.18): Safari's module failure names no file; the worker's install still fails on a kept 404 for its ten minutes; a sheet that failed to open stays failed until a reload. |
| 2027-01-01 | claude/new-artists-albums-suggestions | P20.6, P20.7: New artists and New albums, suggested from the plays (D-45 §11; web) | **The owner, with a phone shot of New tracker's From your other apps offering "Songs played · 31 in the last 7 days · teal.fm": "is the teal and rocksky music tracking detection, could that suggest or work easily with tracking unique artists listened to? or albums? and such?"; then, to what was found, "Build it".** What was found first, by reading: the counter already counts new values (`metric: 'distinct'`, the form's "How many new ones", `deriveEntries`), a path reads through a play's list of artists since 2026-12-31, and More ideas already had "Discover 100 new artists" over `fm.teal.feed.play`; only the suggestion was missing, which D-45 had left to be settled ("Artists, albums, genres") and P20.6 to be asked. **Two more entries in `APP_SUGGESTIONS`**, New artists (🎧) and New albums (💿), after Articles published, over the three collections Songs played reads and no request more (`suggestionReads` is unchanged). An entry has a `metric` now and a source a `field`: `artists.artistName` and `releaseName` in teal.fm's plays, in both collections, `artist` and `album` in Rocksky's scrobbles. **Names, not MusicBrainz ids**: `deriveEntries` itself was run over the owner's 400 newest plays as the public network gives them (23 November to 1 January), by name and by id: 57 of those plays carry no id, so a count by id drops their artists, and five albums had two editions' ids under one name; Rocksky's published lexicon and about thirty scrobbles of three accounts show an artist's id only sometimes and no album's. **A row's figure is the different names played in its window** ("12 played in the last 7 days · teal.fm"; over those plays Songs played's figure came out as the owner's shot has it, 31), worked out by the tracker's own counting over the window's records (`differentIn`); not the new ones, which three pages can't tell. `trackedSuggestion` goes by the way of counting and, for new values, the field (`countsAs`; a play's old `artistName` read as the path it meant), so Songs played and New artists don't take each other away and a tracker made from "Discover 100 new artists" takes New artists away; `sameIdea` leaves that idea out of More ideas while the row is offered (`IdeasStep.jsx`). First run starts each with its last 30 days, as Songs played; New tracker's row fills the way of counting and the field (`draftWithSuggestion` as it was). No lexicon, SQL, server or consumer change; `utils/connection.js`, `connectionService.js` and the store are untouched, so `COUNTED_AS` stays 1. Checks: `check-app-suggestions` 268 (was 193: the catalogue's fields; a new group for the two rows, their figure, the older collection and Rocksky, plays with no album or artist, what the tracker then counts day by day and inside 30 days, what is already counted each way, `sameIdea`, first run's items and New tracker's draft), `check-welcome` 724, `check-tracker-form` 1582, `check-tracker-models` 1446, and `check-glyphs` 37; of the 58 check scripts 32 run without the project's packages and pass as on `main`, and the rest (`check-connection`, `check-names`, `check-shell` among them) and `npm run build` were **not run**: nothing was installed in the session. In the build's place the whole web app was bundled from `src/main.jsx` with Bun 1.4.5, every package left outside (854 modules; it stops at a name a file doesn't export, tried), which is not Vite's build: a branch gets no build on GitHub here, so the first real one is production's, at the merge. `ios/Tools/export-trackerkit-data.mjs` was run and wrote nothing (143 files: the first-run oracle's plays name no artist or album). **Not seen in a browser**, in first run or New tracker, and not run signed in. **Not in the iOS app** (P20.8, iOS spec 00's I-200; no Swift changed). Open (D-45, "What this doesn't settle"): how many different artists a week held, which is another way of counting; genres; Rocksky's own `app.rocksky.artist` and `app.rocksky.album` lists; ids where a play has them. **Beside the open pull requests**: #256 (the bigger catalogue of ideas) renames that idea "New artists" and rewrites the same filter line in `IdeasStep.jsx` with `sameLabel`; whichever merges second takes `sameIdea` there, a one-line mend, and the check builds its idea from `PRESETS` so either name passes. **#256 merged first**: its `offered` filter, over the first ideas and More ideas alike, asks `sameIdea`, and the idea, now "New artists" with a yearly goal, is left out by its name and by what it counts (over that merge `check-app-suggestions` 268, `check-welcome` 746, `check-tracker-form` 1839, `check-tracker-models` 6146, `check-trackers` 967 and `check-glyphs` pass, the exporter wrote nothing, 145 files, and the app bundles). #257 and #227 share only the logs. **Merged with main the same day** (#252 and #255): it conflicted only where both added an entry (this log, iOS spec 00's front matter and the iOS README's log), and `main` had taken no new question. Over the merge `check-app-suggestions` (268), `check-welcome`, `check-tracker-form`, `check-tracker-models` and `check-glyphs` pass and the exporter wrote nothing (144 files). Merged with main again after #259, #261 and #257 (this log each time, and with #257 the iOS spec's and README's entries too, where `main` took C-323): the same five checks pass, the exporter wrote nothing, and the app bundles as before. The question here is I-200, taken clear of the open pull requests. **After #266** (every unit the app writes has its singular): `unitFor` takes a count of new values too, and the three music sources' `units` have `artists` and `albums`, so one reads "1 artist" and not "1 artists"; `check-connection` asks it of every suggestion and idea by its own way of counting, and was run with a stand-in for esbuild (296 of 297: the mark of the counting code needs the real one, and came out the same as `main`'s run the same way). |
| 2027-01-01 | #261, claude/intelligent-meitner-f6u25w | P22.14 | **Speed, the third round, part two: the small waits** (owner: the same). Built by one, read by another and then by a third, on the day's `main`. Deleting a tracker with years of logs was a request an entry, four minutes with the app open for a thousand of them, and is now 200 to a request and under 3 s; a picture goes up as it is, a quarter less to send; a press in a long import, an emoji search, a custom board and a shelf of a thousand books each redraw what changed or is in reach. **Found and mended before it shipped**: a request of many writes didn't take each record's turn as #223 has every single one do, so days cleared in one tab and logged again in another were lost from the account (`tabTurn.js#takeTurns`, a case in `check-sync` that fails without it); and the tracker's delete and its entries' were queued in two writes, so a page closed between them left entries nothing deletes, on `main` too. **Checked**: every check script, the backend's, about 1,100 made-up stories of use with faults and two tabs (the one that ended wrong does on `main` as well, Known gaps), and the changed screens before and after in both themes and sizes. **Not checked**: Safari, a phone, a real host taking 200 writes at once, and Vercel handing over a picture's bytes (if it doesn't, the app sends it the old way). **iOS**: nothing breaks; `deleteTracker` there still queues in two writes (`docs/performance.md`, What is left). |
| 2027-01-01 | #259, claude/intelligent-meitner-f6u25w | P22.13 | **Speed, the third round, a part at a time: what a page shows of other people** (owner: once the reviewers finish, merge it and start the next fixes). Built, read by one reviewer and then another, and brought onto the day's `main` twice, whose new challenge boards, Bluesky follows and "isn't here yet" meet it in four files that decide blocks. Someone's profile has its tiles in 0.25 s where it took 0.61, Home's friends are there with the page on coming back to it (7 reads to 2), Friends opens with 11 reads rather than 19, someone else's tracker with ten years of entries reads in 1.6 s rather than 6 and their next one at once, and Groups asks for nothing twice. **Found and mended, and on `main` before this**: a public challenge's board, the leaderboard, Discover, Starting soon and "You follow them on Bluesky" named people before it was known who had blocked you, and went on naming them when that read failed. Now nobody is named until it has answered, and a list whose block read failed says it didn't load (`hooks/useChallengeBlocks.js`). **To know**: someone who blocks you while you are in the app can still be shown to you for up to two minutes (docs/MODERATION.md). **Checked**: every check script, the screens before and after in both themes and sizes, and the new queries' columns against the real index, asked for no rows. **Not checked**: Safari, a phone, a real second account blocking you. |
| 2027-01-01 | #255, claude/modest-ride-4bjyku | Finding people asks typeahead.waow.tech first (web, iOS core) | **The owner, passing on a friend's suggestion: "Maybe we could switch out type ahead to use this non-Blue Sky API one and have it fall back to the Blue Sky one."** Every search for a person (the sign-in's field, Find people, invites and group members, Search and commands) goes through `bskyService.js#searchActorsTypeahead`, so that is where it changed: it asks the hosts of `appViewService.js#peopleSearchHosts` in turn, `typeahead.waow.tech` (an index of every Atmosphere account that answers Bluesky's own method, with hidden and taken-down accounts left out) and then Bluesky, where the first fails, hasn't answered in two seconds or finds nobody. One that failed rests for a minute, and "Couldn’t search" is said only when neither answered. An AppView chosen on the device is asked alone (data-map §3.7). The privacy policy names the service (what is typed and the IP address reach it), under January 3, the date the day's other changes gave it. iOS has the same in TrackerKit (iOS spec 00's front matter; `BskyFriendsServiceTests`). `check-services` holds the order and every way to fail; the harness's fake network answers both hosts. **Not seen**: a real answer from either host, which this session's network refuses; the service was read in its source and docs. **For the owner**: whether "on Bluesky" in the search's words should say the Atmosphere now (spec §10.53), and whether the iOS app should name itself to the index (`X-Client`), as its docs ask of native apps. |
| 2027-01-01 | #247, claude/adoring-hopper-8p2qbe | P7.11: the consistency pass's Low findings (web) | **The owner, once #226 was merged: “merge, then proceed with the 22 low findings”.** All 22 are answered (spec §10.66 has each and what it departs from). **Contrast**: C3 the check-in hero's edge in dark (`--checkin-ring`), C4 an ink dot on a notification not seen yet, beside `New`, C5 a secondary button on a sunken card takes an outline (`Button.module.css`'s `--fill-ring`, `Empty.module.css`). **Layout**: L4 a form's labels, hints and errors start 6px in, on one edge (`Field`, `TextArea`, `ChipRadio`, `Checkbox`, `ChoiceCard` and the screens' own labels); L5 a desktop tracker page's Log row spans its column under 1150px (a container query in `Tracker.module.css`) and a session's hours stay together in History; L6 a row's two-line title breaks evenly and a line of parts wraps between them, no dot left at a line's end (the new `ui/DotLine`, in `ListRow`, `ChallengeLine`, Groups' cards and History); L7 Trackers' board leaves no hole beside a wide tile (`ui/Board`'s `dense`); L8 at 320px a tile's ring shrinks, the seven swatches fit one row (about 39px each there) and Home's greeting has a row of its own under 360px; L9 the landing's foot; L10 Trackers' search keeps its placeholder whole (204px at least); L11 New group's form starts where the flows' column does. **Components**: K9 a session's category in the log sheet is the foot's own choices, `timeTracking.js#categoryChoices`, with `No category` (`timeEntry.js#categoryOptions` stays, tested, and is what the iOS sheet lists); K10 first run on a phone has a flow's header (`ui/Progress`, the sync words on their own line, `useSyncFit.js` deleted) and one full-width button; K11 a profile's Share is Following's size and corner; K12 the legal pages' headings are section headings and a sheet's title is always `--fs-sheet`; K13 every empty state has an icon (the three the merge brought or the first scan missed too: an area's, a board's, Home's new card); K15 one outline strength (`IconButton`, `Select`); K16 a bar under every badge still to earn that counts; K17 a tracker foot's second action is always a `Pick` in its colour (`TrackerFoot`, `TimeFoot`, `GameFoot`); K18 Track this too is in the page's foot on a phone and a row under the head on desktop (`RemoteTracker.jsx`). **Structure**: U4 no tab bar on a phone on the pages further in from a page with its own foot (`<main data-tabbar="none">`, `usePageFoot.js#useNoTabBar`, `Page`'s `tabbar`; the clock's strip and a settings page's Save sit at the screen's edge there). **Answered by a rule written down, the drawing left**: which empty state offers an ink button (one a screen, K13's other half), bare and carded checkboxes and their legends (K14), filled on a phone and outlined on desktop (K15's other half), earned badges as cards and the ones to earn as rows (K16's), New group's title with no progress bar (K10's). **Found on the way and mended**: a tab page's title broke a letter a line beside an open inspector between 1000 and 1250px (`PageHeader.module.css`: the header wraps, the title never breaks inside a word). **The owner's to look at**: U4 costs a Back to reach another place from a tracker's History or Settings; the board's fill draws a later tile before the wide one it follows in the list; the swatches at 320px are about 39px, under the app's 44px target though over WCAG 2.5.8's 24px (from 360px nothing changes). Seen and left: the colour sheet at 320px wraps its seven swatches six and one, and `Use this colour` onto two lines. **Checked**, before the merges with main and again after each: every check script but `check-sync` (54 with `check-tokens` and `check-selectors`; 56 over the fourth merge, with #250's `check-field-zoom`, 57 over the fifth, with #248's `check-full-access`, and 59 over the sixth), `check-controls` (322), `check-build` (242, 244 from the third merge), and `--all --social --spaces` in both themes and sizes with `--axe` (324 shots, 332 from the second merge and 336 from the fifth, each on its screen, none with a WCAG A or AA violation); each change shot by itself, the narrow ones at 320px, U4 with `--safe-area` and a clock running. Not seen on a device. **Merged with main seven times** (#235 to #237, then #238 to #242, then #243 to #246, which between them had taken spec §10.57 to §10.61 and the iOS questions I-151 to I-155, then #250 and #251, which took none, then #248 and #244, which took spec §10.62 and §10.63, the ruling C-322 and the questions I-156 and I-157, then #241 and #249, which took §10.64 and §10.65 and the questions I-158 and I-159, then #253 and #254, docs alone): the pass's Low half is **spec §10.66 and iOS question I-160**. **Over the fourth, `check-library` and `check-services` failed on `main` itself**: #251 had `libraryStore.js` import `useMemo` and `BookSheet.jsx` import `Stepper`, and the stand-ins for React and `ui` those two scripts bundle against had neither. Both stand-ins were mended here (255 and 63 pass), and `main` made the same two mends before this merged. One conflict in code, `DesignMetricsTests.swift`, where main had made the same mend; first run's header and foot sit with #240's check-in row, Trackers' search with #238's grouping, and `ui/DotLine` beside #239's `ui/Presence`. #236 added a dependency (`@vercel/analytics`): the harness draws nothing until it is installed (`npm ci`). #242's Beta tag beside the name left first run's progress no room under 380px (at 320px the bar was gone), so there the name gives way and the mark and the tag stay (`Brand`'s `fold`). **iOS**: nothing carried, each is a drawing (iOS spec 00's front matter and I-160, 11 §9 for first run's row); the three exporters wrote nothing; TrackerKit's whole suite passed on Linux but the four `TypedNumberTests` checks that fail there only, until `main`'s D-54 (#245) came in with the third merge: **since then `LexiconFixtureTests` and `LensRoundTripTests` fail too, on `main` itself** (13 issues: the lexicons declare `precision` and the Swift lens tables and `Kinds.allowedKeys` don't know it; this branch changes nothing under `lexicons/` or `ios/Packages`), left for the session that takes up iOS spec 00's I-155; `FirstRunBar.swift`, a comment, was only parsed, and nothing of the app was built. |
| 2027-01-01 | claude/charming-lamport-ownpc8, after #248 | P30.4: full access without paying is live (docs) | At the owner's word, `sql/037` applied to the shared project and the first admin made; what was read back is in `docs/SETUP.md`'s status. No code. Left: P30.6, the owner's look at the page signed in and at an Anisota member's app. |
| 2027-01-01 | claude/wonderful-wozniak-u5g75q | P31.4: `sql/036` applied | Applied to production at the owner's word, as `trackerapp_036_challenge_kinds`. The body there is the file's own; the view has its `measure` column, its four indexes and its grants. No challenge was indexed yet, so its figures were only seen in `check-challenge-board`. Docs only. |
| 2027-01-01 | #249, claude/happy-thompson-3yfb1o | P32.1, P32.2: how a tile is drawn (web) | **The owner, with a phone shot of Films and Books at "0 of 24" over seven empty bars each**: "on the tracker page … or like specifically the board view, you should be able to edit what the default tracker visualization is", and the week's bars make no sense for "a year-long goal and it just started". **Built** (D-58, spec §10.65): a tile whose goal adds up over longer than a week starts as the goal's progress; and Edit on the board turns each tile into a button that offers its pictures (Progress, This week, Last 12 weeks, This year, Just the figure), each the tracker's own tile, kept as `tile` on its record. Where a pick can't be drawn (its goal is gone), the default is drawn and the pick waits. New tracker's preview follows the better start. Two things on the way: `Preview.jsx` and `BoardTile.jsx` each had their own switch from a tile's kind to its chart, now one (`shared/TilePicture.jsx`); and a row tile's `caption` was never drawn. Merging #251 in showed `check-library` and `check-services` failing on `main`: their stand-ins for React and `src/ui/` lacked the `useMemo` and `Stepper` P10.4 uses; mended here. Shot in both themes at phone, desktop and 320px, axe and the focus walk clean. **Not seen**: a real account, Safari, a screen reader. Left for the owner: D-58's numbered details, first of all whether the pick belongs on the tracker (every device has it, and it is public with the record) |
| 2027-01-01 | #244, claude/affectionate-cray-na1suc | P29.1 to P29.3: Bluesky follows from Friends, and a profile that isn't here yet (D-56; web) | **The owner: from Friends, an easier way to bring in your Bluesky follows if you didn't in first run, or to find the people you follow there who are already here ("I don't know exactly how that should work"); counts that only count people who use the app; and a sign on the profile of an account that has never used it.** Decided as D-56, its details defaults. **Friends**: the card read the newest 200 follows through Bluesky's AppView and needed a public tracker; it now reads the whole list as D-36 does (`useBskyGraph`, half an hour kept here) and asks the index who is here (`accountsHere`), so someone here with no public tracker is listed too. On a phone it is one row over the Following feed that opens a sheet of all of them (100 at most); on desktop the rail card with See all. **Follow all** turns on D-36's setting for follows (`friends/followAll.js` → `setBskyGraph`, blocks as they were): one write of `…preferences`, nothing copied, no follow written here or on Bluesky; it is a switch drawn as a button (Following all), with a toast for what the label can't say. Whoever was offered stays listed for the visit, buttons turned. A Following feed with nobody in it says when none of the accounts you follow on Bluesky is here, with Follow them as they join. **Counts**: nothing to change; D-36 already counts only people here, and the harness shows it (`--social --variant bluesky`: 5 following, not 6). **A profile that isn't here yet**: the index having nothing proves nothing, so the page asks the account's own host for the collections in its repo (`friendsService.loadAccountHere`, `describeRepo`, no sign-in; records from before the rename count; no answer says nothing) and, with nothing of theirs found anywhere else, drops the tabs, level and counts for one state: "Greta isn’t on Ethogram yet", what a follow does meanwhile, Invite them (your invite link); signed out, the sentence alone. The tabs hold their loading shapes up to 2.5 s for that answer. `friendsService.loadBskyFollows` removed (the iOS port keeps its own). **Harness**: Greta Lindqvist, on Bluesky and not here (`person:Greta`; the `bluesky` variant's follow of someone elsewhere is of her), and `--variant no-follows`. **Checked**: `check-friends` 86, `check-services` 63, `check-preview-social` 103, `check-bsky-graph`, `check-names`, `check-shell`, `check-page-reads`, `check-you`, `check-social-models`, `check-moderation`, `check-account-deletion`, `check-tokens`, `check-selectors`, `check-build` and the build; the harness's `--all --social`, and the new states in both themes and sizes with `--axe` (no violations; the sheet's Tab walk clean). The iOS exporter carries the harness's new person and variant into the app's sample account (`fixture-people.json`, `fixture-no-follows.json`; `PreviewWorldTests` counts 94 worlds), and TrackerKit's suite passes on Linux (6,257 tests over the merge with `main`, but the four known `TypedNumberTests` issues). Written as D-52, Phase 27, §10.57 and I-152, then as D-54 and D-55, §10.59 to §10.62 and I-154 to I-156: `main` gave each away while it was built and up. **Not checked**: no real account's follows, no real host's `describeRepo`, no real index rows; the time the whole list takes on a phone for someone following thousands. **Open** (spec §10.63): the row and card can't be dismissed; Find people and followers lists don't mark who is here; nothing tells you when someone joins. The iOS app has none of it (P29.4, I-157). |
| 2027-01-01 | #248, claude/charming-lamport-ownpc8 | P30.1 to P30.3: full access without paying (D-55; SQL, server, web, iOS core) | **The owner: "can we make it so that … we can add people to the list of like paid supporters or members that have access to all the features? … easily add like admins, so like my own account to that list, and anyone else that I want to add, and then also be able to … automatically have all active current subscribers to Anisota paid membership given free access to Ethogram?"** Built as two more sources in the union `sql/027` already is. **The list**: a `grant` row per person, `admin` or `member`, written only by `trackerapp_set_access` (the asker checked and the last admin kept, one at a time under a lock); `/admin/access` for the page `/settings/access`. **Anisota**: both apps are in one Supabase project, so a private view reads its `membership_tiers` live; the four tiers are the ones its own server counts. **Two things worth knowing**: the public badge view is open to anyone, so it lists either kind only once the account has used this app; and Anisota can't drop or retype that table while the view stands on it (037's header says what to do). **Words**: nobody who doesn't pay is thanked for paying, offered a plan, or told their support ended; iOS says the same by the same fixture. The privacy policy says the server looks the membership up (`POLICY_DATE` moved, `TERMS_VERSION` not). **Checked**: `check-access` (129, the real SQL over PGlite), the backend's whole `npm run check`, `check-full-access` (67), `check-support`, `check-limits`, `check-referrals`, `check-you`, `check-names`, `check-shell`, `check-visits`, `check-palette`, `check-terms`, `check-account-deletion`, `check-link-previews`, `check-preview-social`, `check-page-reads`, `check-welcome`, `check-sync`, `check-build`, `check-tokens`, `check-selectors`; the harness on the page in both sizes and themes with axe and a Tab walk, and adding, changing, removing, Undo, taking yourself off, the only admin, offline, denied and failed; TrackerKit's suite on Linux. **Not checked**: the live project (037 isn't applied), a real admin, a real member's badge, the iOS sheet on a Mac. **Also**: the harness's `--stripe ended` no longer lists Alex as a supporter in the public view, as the real one wouldn't. **Next**: P30.4, the owner's: `sql/037`, the merge, the first admin, in that order. |
| 2027-01-01 | #241, claude/wonderful-wozniak-u5g75q | P31.1 to P31.3: challenges of nearly any kind, counted with the trackers you have (D-57; web) | **The owner, with shots of New tracker's kinds beside Something new's five: challenges should take more kinds, and connect to the trackers you have.** Twelve kinds, New tracker's editors, Count it with at the start, at joining and later, public trackers in a group, and `sql/036` for the public board. **`sql/036` is not applied** (P31.4). Checked by the scripts (`check-challenge-board` is new: the SQL in PGlite against the app's own figures) and in the harness in both themes and sizes, never with a real account. The `#connection` in the challenge lexicon goes out when this is merged. |
| 2027-01-01 | #241, claude/wonderful-wozniak-u5g75q | A challenge from a tracker that fills itself in (web; iOS core) | **The owner, from a phone shot of Start something together with One of my trackers greyed out: a Books tracker couldn't start a challenge.** `groups.js#sourceTrackers` left out every connected number tracker, though joining with one always worked (`compatibleTrackers`) and D-31 says challenges work for them; someone whose trackers are all connected had the whole card disabled. Now each is listed, Books and Films where they are kept ("Kept in Bookhive"). Seen in the harness (`--variant library`): Books started a challenge, the record's template a plain amount in books and the participant naming the tracker, the standings read from Bookhive, and the button "Add a book" (it read "Add a book: Books"). |
| 2027-01-01 | #266, claude/zealous-einstein-u1200t | P33.4: when an automatic figure was (web, iOS core) | **The owner, with two phone shots of Friends: "it looks like some peoples' activity is coming in without a timestamp? and the order of items in the feed is off maybe?"** **Found**: both were one thing. A tracker that counts itself stamps its entry with its day alone, noon UTC; the card rightly printed no clock for it ("Today") but was still placed at that noon, 07:00 for the owner, so all six such cards sat under a log from 07:23 though they had come in between 13:29 and 16:57. **Built** (spec §10.75): the time the index last heard of a count is what its card says and where it goes, within its own day; a day counted to its end later says the day alone at the top of that day; a person's counts of a day are one card of their own, whose like and replies hang off the same entry whichever was counted last. The new cases fail on the old code. The 16 real rows of the feed, read and put through the old and the new code, give the owner's two shots and then the right order. Shot in the harness before and after, with a friend who has two such trackers; that friend isn't in the fixture. Then, asked whether "Bluesky posts 1 posts" should read "1 post" too: "yes then merge". Your own screens had the rule; the five places that say someone else's figure printed the unit as stored, and the feed's items never said what a tracker counts. The real trackers showed the rule itself had no word for five units the app writes (articles, links, episodes, replies, Rocksky's plays), so your own read "1 articles" too: mended, and `check-connection` holds every suggestion and idea. Not seen deployed; the iOS app's screens were not built. |
| 2027-01-01 | #252, claude/blissful-hypatia-330oz7 | P33.1, P33.2: a card per sitting, a line for each log (web, MCP, iOS core) | **The owner, with a phone shot of a friend's profile: one line of reading had become two. "Is this a glitch? … maybe we need to think through how we show new activity in a person's feed so that it's more granular."** **Found**: two records of one yes in the friend's repo, this app's at 13:43 under the day's rkey and another app's at 14:01 under its own, so both were drawn, in one card stamped with the later time. Un-ticking the day took only the first, and the other brought it back. **Decided** (D-59): four changes, taken whole. **Built**: cards close after 15 quiet minutes; a line with its time for each log of a tracker logged more than once; the same yes with the same note once; `clearDay` and the MCP's `clear_day` take every record of a day. The new cases fail on the old code. Shot with `--social --variant sittings` in both themes and sizes. Not tried on a real account; the iOS app's screens were not built. Found on the way: `check-library` and `check-services` had been failing on `main` since #251, whose `useMemo` and `Stepper` their fakes lacked; both have them now. |
| 2027-01-01 | #251, claude/books-percent-progress | P10.4: a book's place by percent, books in progress on the goal (web) | **The owner, with a phone shot of Books reading "0 of 24 books" over an empty bar and Exit Strategy under Reading now: book tracking "more compatible with not specifying necessarily a current page number", "defaulting to percentages", raised as you read, each "a new entry in your log or something", and the in-progress percentages showing on the goal "somehow".** **Found**: the sheet took On page and Pages only; Bookhive's own `bookProgress` already has `percent` (0 to 100), and the shelf's row already read "35% read" for a record with one. The owner's book held `{ totalPages: 172, updatedAt }`, no page. **Built** (D-31 §7, spec §6): the Reading shelf asks "Keep your place by" Percent or Page; Percent is a Stepper in 5s that keeps a typed figure; a new book and one with no page open by percent, one with a page by page. A percent writes `bookProgress.percent` and `updatedAt`, keeps `totalPages`, and removes `currentPage` only on a switch from Page; unchanged writes nothing. No record is migrated and no lexicon changes. The head (`heroModel`, `ctx.underWay` from `useBooksUnderWay`, the owner's own shelf): the figure stays the books finished; `progress.partial` is what is read of the books in progress (a share of a book each, one with no place adding nothing), drawn by ProgressBar's new `partial` as a lighter stretch under and past the fill, 6px at least, never past the goal; the note adds "1 in progress, 35% read." or "3 in progress.", with no goal too; Films has none. The inspector shows it only from a shelf already read (`load: false`). **Not built**: a log of each update (P10.6: Bookhive keeps only the latest place; a record of our own must be published a day ahead), the iOS app (P10.5), rows, tiles and Home. **Checks**: `check-library` 226 (41 new); `check-goal-pace`, `check-trackers`, `check-tracker-models`, `check-tracker-form`, `check-metrics`, `check-tokens`, `check-field-zoom` pass. The whole app also bundles with the `bun` already on the machine (`bun build src/main.jsx --no-install --packages external`, 843 modules: no syntax error and no import without its export). **Not checked**: in a browser or on a phone (no browser here, and the project's packages aren't installed, so Vite never built it, nothing was shot and the checks needing esbuild or Vite did not run; this branch got no Vercel preview); how Bookhive's own pages show a percent with no page. Every open PR (#227, #241, #244, #247, #248, #249) edits these docs too: keep this row and theirs. |
| 2027-01-01 | #250, claude/no-zoom-on-focus | P7.16: no zoom when a field takes focus (web) | **The owner, with two phone shots of a friend's check-in in Safari: "can we update ethogram so that on mobile when tapping on inputs like replying to a feed item it won't zoom in the screen?"** The second shot showed the page about 7% larger with the reply field focused, cut off at both sides. **The cause**: iOS Safari zooms until a focused field's text reads at 16px, and the reply field is 15px (`--fs-body`; 16/15 is the 7%). **Built** (spec §8): where the main pointer is a finger (`@media (pointer: coarse)`, as `utils/device.js` asks) the reply field (`ui/FeedCard.module.css`) and the small SearchField (`ui/SearchField.module.css`: a connection's "Search your records", and Friends' desktop search on a tablet) are 16px; with a mouse both are 15px as drawn. `ui/AmountInput`'s figure, which shrinks to fit a long number, stops at 16px (some 20 digits on a phone's card). Every other field was 16px or more already (Field, TextArea, NoteInput, the workout form, Select's native control, the big number fields). The viewport tag is as it was: `maximum-scale=1` would stop the zoom and take pinch zoom from Android. `scripts/design/check-field-zoom.mjs` is new: it reads every `<input>`, `<textarea>` and `<select>` in `src/` and the rules that size it, and fails one under 16px on a phone or with no size of its own (13 fields; it fails on main's three). **Not checked**: on an iPhone, or in any browser (none here, and the project's packages aren't installed): the owner's phone is the proof. The iOS app draws its own fields and has no such zoom. |
| 2027-01-01 | #245, claude/amazing-gates-i03e63 | P7.15, P8.8: whole numbers, and how precise a measured tracker is (web) | **The owner: "How do we account for the fact that floats are not allowed … Do we already account for this so that our lexicons don't accidentally save float data or try to?"** Mostly: figures were scaled integers, and the app's forms were found writing none that wasn't. But nothing checked. A fraction, or a figure past 2^53, was shown as saved, refused by the host and taken back, and a `float` in a lexicon passed the lint. **Built** (architecture rule 23): `scale.js#numberFault`, asked by the store before it changes anything (`refuseFigures`) and by the queue for every op; the lint fails a type atproto hasn't got, at any depth; `trackerDraft.js#clamp6` truncates. Found on the way and mended: a connected tracker whose source added up past 2^53 wrote that day, was refused, loaded again and wrote it again, without end; the day is left out now (`COUNTED_AS` stays 1). **Then the owner, from a phone shot of New tracker (Water, Volume, fl oz, "0.0"): "I also need to be able to like control precision of logging entries …"** (D-54): How precise beside a measured unit, for an amount and a form's column, kept as `precision: { unit, places }`, for reading and typing alone; fewer places round the goal, checkpoints, metrics' targets and picks in the form. Spec §6 "Units", §10.61. **Checked**, over the merge with `main`: the 54 quick check scripts (cases added to `check-units`, `check-tracker-form` and `check-you`; `check-whole-numbers` is new), `check-sync` (172), `check-build` (242), `check-preview-social` (102), `check-controls` (322), the backend's before the merge; New tracker, a tracker's settings, page and log sheet and a form shot in both themes and sizes and read, with axe and a Tab walk; `--all` on a phone in light and on desktop in dark. No artboard draws the control. **Left**: nothing to deploy by hand (the push to `main` publishes the two lexicons); the consumer, SQL, backend and MCP need nothing; no real account has saved one yet; iOS reads such a tracker at the unit's own places (iOS spec 00, I-155). |
| 2027-01-01 | #246, claude/confident-turing-57emt8 | Today on a board tile (web; iOS core and views) | **The owner, with a phone shot of the board holding two yes or no trackers**: "0 days running" is confusing ("it makes it sound like they're trackers for running"), a name of two lines needs tighter lines, and the dashed border for today "needs to be finer and more number of dashes. There's only like 4 dashes". **Built** (spec §10.60): the tile says "5 day streak", as the list, Home and its own summary already did, by the goal's cadence (`boardTiles.js#streakPeriod`; a weekly goal's tile had said "days", a monthly one's row "day"), and so do New tracker's preview and the app's own link card; a tile's name is on 17px lines with the head's padding giving back the rest, so a one-line tile didn't move; and today is `ui/DashedOutline`, an SVG rect whose dashes are counted to the box (`ui/dashes.js`, held by `check-trackers`) in place of `2px dashed`, whose dash the browser picks: the day boxes, tonight's bar, a rating not given yet, the week ledger. The gallery's Tiles section holds the owner's two tiles. Carried into the iOS app and its specs (05, 10, 11, 12, 00's front matter): TrackerKit tested on Linux, the views only parsed. **Left**: nobody has seen it in Safari (only Chromium here), and the brand kit's banners still say "days running" (`scripts/brand/banners.mjs`), for the owner. |
| 2027-01-01 | #243, claude/eloquent-shannon-m4ud1j | D-42: the tab's icon (web) | **The owner: "I think we need to update the favicon for the website maybe to have the new logo."** The file has been the new mark since #207 and production serves it; browsers that had seen the dot kept it, since they hold a tab's icon by its address and the address hadn't changed (seen in Chromium: a second visit asks for no icon at all). `index.html`'s icon links now end in `?v=` and the drawing's hash (`vite.config.js#iconMark`), so this change and any later one is fetched at the next visit. And `public/favicon.ico` (16, 32, 48, from `render-icons.mjs`) is new: without it `vercel.json` answered `/favicon.ico` with the app's page. It is left out of the precache. `check-build` holds both. Seen in Chromium over a production build: a profile holding the dot fetched the new SVG, not the `.ico`. Not seen in Safari or Firefox, nor deployed. |
| 2027-01-01 | #242, claude/focused-ride-l2dhyz | A Beta tag (web) | **The owner: "Could we add something to the app and the home page to indicate that this is a beta?"** A `Beta` badge chip beside the name everywhere the web draws it (`screens/auth/Brand.jsx`: the landing, the public bar, the sign-in pages, the terms step, Delete account's pages, first run on a phone; `ui/shell/Sidebar`'s new `stage`), and a line in Settings' About, since a phone signed in never draws the name. One constant, `constants/app.js#APP_STAGE`; `check-you` holds that the name, the tagline and the description never carry it. Spec §7 "Beta". The landing's brand is read out now (it was hidden as decoration). Not in the iOS app, on purpose (`docs/ios/app-review.md`). Shot in both themes and sizes and at 320px, axe clean. Left for the owner: whether a phone should say it somewhere in view while signed in, such as Home's head. |
| 2027-01-01 | #239, claude/brave-faraday-ce7tvm | P7.13: a card that leaves the feed (web) | **The owner, with two phone shots of Friends' All: "When I delete an item in a feed like this, the item doesn't optimistically go away. It should animate away, and the feed should reorder nicely, or yeah, there needs to be some polished animation around that probably."** The second shot showed the card still there under "Entry deleted · Undo", without its More. **The cause**: All lays the index's rows beside the store's own items; the delete took the store's copy at once, and the index's row of the same entry stood on until the delete had been sent, indexed and the feed read again. Taking one off your profile had the same fault. **Built** (spec §3.5, §10.59): your own rows ask the store (`feedItem.js#ownRowGone`): one whose entry this page deleted this session (`state/deletedHere.js`, told by the store's one enqueue, `noteWrites`: a delete adds the record, a put takes it away, in memory only), whose entry the store holds off your profile, or whose tracker is gone or off your profile, is left out whatever the index answers; one the store doesn't hold and didn't delete stays (another device may have logged it). The card leaves in view: `ui/Presence` with `usePresence` over the pure `utils/listPresence.js` keeps a row that left drawn while it fades and its place closes (a one-track grid from `1fr` to `0fr` with the list's gap, 240ms, nothing measured), opens the place for one that arrives among the cards shown or comes back, and moves nothing on a first draw, for a page of older cards, or for a card re-keyed over the same entries (a card with no check-in is keyed by its first entry: it keeps its place in React's list, so focus stays on its More). A closing card is inert and hands focus to the card after it. Under reduced motion the card only fades. **One judgement call the owner should look at**: taking a check-in off your profile now makes its card leave too (D-38: it is off the feeds), so its "Make it public" goes with it where it was the card's only entry, and the toast gained Undo as the way back; before, the card stayed until the feed was read again. **Checked**: `check-friends` 86 (three new: the rule over every case, what was deleted here, the list's rows arriving and leaving), `check-names`, `check-social-models`, `check-preview-social`, `check-account-deletion`, `check-shell`, `check-home`, `check-moderation`, `check-bsky-graph`, `check-link-previews`, `check-tokens`, `check-selectors`, `check-sync`, `check-build`; in the harness with `--social` (Chromium): a delete on a phone in dark with frames at a quarter speed (the card fades, the place closes, the cards under it move up, one `deleteRecord`), then Undo (the place opens, the card returns with its More; a `putRecord`); a card's first entry deleted by keyboard (the card stays, focus on its More); a delete by keyboard on desktop in light (focus on the next card's name); off your profile and its Undo on a phone in light; the same under reduced motion; with no index (a card of one entry, an entry of several, then the last); axe with 0 violations and a 40-stop Tab walk with no problem on the feed as it stands, after a delete's Undo and after Take it off your profile. **Found on `main`**: `check-preview-social` failed there since #236, whose `app/visits.js` is a second caller of `requestIdleCallback` the check's list didn't know; it asks only at the app's own address, never in the harness, and the check is told (102 pass). **Not checked**: Safari, a phone, real index rows, a screen reader; `check-controls` and the whole-route sweep were not run (no primitive in the gallery changed; `Presence` has no gallery section). **Main moved under it** twice: #235's This year and #236's visits before it went up (no conflict; This year had taken I-151), then #237's Home with none to log by hand once it had, which had taken P7.12, spec §10.57 and I-152 and mended the same check the same way (its line kept), and then #238's Trackers by area, which had taken spec §10.58 and the iOS ruling C-320, and then #240's first run, which had taken I-153 and C-321, so **this is P7.13, spec §10.59 and I-154**; conflicts were in docs and that check only, and the checks, the build and the delete in the harness were run again over each merge. **iOS**: not carried (I-154); `export-trackerkit-data.mjs` wrote nothing and no Swift changed. **Next**: P7.14, the owner's. |
| 2027-01-01 | #240, claude/pensive-bohr-v245s2 | First run: who can see a check-in, and Books' reason (web; iOS core and one view) | **The owner sent a phone shot of first run's last step** reached from the empty Trackers list's "Show me ideas", with Books alone: "it doesn't allow me to choose between public, off-profile, or private spaces. And the content here says that the check-ins are public, but I thought we had fixed this recently." Three causes. (1) The step said `PRIVACY_LINE` whenever a time was ticked, and `listPrivacyLine([])` answers it for no check-ins at all: Books counts itself, so no check-in was made, and the line was about nothing. (2) Books and Films are never in a space (D-31), so `whoChoices` gives them two words, with no reason on screen. (3) D-50 made private check-ins, and a check-in's own settings offer Public or A private space, but first run made its check-ins public without asking. **Built.** `firstRun.js#checkinsLine(plan)`: the line only while the step makes a check-in or adds to one, in the words of those. `libraryLockLine(ideas, { spaces })`: "Books can’t go in a private space: it’s kept in Bookhive, where anyone can see it.", once, under the list, only where spaces work. `planCheckins` takes `chosen` and gives each planned check-in `who` and `choices`; `checkinRows`, `checkinsToPick`, `spaceMeans`: where a private check-in can be kept, a row for each check-in the step makes, first in the list (after three picks it was under the fold on a phone), Public or A private space, Public to start; a private pick fixes it (the value with a lock, not a disabled menu: a dimmed Select's face fails contrast); one said private where it can't be kept any more waits for an answer; Finish makes the personal space first for it. **The check-in's own row is this session's reading of D-50's item 3, not the owner's ask in so many words** (decisions D-50, "First run asks too"; spec §10.48): if it isn't wanted, the row, `chosen`, `checkinRows` and `checkinsToPick` go and the other two stay. **iOS**: the same two faults were there; `FirstRun.checkinsLine` and `libraryLockLine` in the package, held by `first-run.json`, and `SetupStepView` (iOS spec 00, C-321); the check-in's row is not carried (I-153: no private check-ins there, I-148). **Checked**: `check-welcome` 724 (42 new; with the line said unconditionally 2 fail, with `chosen` ignored 9), `check-checkin-setup`, `check-app-suggestions`, `check-private-space`, `check-library`, `check-areas`, `check-names`, `check-shell`, `check-tokens`, `check-selectors`, a build; the harness, phone and desktop, both themes, with `--axe` (0 WCAG violations) and a focus walk: Books alone with and without spaces, three picks, the check-in chosen private (`--writes`: `app.ethogram.checkins` only in the personal space, no public one), a private pick locking it, both check-ins, `--spaces early` (no rows), 320px wide; the package's first-run suites on Linux. **Not checked**: no real host, and not the owner's account: the check-in's row shows only where this sign-in can keep a private check-in (`personalKeeps`), and Books' reason only where spaces work, so an account without either sees only the line gone; `SetupStepView.swift` only parsed; the words have had no owner review. The harness README said `--variant first-run --spaces --offline` stops at Finish: since D-50 the launch makes the personal space, so it doesn't (README mended; the step's offline words are shot by nothing now). |
| 2027-01-01 | #238, claude/dazzling-tesla-qecnng | P28.1, P28.2 | **Trackers grouped by area** (the owner: “the trackers page should be grouped by area by default, or like it shouldn’t be grouped by check-in by default”; D-53). The list and the board share one grouping, and it was by check-in unless the address said `?group=folder`. Now it is by area unless the address says `?group=checkin`: `utils/boardGroups.js#groupFrom` and `groupQuery` are the one place that says so, `useTrackersView` goes through them, Group by lists Area first, and `AREAS_PATH` is left as it was (`?group=folder` reads as by area, so links already out keep working). With no areas the list and the board are one group with no heading; a finished check-in's fold is seen only by check-in; the archived fold is at the list's foot either way. **iOS** (C-320): the same default in `TrackersViewState.Grouping`, held to the web's by a new fixture the exporter writes; a scene still keeps its own choice. **Checked**: `check-trackers` (947), `check-shell` (1342), `check-preview-social` (101), `check-names`, `check-palette`, `check-areas`, `check-home`, and after the merge with `main` `check-goal-pace`, `check-visits` and `check-welcome`; the harness on `/trackers` and `/trackers/board` in both groupings, both sizes and themes, read, the plain list's four shots the same bytes as `?group=folder`'s; with both sample areas deleted in a run, one list and one board with no heading; seven runs that pick a grouping and switch views, each ending on the address it should (`--expect-path`); `--all` (332 shots, no problems); the production build; the iOS exporters (one new fixture and its README line, nothing else); TrackerKit's whole suite on Linux (6,256 tests, failing only the four `TypedNumberTests` checks that fail there alone). **Not checked**: the iOS app was never built, and `TrackerTests` and `TrackerUITests` were only parsed (P28.3). **Also**: `check-preview-social` failed on `main` since #236, whose `app/visits.js` asks for idle time where the check named `app/screens.jsx` alone; a commit here mended it, #237 mended it on `main` the same way meanwhile, and the merge took `main`'s. `main` gave D-52 and Phase 27 to visit counting, then spec §10.57 to Home, while this was open, so it was renumbered at each merge. **Open** (spec §10.58): the web doesn't keep a choice of By check-in past the address, so each arrival from the tab bar or the sidebar is by area again. |
| 2027-01-01 | #237, claude/upbeat-goldberg-oy1625 | P7.12: Home with trackers and none to log day by day (web) | **The owner, from two phone shots at 12:51 on 1 January (Trackers' board with one tracker, Books, "0 of 24 books"; Home with "Good afternoon", + Log, the bell and the friends strip, nothing else): "I have one tracker, and when I go to the home page, there's like nothing there. Is that because I haven't logged anything? Should we have an indicator there, or like a placeholder there, like an empty state that has some information about that and then directs people to create a tracker or track stuff?"** It was not for want of a log. `homeModel.js#todayTrackers` leaves out of Still to log today whatever isn't logged by hand day by day (a tracker that counts itself, Books and Films, which are connected, a project, one past the free limit) until it has an entry today; the account's check-ins ask about none of those, so there was no hero, and "Set up a check-in" shows only with no check-in at all. None of Home's states covered it: on a phone a greeting, on desktop the week's ledger alone. **Now** (spec §10.57): `nothingByHand({ trackers, config })` gives every live tracker, in check-in order, when none of them is logged by hand, else null; Home lists them under **Your trackers** through the same `TodayTrackers` rows, each with its own button from `oneTap.js` (Books' Add and Films' Log open the sheet, a project's Open, none for one that counts itself), then an `Empty` card, **Nothing to log each day yet**, "Make a tracker for something you do most days. Then log it here in one tap, or let a check-in ask you about it.", with **New tracker**. The words are `NOTHING_BY_HAND`, in the model. **Choices made that are the owner's to overrule**: the Your projects row (a pointer to Trackers for an account with only projects) is gone, since that account had the same near-empty Home and the new state says more; the card can't be dismissed and stays while the account has only these kinds; once one tracker is logged by hand Home is as it was, so Books is off it again until a book is added that day; "Set up a check-in" is not shown beside the card (a check-in would have nothing to ask). **The harness** has `only:<names>` (`--variant library,only:Books`: the account keeps the trackers named and their entries, its check-ins ask only about those, everything else goes; an unknown name fails the run; refused by `--all`), and the iOS exporter leaves it out of the fixtures it writes. **Checked**: `check-home` (67, with the new state's cases: Books alone, Books and Films with no check-ins, a connected tracker with a project, a project alone, one past the limit, and null wherever one tracker is logged by hand; breaking the rule or the order by hand fails it), `check-preview-social` (102 and its one known gap), `check-names`, `check-checkin`, `check-library`, `check-glyphs`, `check-tokens`, `check-selectors`, `check-build`; `/` shot on a phone and desktop in both themes for four such accounts with `--axe` (no violation), a Tab walk on one, and the two buttons pressed (New tracker lands on the flow, Add a book opens the sheet). `export-trackerkit-data.mjs` was run: 140 files, none written. **iOS**: not carried, and no Swift was changed or compiled; there `HomeDay` still draws Your projects and a blank day for Books alone (I-152, with what porting it takes). **Not seen**: the owner's own account on the new build. |
| 2027-01-01 | #236, claude/sharp-faraday-o4nevb | P27.1 (D-52; web) | **Vercel Web Analytics** (the owner: “We need to get Vercel Analytics added”, then “just update the privacy policies, no analytics line … Then merge”). It was in neither the code nor the project; it is on for `habit-tracker` now, and `@vercel/analytics` 2.0.1 is a dependency. The policy said “or use analytics or advertising trackers”: it now says visits are counted without cookies, the kind of page and never whose, and Vercel’s line under Services says what it learns. `TERMS_VERSION` and `POLICY_DATE` are as they were (D-52’s detail 8 is the owner’s). **What is sent is never an address**: `utils/visits.js` turns one into the route it matched (`/profile/[actor]`, `/[...]` for none), no query, since addresses here carry handles, DIDs, private spaces and, just after a sign-in, `?session=`. Only at `https://ethogram.app` (`VITE_APP_URL` is unset on the project), after `load` and idle, the package in a file of its own (`/app.js` has the filter and the gate only). `index.html` and `/s` say `referrer: strict-origin`. **Checked:** `check-visits` (90), and the built app in Chromium at a pretend `https://ethogram.app` with a stand-in for Vercel’s script: the tag, the patterns for a profile, a space address, a board and an unknown page, a query’s change not sent, and nothing loaded at a preview’s address; `check-names`, `check-shell`, `check-terms`, `check-support`, `check-link-previews`, `check-sharing`, `check-page-reads`, `check-app-suggestions`, `check-welcome`, `check-tokens`, `check-build`. **Vercel’s script, read from the deployed site** (0.1.3; production already answers `/_vercel/insights/script.js` with it, so the last rewrite doesn’t take it): it posts the address our filter gave back, its own versions and, on the first view only, `document.referrer` when that is another site’s; it counts a `pushState` or a Back only when the path changed; it keeps an id in `localStorage` only after `identify` or `group` and asks for a cookie only after `enableCookie`, none of which the app calls; and it does nothing under a webdriver or a headless browser, so the harness could never send. **Not seen:** a visit counted in the dashboard (P27.2). |
| 2027-01-01 | #235, claude/beautiful-meitner-siuib0 | P9.4: This year, a yearly goal with no date to pick (D-30 §14; web) | **The owner, from a phone shot of New tracker's goal step at 12:13 on 1 January, a Films goal whose line read "10 films from Jan 1 to Jan 1" with From and By when each a date to pick: "we need to make yearly goals be easy to set without picking dates".** A yearly goal was already a thing the records hold (`countFrom: 'start'`, `startDate`, `deadline`: the lexicon's own example is "24 books from 1 Jan to 31 Dec"); what was missing was a way to it without two date pickers. **Counts** is now Everything, **This year**, From a date (`settings/GoalPlanFields.jsx`): This year writes 1 January to 31 December of the year it is picked in and shows neither date (the card's line says both). The rules are `utils/goalForm.js` (pure): `yearDays`, `countsPatch` (what a pick of Counts edits), `formCounts`, `formIsYearly`, `yearGoal`; the form remembers it was picked (`yearly`) and what it held before (`yearPrev`), and `goalFormFrom` takes `{ now }` to read a goal whose two dates are this year's ends back as This year (last year's reads as the dates it has, its date gone by, and This year moves it on). **Tried first and dropped: "this year" beside a day, a week, a month and in all.** Shot on a phone, five choices broke "a month" and "this year" onto two lines each, which the owner saw ("that looks bad cause the text is overflowing/wrapping?"); and a year there would sit among periods that start again by themselves, which it can't: the shared `#goal`'s `period` is a closed list with no year. So it is a choice of what a goal in all counts, which is what the record says it is. **Leaving This year puts back what was under it**: the first version kept the year's two dates when the next pick was From a date, and Counts is a radio group, so the arrow keys, which pass through This year on the way from Everything, left a By when nobody typed; now either way of reaching a choice gives the same form (`check-goal-pace` compares them). **Books and Films start their Reach as this year's**, at 12 (`GoalFields.jsx#startGoal`; a number's own start, 10 a week, never suited them, and their pages read by the year), in the web's own `startGoal`, not `trackerForm.js#defaultGoal`, which the iOS app ports. No lexicon, SQL, consumer or backend change, and no change to the goal engine, the pace or the goal's words. Driven in the harness at the owner's moment (`--now 2027-01-01T12:13:00Z`, `/trackers/new/details?kind=films`, Next: goal, Reach an amount): "12 films from 1 Jan to 31 Dec" with nothing picked, and created to the end with `--writes` the record's goal is `{ reach, sum, increase, 12, deadline 2027-12-31, countFrom start, startDate 2027-01-01 }`, its page "Since 1 Jan, 0 of 12 films, 12 films to go, on pace for 31 Dec." and "To get there, 1 film a month"; a journal's count and a time tracker's hours the same way in settings; Everything and From a date from it; the arrow keys through it; phone and desktop, light and dark; axe clean on the five shots it ran on. Checks: check-goal-pace 492 (six new groups: the year it is, the goal one pick writes and what the engine then counts, what is read back and in which year, what leaving it puts back, checkpoints held to the year, a count's and a time tracker's and where it isn't offered), check-tracker-form 1549, check-tracker-models 1704, check-library 210, check-trackers 915, check-welcome 682, check-home 66, check-checkin-flow 448, check-names 1392, check-tokens and check-selectors pass; `--all --variant pace` (phone, light) lands its 81 rows with no problem. `ios/Tools/export-trackerkit-data.mjs` was run and wrote nothing. **Not in the iOS app** (iOS spec 00's I-151: its goal form is a port of this one and says Everything and From a date; no Swift was changed). Open (spec §10.33): a year does not renew by itself (Start again on its page does it, one press); the 12; a reading has no "by the end of the year". **Merged with main the same day** (#223's iOS work, #226's consistency pass, #231 to #233): it conflicted only where both added an entry (this log, iOS spec 00 and the iOS README), and `main` had given I-150 to the consistency pass, so the question is I-151. Over the merge: `check-goal-pace`, `check-tracker-form`, `check-trackers`, `check-tracker-models`, `check-library`, `check-names`, `check-tokens` and `check-selectors` pass, the build builds, the exporter wrote nothing (140 files), and New tracker's goal step for Films was shot again (phone, dark). |
| 2027-01-01 | #226, claude/adoring-hopper-8p2qbe | P7.10: the consistency pass, its High and Medium findings (web; iOS core in part) | **The owner asked for a design and UX audit across the screens with sample data, then: fix the high and medium issues first, fully.** The audit shot every route with the harness (`--all`, both themes and sizes, with `--social`, `--spaces` and the variants) and read the PNGs; its report is with the owner, not in the repo. **Mended, all 19** (spec §10.56 has each and what it departs from): S1 to S3 scroll hints (`ui/ScrollFoot`'s arrow is a tab on the bar's edge, `--hint-w`, `--hint-h`, and a tracker's and a challenge's foot take `hint`; `ui/Sheet`'s `note`); C1, C2 contrast (`--sunken-edge`, `--sunken-ring`; `customColor.js`'s rule 6 with its sweep in `check-tokens`, carried to `CustomColor.swift`); L1 to L3 layout (`TrackersTop.jsx`'s one header, `ui/SubColumn` and `--sub-max`, titles by level); K1 to K3 and K7 rows (`TrackerRow.module.css`'s toggle, `screens/shared/rowAction.jsx` over `oneTap.js#sheetWord`, `emoji` on `CheckinHero`, `Ledger` and `CheckinQueue`, `Tile`'s `mark`, one group heading); K4 to K6 primitives (`Button.module.css`, the 48px nudges, `Pick.module.css`, `ListRow`'s `filled`); K8 the clock's strip (`app/usePageFoot.js`: a page's own foot grows by `--clock-h` and the strip lies over it); U1 someone else's tracker's head (`friendsProfile.js#trackerHead` over `usePeopleWeek`); U2 `PrivacyNote`'s `fold` at three callers; U3 read only (`limits.js#pastLimitWords`, `TrackersTop.jsx#PastLimitNote`, a half tile's caption). **Three are judgement calls the owner should look at**: U2 loosens "always followed by" where a space is only shown (spec §10.56 says how to take it back); the title ladder departs from D7, DD4, D13 and D16; one label per button size departs from the artboards' 18/700 secondary. The audit asked for a lock or a quieter fill on a read-only tile; the limits' rule (no colour, lock or badge) stands, so it is words. **Checked**: every check script that covers what changed (shell, home, checkin-flow, checkin-setup, welcome, you, limits, glyphs, friends, spaces, social-models, link-previews, library, tracker-form, trackers, tracker-models, names, groups, areas, goal-pace, workouts and the rest of the model checks), `check-tokens` (520 pairs and the sweep), `check-selectors`, `check-controls` (322), each change shot in both themes and sizes, focus walks on the pages whose bars moved. **iOS**: rule 6, "Done 07:12", Home's button word and `LimitsWords.pastLimit` are in TrackerKit, whose whole suite passes on Linux but the four `TypedNumberTests` checks that fail there only; three new sizes and `--sunken-edge` were ported after `DesignMetricsTests` and `ContrastTests` caught them missing; the app's three touched files were only parsed, and twelve drawings are not carried (iOS spec 00, I-150). **Merged with main the same day** (#220's Support card, #222's group names): both had taken the next numbers, so the pass moved on a number in the spec and in the iOS questions; Settings keeps the Support card inside `SubColumn`, and the Support card and the sheet's panel, sunken cards with no edge, take `--sunken-ring` as their neighbours do. Every route was shot again over the merge. Merged again that day over #228's second round of speed (one conflict, this log): nothing of the pass changed, and the checks, the build and every route's shot passed again over it. And a third time over #225's Search and commands, which had taken spec §10.53 and I-147 (`ui/Sheet`'s stylesheet keeps both its new rules; `check-preview-social` counted eight lazy sheets where #225 had made them twelve, and failed on `main` until it was told), and a fourth over #224's private space, which had taken §10.54, C-312 and I-148 (the running clock's paragraph in the spec keeps this pass's place for the strip and #224's "a clock in a group's space"), and a fifth over #221's Trends and Insights, which had taken §10.55 and I-149 (two comments at the head of `RemoteTracker.jsx` and `TrackersTop.jsx` keep both accounts; the spec's route table keeps #221's Insights row and this pass's words on someone else's tracker): **the pass is spec §10.56 and iOS question I-150**. A sixth, over #223's iOS work and #233, conflicted only in the logs (#223 renumbered the iOS rulings, so the next free are C-320 and I-151). **Not done**: the 22 Low findings (P7.11); a known wrinkle, that on a page with its own foot the clock's strip comes after the foot's buttons in the tab order though it is drawn above them. |
| 2027-01-01 | #233, claude/serene-lovelace-xgo1bd | P26.9 | **Insights in Search and commands** (the owner: “add insights to search and commands”). The palette (#225) and Insights (#221) merged the same day, so a search for “insights” found nothing of yours. One row under Go to, `PLACES`’ `insights` over `nav.js#PLACE_PATHS.insights`, found by its name or by trends, charts, stats or analytics, with the `trend` mark; no key and not listed before a search, as Trackers as a list and Areas. `check-palette` 269 (7 new); `check-names`, `check-shell`, `check-insights`, `check-tokens`, `check-selectors`, `check-build` and the build pass; the harness on desktop: the row for “insights” (light, axe 0), “trends” then Enter landing on `/trackers/insights` (dark), the four rows for “trackers” (dark, axe 0). Not seen on a phone (nothing there opens the palette yet, spec §10.53), in Safari or Firefox. |
| 2027-01-01 | #230, claude/quirky-hamilton-fkmi0p | P18.9: the Support sheet's plans are two buttons (D-47's 7 and 8; web) | **The owner, from a phone shot of the deployed sheet (Safari, its bar at the foot): "i didn't see there was another price cause of scroll", and asked for two support buttons, monthly and yearly with their costs, or something else.** The shot showed one choice card ("$2.99 a month", Stripe's own price, so the read works in production, with the free limits in use: "2 of 10 active trackers") over a button naming the same plan; the yearly card was under the fold of the part that scrolls. **What changed.** The plans are the sheet's foot, which is always in view: a button for each that says what pressing it costs, "Support for $5 a month" the ink primary and "Support for $50 a year" the secondary under it with what a year saves as its second line (`Button`'s `sub`), then the line about stopping and tax, centred. A press goes straight to Checkout; the pressed button is busy and the other waits. No radio group, and nothing to pick before a button (`supportPitch.js#planButtons`, `checkoutNote(prices)` over every plan offered; `planChoices` and `firstPlan` removed). Stacked, not side by side: "Support for $29.99 a year" doesn't fit half a phone. **Checks.** `check-support` rewritten for it (a button each, one primary whatever is offered, the buttons and the line in the foot and never in the part that scrolls, no choice cards); run with check-names, check-tokens, check-selectors, check-limits, check-referrals, check-you, check-shell, check-preview-social, check-build and `npm run build`. Shot at 390×844, 440×720 and 375×600 and on desktop, both themes, with `--prices usd|cents|jpy|monthly|failed|none` and offline; each button pressed with `--verbose` (the harness was asked for `plan=monthly` and `plan=yearly`); axe and the Tab walk clean on You and Settings with the sheet open at three sizes in both themes (12 shots). **Not verified.** Not seen deployed or on a real phone; the yearly price and Checkout were not seen at all. **iOS**: nothing carried and no new question (I-146 stands); 00's front matter and 24 §8.3's note say it. Docs: spec §6 and §10.52, D-47's 7 and 8, data-map §3.11, `docs/SUPPORTERS.md`, the preview README, CLAUDE.md, the iOS README's log. |
| 2027-01-01 | #229, claude/wizardly-wright-3jdux2 | P25.7: the lexicons publish themselves | **The owner: merge #224, then check that the lexicons are published, “cause we should auto publish them”.** They weren't, and nothing did it: read from the `ethogram.app` account, 13 schemas were older than the files and `app.ethogram.privateSettings` was missing. `.github/workflows/lexicons.yml` now publishes from `main` whenever `lexicons/` changes, always `main`'s latest, so running an old run again puts nothing back; with something to write and no secret it fails rather than pass quietly. `scripts/publish-lexicons.mjs` was run against a fake host holding what is live (no password, a wrong one, the right one, a second time); with the owner's `ETHO_GRAM_PASSWORD` set, the merge's own run wrote those 14, and all 29 live schemas, read back from outside, match the files. **Next:** P25.8. |
| 2027-01-01 | #221, claude/serene-lovelace-xgo1bd | P26.1 to P26.5 | **Trends and Insights** (D-51). The owner asked what the app had for insights and charts; the answer was board tiles, five chart types on custom boards and a month of ticks. A mock-up of seven boards followed, and the owner picked from it: a third view in Trackers rather than a fifth tab, Trends on someone else's tracker too, and Seen together. **Built** (spec §6 "Trends and Insights", §10.55): on every tracker's page a chart with an axis over 4 weeks, 3 months, 1 year or All against the goal, the picked bar in words, the month shaded by how much each day held, and the days of the week; `/trackers/insights` with a period, a scope (Everything, an area, a check-in, Just you), three figures, What changed against the period before up to the same day and Your week; on a challenge, everyone's running total against the even pace, each standings row saying where it stands, and for a private group what the totals come to and who logged each day. Derived on the device from records already read: no lexicon, SQL, consumer or backend change. Others read public values only; a failed read is said, never drawn as zero. **Taken out before the merge**, at the owner's word ("lets remove seen together for now"): Seen together (one tracker on days with and without another, built and checked), and with it a tracker's Compare in Insights, which only opened it, and `?a=` and `?b=` on Insights' address; the commit "Seen together taken out of Insights" is the one to revert to bring it back (P26.8). **The audit mended**: a month's day numbers sat on their squares and failed contrast in the darker steps (now over them); the range switch pushed the third figure under the others on desktop (now beside the heading); a tap on a picked day on a phone couldn't let go; What changed's rows had a name unlike their words (axe's `label-content-name-mismatch`, now one run of hidden text); "1 glasses more" (one of a worded unit now drops it); a fullest day named from four days of logs (none under three weeks), and one named over seven squares of the same shade (a day is named only where the grid shows it); Standings' pace notes and the head's pace line could disagree on the day's pace (both now hold a total to where the pace stood when today began); the gallery's sample of a colour of one's own was written as a hex, which `check-tokens` refuses (now made by `hsvToHex`). **Checked**: `check-insights` (132 without Seen together's six, also under en-GB and ja-JP), the checks of everything touched, `check-build`, `check-sync`, `check-tokens`, `check-selectors`, `check-controls`, `check-names`; axe with 0 violations and a 40-stop focus walk with no problem on the three screens; shots read in both themes and sizes, with a target, in a private group, with the index failing, signed out, with no trackers and with private trackers; `shoot.mjs --all`. **Not checked**: anything over real index rows or a real host (P26.7); Safari or a phone. **iOS**: not carried (I-149, P26.6); the three exporters were run and wrote nothing, and no Swift changed. Spec §10.55 has what is open. |
| 2027-01-01 | #224, claude/wizardly-wright-3jdux2 | P25.1 to P25.6: what else the private space keeps (web, server; iOS in part) | **The owner, with a phone shot of New check-in: is “Anyone can look up when you checked in and what you said no to, but the times stay on this device” true, and what else should private spaces hold? Then: fix the words, and do all of it.** Built as D-50 (spec §10.54, `docs/SPACES.md`): the sentence is two short ones in both apps; set times and five settings in `app.ethogram.privateSettings`; private check-ins; a private tracker's clock; boards; photos through `GET /spaces/blob`. Found on the way: a host lists a space type's collections in the grant when it issues or refreshes a token, so nothing is written before the grant names its collection (`spaceStore.personalKeeps`), and nobody has to sign in again; and a device that can't read moved settings must not take their absence for the defaults, so the public record says `inPrivateSpace`. New board’s line says where the board goes, and a tab signed out of in another one takes back the check-in times a load brought. All 52 web checks, the backend's, the design checks and axe on the changed screens pass; the Swift package was built and tested on Linux (four known `TypedNumberTests` checks fail there), nothing in Xcode. Checked against fakes only. **Next:** publish the lexicons (P25.7, the owner's), then P25.8. |
| 2027-01-01 | #223, claude/awesome-brown-dezi8m | P17.3, P20.4; the web's splash, landing, first run and toast on iOS; the Apple Intelligence extras | **The owner: do everything the web had and iOS didn't, and the iOS extras left for later.** Written on Linux, so **nothing with a screen has been built, run or seen**: TrackerKit builds and its tests pass, the rest was parsed, and it all needs a Mac before a build goes out (`docs/ios/README.md`, "Next session"). **From the web**: accepting the terms and the two email rows, with Email Address in the privacy manifest and the App Store answers (C-311); the splash (C-312); the landing's second line, What else it does and How your data works (C-313); trackers suggested from the account's other apps (C-314); a private space on first run's last step (C-315); a toast that swipes away; the outbox trying again by itself (C-317). **iOS's own** (C-316): Log in your own words, a step of the log sheet; Your week on You, whose every figure is checked against the app's own; `LogRowIntent` for forms. **Faults mended on iOS**: a private part another device made during a load is never deleted (web-faults AY), the standings past 200 people, a saved book staying on the shelf, and two people running one group. The web's side of the faults is the row below. |
| 2027-01-01 | #223, claude/awesome-brown-dezi8m | Faults noted and left (web, server, iOS) | **The owner: do the faults we had noted and left.** **A challenge with more than 200 people** showed 200 of them in no order, so the leader could be missing: the board is read best first by the view's own score, says how many it ranks, and your own row and rank are read when you are past the ones shown (`challengeService.js#loadChallengeStandings`, `groups.js#rankPage`; link previews and iOS the same). **A saved book or film** vanished from the shelf when the read after the save failed: what landed is shown and counted first (`library.js#withWritten`; iOS the same). **The daily email digest** began with the same account every day: now with whoever has waited longest (P17.5). **Two tabs, one record, a slow request**: one tab at a time sends a record's writes (`utils/tabTurn.js`, the Web Locks API; a frozen tab's turn is taken after 35 s). **A failed sign-in** from a public page comes back to it with a toast (`callback.js#beganAt`, `useAuth().signInFailed`; harness: `--sign-in fail`). **Two people running one group** (D-34; web-faults AB, AF, AG, AH, AJ, AK, AN, AO, AP, as iOS mended them): every write as the group reads its record again and writes only what was changed; what has gone isn't made again; other apps' fields stay. Invite is offered only where it can work, and a group's page has Report the group for whoever doesn't run it. `check-atgroups` has a second admin in it: 16 store cases, each failing on the code before. **iOS's sweep** could delete a private part made on another device while it loaded (AY, `StrayParts.swift`). No real group host, no second real device and no real mail run has seen any of it; no browser but Chromium ran the locks. **Main moved under it** (#228, speed): its saved book, shown from the host's own answers, stands, and an edit that landed before a later write failed shows too; a group's writes go over its own repo's records beside #228's split of the roster from who confirmed; the standings begun early ask as their page would (the same viewer, highest first). |
| 2027-01-01 | #228, claude/intelligent-meitner-f6u25w | P22.8 to P22.12 | **Speed, the second round** (owner: merge, then start the next fixes). Five areas built side by side, each read by a second reviewer who tried to break it, put on one tree, and the whole attacked by five more (the launch, logged values, privacy, screens, the network), whose mends a fresh reviewer checked in turn. `docs/performance.md` has the figures. Opening the app again 0.86 to 0.34 s, and 8.7 to 0.8 s where the server never answers; the launch after an ordinary merge 7.5 to 4.0 s; saving a book 0.97 to 0.42 s; a shared tracker on slow 4G 5.2 to 3.8 s. **What the reviewers found and mended**, all before it shipped: a saved book could take off a day another device had counted, or write over a change made in Bookhive; a save under a read that came back stale, or never, was counted wrong or not at all; another tab's sign-out could be followed by the account's profile, spaces or groups written back to the device (`_leftHere`, `takeBack`); Support's forms sent the token before the session check; a picture that stopped half way held up a new build, and one that never ended filled memory; a shared link could stay on "Loading the tracker"; members said not to have confirmed who had; a picture imported from Bluesky was initials where Bluesky's picture host failed; a group's own member offered Join until the member list was in (`countsAsMember`). **Words**: after a session has ended, a page's line is "These may be out of date." alone, since the server did answer; the privacy policy says a browser keeps public pictures for up to 30 days and that small covers and profile pictures come from Bluesky's picture host (`POLICY_DATE` January 2, 2027; no legal review). **Checked**: every check script (51), the backend's, the iOS exporter writing nothing, the main timings again on the final tree, 274 screens shot before and after (phone in light, desktop in dark), the same but for the privacy page's date, and about 450 random stories of use, whose failures are the same on the build before (two tabs saving one record at once, #223). **Not checked**: Safari, a phone, a real account or host. Next: P22.7, the iOS app's launch first. |
| 2027-01-01 | #225, claude/modest-johnson-ajvy4j | P24.1 to P24.4: Search and commands, and the keys (web) | **The owner asked for a command palette that opens easily on desktop, works with keyboard shortcuts, searches things and jumps into making them, and for a much richer keyboard experience.** No mock-up and nothing more specified, so D-49's numbered details are all defaults for them to change. **Built** (spec §6 "Search and commands", §8 "Keys", §10.53; architecture rule 20; no artboard): Search and commands, one field over one list (`screens/palette/Palette.jsx`, an app overlay; a dialog pinned near the top from 1000px, a bottom sheet under it), opened by `⌘K` on Apple's keyboards and `Ctrl K` elsewhere, by the sidebar's new Search button, and by `/` where the page has no search of its own. Before a search it lists what this page offers (on your own tracker: log it, its clock, its history, its settings), what is suggested now (the check-in that is due, the running clock, Log something), what can be made, then the places; a search finds trackers (each also as "Log …"), check-ins, areas, boards, challenges, groups, each kind of tracker to make ("New tracker: A count", straight to its details), pages with no key, and the theme, the keys and Switch account. Nothing it lists deletes, archives or signs out. People on Bluesky are looked for only when asked (a search that begins with `@`, or the row "Find “mira” on Bluesky"), so what is typed to find a tracker never leaves the device and the privacy policy is as it was. **The keys**: the key layer takes a chord and a sequence beside single keys (`app/keyboard.js`); `G` then a letter goes to a place, `L` logs, `?` opens Keyboard shortcuts (`ShortcutsSheet.jsx`, every key by where it works, with "Turn them on" when single keys are off), and your own tracker's page answers to `L`, `E` and `H`. All single keys follow D-17's setting; the chord stays on, and the palette reaches everything the keys do. `utils/shortcuts.js` is the one list the bindings, the palette's hints and the sheet read. **Also**: New area and New board open from anywhere as app overlays; New tracker takes `?kind=` for every kind; a sheet's body that scrolls with nothing in it to Tab to is a Tab stop (`ui/Sheet`; axe's scrollable-region rule failed on both new sheets until it was); `ui/Kbd`'s `always`, four line icons. **Merged with `main` on the way** (#218, #219): a key or the palette opening a page under You tells it where it was opened from, as #219's movers do (`nav.js#goPlace`), so `G` then `N` on Home shows "‹ Home" and keeps Home lit. Then #220 (Support the app) merged minutes after this went up, and was merged in too: the sidebar has both Search and the Support link, and both sets of overlays. Together they made the gallery's 600px sidebar frame scroll, and `check-controls` failed there (the account's focus ring cut off at the scrolled column's edge): the sidebar's column now keeps room for a ring where it scrolls (`scroll-padding-block`), which a short window needed whichever was drawn, and the gallery's frame is 700px so the fullest column draws whole (spec §10.53). Then #222 (group names) merged as well and was merged in: docs only, main's first and this after. Then #228 (speed, the second round) merged and was merged in: docs only again, and the launch it changed asks nothing of the palette, which reads no answer of the session's itself; `check-build` and every route were run again on the merged tree. The numbers were picked to skip what the two changes open that day held, and both landed as expected: #220 as D-47, spec §10.52 and I-146, #222 as D-48 and Phase 23. **Checked**: `check-palette` 262 (new), `check-shell` 1,250 (59 of them these: chords, sequences, the overlays, the places and their way back), `check-names` 1,322, `check-you` 79, `check-tracker-form` 1,549, `check-trackers` 915, `check-welcome` 669, `check-account-deletion` 146, `check-tokens` 520, `check-selectors`, `check-controls` 322, `check-build` 88, `npm run build`; the iOS data exporter wrote nothing. In the harness (Chromium, so `Ctrl K`): the palette on Home, on a tracker's page and searching, in both themes at desktop, phone and 800px; every kind of row run (a page, Log Water's sheet, New tracker on a kind and on a workout, New area, New board, the theme, a people search with `--social`); `G` then `T`, `S` and `N`; `L`, `E`, `H` on Run's page; `/` on Home and on Trackers; Keyboard shortcuts from `?` and from Settings with single keys off; neither sheet in a flow or signed out; `--axe` on both sheets at both sizes and themes with no violation, a Tab walk on each and on Home's sidebar; and every route (80, desktop and phone) landing on its screen before and after the merge. `/app.js` is 8 kB larger (1,253 kB; the palette's own chunk is 19 kB, loaded when it opens). **Not checked**: a Mac (`⌘` is asserted, not seen), Safari, Firefox, a screen reader, a real account. **Open**: no way in on a phone (P24.5, the owner's), the iOS app (P24.6), P24.7 and P24.8. |
| 2027-01-01 | #222, claude/brave-sagan-hqonhq | P23.1 (D-48) | **What a group may not be called under our domain.** The owner asked for more safeguards on group names with our domain, against offensive and scammy ones. group-host 0.16.0's one rule is a list of exact words, and anyone may start a group there from any app, so a check in our backend alone is one to walk round. **Built**: the rules as one pure file, a small gate on the droplet that reads the nine calls that name a group or ask about an address and passes the rest on, the same rules in the backend, and the words in New group (web and iOS: TrackerKit only). **Checked**: `check-group-names` 33, among them the gate against a stand-in host in memory, both copies, and the Caddyfile's and `env.example`'s lists; the rules over 275,000 English words and by hand over made-up good and bad names, which took out false hits ("recovery support", "netflix-free") and put in misses; `check-groups` 25 in the backend, two new; `check-atgroups` 25; TrackerKit's 350 group tests on Linux; the droplet's four containers with group-host's own compose file, this Caddyfile and the real console, asked with curl through Caddy and the console, and the steps of "Putting the gate in" and back out again; New group's two refusals shot, phone light and desktop dark, with the harness's fake host holding the rules for the shot only. **Not checked**: the real group host behind the gate (its image and its source's dependencies couldn't be fetched here, so a stand-in answered), the droplet, a real account, and the iOS app's screens. **Main moved under it** (#220, which took D-47): merged, this change renumbered to D-48. **Next**: P23.2, the owner's. |
| 2027-01-01 | #220, claude/quirky-hamilton-fkmi0p | P18.8: Support the app, where it is, its price and its badge (D-47; web) | **The owner, from a phone shot of the Support sheet over You: the link is buried under Settings, and the sheet needs the real price and a more visual pitch.** Then, on the first shots: "US$5" should read "$5"; the badge preview sat awkwardly, and the badge should be a badge with no word in it, with a sheet behind it; and "No ads" up front read as if support removed ads. **Where.** Someone who isn't a supporter has a Support card on You (after the badges) and first on Settings (`screens/you/SupportCard.jsx`), and from 1000px a link over the sidebar's account (`ui/shell/Sidebar`'s `support`); a supporter keeps only Settings' row (`supportPitch.js#supportPlaces`). The card waits for a status (this launch's, or the reading kept on the device), so it never flashes for a supporter, and the shell's link asks the server nothing of its own (`useSupportReading`). **The price.** `/api/stripe/status` answers `prices`, read from the two configured Stripe prices (`backend/lib/stripe.js#planPrices`: ten minutes, single flight, 2.5 s, never failing the status, never a price id); `amountWords` says "$5" in every locale. **The sheet** is a pitch: how the app is paid for, the free slots filled with your trackers, what support gives as ticked lines over a row of your name wearing the badge, the plans as a radio group (Monthly first; "2 months free"), one priced button. A supporter's sheet is as it was. **The badge** is a mark (`Icons.supporter`, a seal with a heart cut out, ink), a button named Supporter after a name; a press opens `SupporterSheet` (`openSupporter`, signed out too), a pointer resting on it reads the word; in a leaderboard row, a link, it is the mark alone. On a profile it follows the name (the chip is gone); on You it is in the name's run, held with the badge worn (over #218's head). **Checks.** New `check-support`; `check-referrals`' badge group rewritten; the backend's `check-appstore` has the prices (310). Run: check-support, check-referrals, check-limits, check-you, check-shell, check-names, check-friends, check-social-models, check-preview-social, check-account-deletion, check-tokens, check-selectors, check-controls, check-build, the backend's `npm run check`, `npm run build`. Shot in both themes and sizes with `--stripe configured|supporter|ended|off`, `--limits`, `--prices`, `--social`, `--logged-out`, `--offline`; axe and the Tab walk clean on You, Settings, Friends, a profile, the leaderboard and both sheets. **Not verified.** The figures shot are the harness's samples: no real Stripe account was read, so the real prices, Adaptive Pricing and tax at Checkout are the owner's to look at once deployed. The words are a first draft. **Main moved under it** (#217 to #219): merged, this change renumbered to spec §10.52 and I-146. **iOS**: not carried (I-146); `export-trackerkit-data.mjs` wrote nothing; no Swift changed. Docs: spec §6 and §10.52, D-47, data-map §3.11, `docs/SUPPORTERS.md`, the preview README, CLAUDE.md, iOS spec 00, 13, 24 and the iOS README. |
| 2027-01-01 | #219, claude/funny-einstein-7iiddi | P7.9: Notifications goes back to where it was opened (web) | **The owner, with a recording from a phone: the bell on Home opens Notifications as a page of the You tab, and Back then goes to You, not to the page they were on; how should it be redesigned?** It was as designed, not a slip: these pages "sit under You" (spec §6), `hooks/useYouBack.js` went back only to You or Settings and was a plain link up to You from anywhere else, and Home's bell said nothing of where it was. The iOS app does the same by its stacks. **Built** (spec §10.51; no artboard): Notifications stays a page, and a page under You goes back to where it was opened. The link that opens one says where it is (`state.from`, a `nav.js#YOU_PARENTS` key; Home is one now: `FromHomeLink` on the bell and on Home's "Check-ins are paused" row; code asks `nav.js#fromHere`, so the level toast's See it says Home on Home). Pushed, its way back pops: "‹ Home", "‹ You" or "‹ Settings" where the opener is named, "‹ Back" alone from anywhere else (a tracker's Asked in, the toast on a tracker's page), where it used to read "‹ You" and go there. Cold, its parent's word, and the parent takes its place (`useBack`; it was a link that pushed, so Settings' own Back then returned to the sub-page). And it stays in the place that opened it: `nav.js#placeOf` (the shell asks it in place of `tabForPath`) keeps Home lit on Notifications opened from Home, the lit tab pressed there slides back up, the You tab is another place (`transitionFor`'s `place`). **Weighed and not built**: Notifications as a sheet over the page (its lines lead to pages, and Back from one should return to the list), and a bell on more places than Home; both are the owner's to ask for. **Checked**: `check-shell` (1,191: `placeOf`, `openerOf`, `fromHere`, the movers, the transitions) and `check-you` (79: the back rule, the three ways in) pass, with `check-names`, `check-home`, `check-checkin-setup` and `check-build`; in the harness, with `--social`: Home, the bell, Back lands on Home at both sizes and in both themes with Home lit throughout; You's row and Settings' row go back to each; a cold `/notifications` goes up to You, and a cold `/settings/spaces` up to Settings and then You; pushed from Friends with no word it reads Back and returns to Friends; into a notification's profile and back, it is still Home's. Not tried in Safari or the installed app, where the owner saw it. **iOS**: not carried (iOS spec 00, I-145); no Swift changed, none was compiled, and no exporter reads the files that changed. |
| 2027-01-01 | #218, claude/blissful-knuth-r4g1fc | You's head, one-line settings rows, a choice card with a title alone (web; iOS in part) | **The owner, from two phone shots of the live site: the badge worn on You is badly placed and breaks the layout; the line under a settings row should go, so every row is one line; and New group's Who can join cards are taller than they need to be.** **The badge** (spec §6 You, §10.49; D16 draws none). It was a wrapping flex item beside the name, so under a name that filled its lines ("dame's test account", two lines on a phone) it took a line of its own between the name and the handle. Now it is text with the name: a no-break space and the badge inside a `nowrap` hold, in the name's own line box (`You.jsx`, `You.module.css`' `.nameLine`, `.name`, `.wornHold`, `.worn`), so it ends the name's last line and breaks only with the last word. The heading is still the name alone and the badge still reads "Wearing On fire". **Settings rows** (spec §10.49, §10.16). "Who can like and reply" no longer reads "For new trackers" under its title, nor "Show my streak on my profile" "Check-in records stay public.": `SettingsRows.jsx` passes no subtitle, `youSettings.js`'s `ENGAGEMENT_SCOPE` and `STREAK_HONESTY` are gone, and each sheet says it, as it did (`ENGAGEMENT_SHEET_WORDS`, `STREAK_HONESTY_FULL`). `docs/MODERATION.md` §2 and the preview README's D16 table follow. **The choice card** (spec §5, §10.50; `src/ui/README.md`). A row card with a title and no description kept the 62px a title and a line need and hung the title from the top, leaving 28px of nothing under it. It is now 50px (`--row-h-min`) with the mark, the title and the badge centred (`ChoiceCard.module.css`' `.titleOnly`); a card with a description is as it was. It reaches every sheet of bare words: New group's Who can join, a game's Who won, Vibrate on a tap. **Checked.** The harness, `/profile` with a badge worn (through `/achievements`) and the name changed (through `/profile/edit`): a two-line name, a one-line one, a 34-letter word, on a phone and on desktop, with the Supporter chip, in both themes; the badge ends the name's line in each. A shot of You with a badge against one without differs only inside the badge's own box (phone and desktop), so wearing one moves nothing. Settings and You show no row with a second line. New group (`--groups`), Vibrate on a tap's sheet and the gallery's Choosing section show the shorter card, and the cards with descriptions unchanged. `check-you` (79, with a new check that no settings row passes a subtitle), `check-names`, `check-shell`, `check-moderation`, `check-groups`, `check-atgroups`, `check-friends`, `check-welcome`, `check-tokens`, `check-selectors`, `check-controls` (322) and `npm run build` pass. **Not checked**: Safari. The harness is Chromium and the owner's phone is an iPhone; the badge's hold uses only a no-break space and `white-space: nowrap`, which WebKit lays out the same way, but nobody has seen it there. **iOS**: the rows and the card are carried (`SettingsRows.Row` has no subtitle, `ChoiceFace` is 50 pt and centred with no description; iOS specs 05, 10, 13 and 00's front matter). TrackerKit's `SettingsRowsTests` and `YouSettingsTests` pass on Linux (48 tests); the two app files were only parsed (`swiftc -frontend -parse`), not built, run or seen. The head's badge is not carried: the app's `FlowLayout` has the same fault, and it is the owner's question I-144 (left so until it can be built and seen on a Mac). `export-trackerkit-data.mjs` wrote nothing. |
| 2027-01-01 | #217, claude/vigilant-hopper-ihlt2i | A profile's tile opens its sheet (web and iOS) | The owner sent a phone shot of someone's profile: Track this too there should work as it does on Discover, where a tile opens a sheet of its details. A press on a profile's tile (anywhere but its dots and Track this too) now opens that sheet, `screens/friends/DiscoverSheet.jsx`, a dialog on desktop: the description, Kind, Goal, how it is set up, what a copy takes, and Track this too, or Tracking it once you have your copy (spec §10.46). Two things differ from Discover. Whose it is is left out (`showOwner={false}`), since the row would lead back to the page it is on. And a profile is a public page (D-22), so signed out the tile opens the sheet too, and it only reads: no action and no line about a copy. The tile keeps its figure, and its button is named with it ("Run, 32.1 km this week. See what it tracks"). **iOS**: the same, through `View.discoverSheet(_:showsOwner:)`, which Discover now uses too; two UI tests added. Written on Linux: the Swift was only parsed, never built, run or seen (`docs/ios/README.md`, the log). **Checked**: in the harness, a profile's sheet on both sizes and themes and signed out on both sizes, `--axe` with no violation and nothing to review; the copy made from the sheet (one write), the sheet then reading Tracking it and leading to the copy, Escape giving focus back to the tile, the held action with its reason under `--first-load fail`, the tile's dots, a 30-stop focus walk on each size, and Discover's sheet as it was. `check-friends` 82, `check-social-models` 495, `check-shell` 1,152, `check-names` 1,310, `check-tokens` 520, `check-build` and `npm run build` pass. Not tried on a phone or with a real account. |
| 2027-01-01 | #215, claude/amazing-bohr-xjxyn9 | A toast's Open on a phone (web) | **The owner, on an iPhone: Open in the toast after Track this too did nothing.** That was the build's fault that "Undo on the live site", below, mends (`Toaster.jsx#keepFocus`, b1d68cf7, merged with #212 before this): every press of a toast's action threw before it ran. This session took it for something else first, since the harness runs the dev server, and learnt of the mend only when `main` was merged in. Shown here on a production build served by `vite preview`, the harness's fakes over it: with the old default back, a finger on Open that does not move at all throws `ReferenceError: t is not defined` and the page stays on Friends with the toast up, the owner's screenshot; on the merged tree a finger on Open opens the copy. **What this PR mends is a second fault, found on the way and not known to be what anyone hit**: the toast's swipe (2026-12-29, `useSwipeAway`) took any touch that travelled 8px for a drag, wherever it went down, and swallowed the click after it, so a press on Open, Undo or the close button whose finger moved that far settled the toast back and did nothing. Now a touch that went down on a control is a press for 16px before it is a drag (8px on the toast's words, as before), and the rules are a pure module, `utils/toastSwipe.js` (`dragAxis`, `dragOffset`, `sendsAway`). The click a drag's release brings is timed on `performance.now()` at both ends, no longer on a pointer event's `timeStamp` against a click's. **Checked**: `check-shell` 1,152 (27 of them these: the distances, a press that shifts 9px, where a dragged toast is drawn, what sends it away, and that the Toaster goes by the module), `check-names` 1,310, `check-tokens`, `npm run build`. In the harness with real touch events (`--swipe` on the toast's Open, phone, Chromium, the dev server): before, a finger that moved 9px or more left the page on Friends with the toast up; after, presses moving 0 to 13px open the copy, a 30px drag from Open settles back and opens nothing, a swipe down or sideways from Open sends the toast away and opens nothing, a press on the close button that shifts closes it, a swipe down from the words still sends it away, and a press right after a drag that settled back works; the same 9px press opens the copy on the production build too. The swallowed click was seen once with its window stretched for the run. **Not checked**: an iPhone, and how far Safari lets a finger move and still sends a click. The harness has no way to run its steps over a production build: it was done once here with a throwaway copy of `shoot.mjs` that builds and runs `vite preview` in the dev server's place. The iOS app has no such toast (iOS spec 00: the swipe is not carried). |
| 2027-01-01 | #216, claude/loving-clarke-lmm2e3 | First run: A private space (web) | The owner sent a phone shot of first run's last step and said there is no way there to make a tracker private in a space: each pick's menu under Who can see each one had two words, Public and Off your profile, and the step never asked whether spaces work. **Built** (spec §6 "Health trackers ask", §10.48; no artboard): where spaces work on the device each pick's menu has the third word, A private space (your own; never Books or Films, whose records are public in their app: `firstRun.js#whoChoices`, `spaceOffered`); while any menu offers it, one lock line stands under the step's words, "A private space keeps it to only you, and it can’t be moved out later." then the not-encrypted sentence (`SPACE_MEANS`, `ui/PrivacyNote`), since a Select's options can't carry it (§10.28). A pick kept there joins no check-in, a check-in being a public record: `planCheckins(ideas, times, { inSpace })` answers it as `apart`, and the sentence under the times ends "Mood stays on Trackers: a check-in is a public record, so it can’t ask about a tracker in a private space." Finish makes the personal space first, over the network (`ensurePersonalSpace`), before anything is written; offline it says `PRIVATE_SPACE_OFFLINE`, and there or when the space can't be made the step stays and nothing is made. A pick chosen for a space is never made public instead: `visibilityFor` answers nothing for one no longer offered, so Finish asks again, and `seedItemsFor(…, { space })` leaves it out with no personal space to write to. `seedOnboarding` passes an item's `space` to `createTracker`, so a suggestion from another app brings its past days into the space too; the areas keep such a pick in the area's private part as they already did. **Checked**: `check-welcome` 669 (37 new, the group "a private space, where spaces work"); `check-sync` 77, one new (a first-run item for a space is written there with its 31 past days, nothing public naming it; it fails with the store's pass-through taken out); `check-shell`, `check-areas`, `check-app-suggestions`, `check-tracker-models`, `check-private-fields`, `check-checkin-setup`, `check-account-deletion`, `check-limits`, `check-library`, `check-spaces`, `check-preview-social` (its one known gap), `check-tokens` and the build. In the harness (`--variant first-run --spaces`, a new account with no space yet: the run empties the space fixture itself, `shoot.mjs`): the step in both themes on a phone, at 320px and on desktop, `--axe` with no violation; Finish with two private picks (`--writes`: both trackers in the personal space, the check-ins record naming only the public one, no public write naming either or an `at:space` address); with an area (the public folder lists the public member, the part the whole order); `--offline` (the toast, no write, the step stays); with `other-apps` (Books' menu has two words, Songs played three; its 31 entries in the space, Books' five public); First check-in landing on the check-in. **Not checked**: a real host (the harness's fake only); a space that can't be made, which `--fail-writes` doesn't reach (it takes the offline run's path). The words have had no owner review. **iOS**: not carried (iOS spec 00's front matter, I-143); `export-trackerkit-data.mjs` wrote nothing, and no Swift changed or was compiled. **Merged with `main`** (79 commits: the speed work, #212, and a profile's Follow row, #214): four conflicts, all in docs (this log, the spec, the iOS README and iOS spec 00), both sides kept; `main` had taken spec §10.47, so this is §10.48, and I-143 was still free. On the merged tree: all 47 `scripts/check-*.mjs` (`check-welcome` 669, `check-sync` 125 with this change's case among them), `check-tokens`, the lexicons' lint and the build; the exporter again (nothing written); and in the harness again Finish with a private pick (`--axe`, no violation), with a suggestion kept private (its 31 past days in the space, nothing public naming it) and offline (the toast, no write). |
| 2027-01-01 | #214, claude/beautiful-cori-wor4m4 | A profile's Follow row | The owner sent a phone shot of someone's profile: the head looked further in than the tabs and tiles. It was: the head sat 22px from the left and 16px from the right, so Follow and Share matched neither the boxes under them nor D15 (22px both sides). **Changed** (spec §10.47): on a phone the Follow row keeps the 16px gutter on both sides, with the tabs and tiles; the head's words stay on the title's line, as every heading does. The loading shape follows, and its tabs and tiles, which ran 6px past the right gutter, stop at it. Measured in the harness's shots (`--social person:Mira`, and with `--booting`): 16px each side for the row, the tabs and the tiles, both themes; desktop is the same picture as before. **iOS**: the same step in `ProfileHeader` and `ProfileBoot`, parsed only, not built or seen. |
| 2027-01-01 | #212, claude/intelligent-meitner-f6u25w | P22.1 to P22.5 | **Speed** (owner: make it faster without giving anything up). An audit first, every finding measured on a rig of production builds over a fake host with 0, 1, 3 and 5 years of logs and read by a second reviewer; then five areas built, each reviewed, put on one tree, and the whole attacked by six reviewers (data loss, privacy, the server, the launch, screens, stale figures) with each mend checked by another. `docs/performance.md` has the figures, what was done, what is left in order, and what was tried and dropped. A first launch with a year of logs 8.6 s to 1.3 s, a tap 248 to 48 ms, a deploy of one screen 130 files to 3. **What the six found and mended**, all before it shipped: a landed write whose snapshot couldn't be kept held up the queue (`leaveQueue`); two tabs writing over each other's counts, four ways, most of them older than this work (`letGoOfSent`, `newerGoesAgain`, `copyStamp`); a private part made on another device deleted by a load already out (`stillGone`; iOS still has it, web-faults AY); tokens a host refused renewed once per copy of the server, which could end the sign-in; a new worker left waiting after its install (`letIn`), and one that could keep another build's entry (`entryAsBuilt`); figures left in the old units, zone or day by a memo (`useReader`, `useMinute`). **Also**: Undo did nothing in the built app since 2026-10-20 (the row below). The privacy policy says a browser reads your own records straight from your host (`POLICY_DATE` January 1, 2027; no legal review). **Checked**: every check script (48), the backend's, the iOS exporters writing nothing, the same measurements again on the final tree, Undo in the production build, and 516 shots (every route in both themes and sizes, with spaces on and off, the social, signed-out, updating and group sets) against the tree without this work: 507 the same, 8 the privacy page's new date, one antialiasing that two reruns didn't show; and 1,600 made-up stories through the store, 3 ending wrong where 40 did before (two tabs, Known gaps). **Not checked**: Safari, a phone, a real account or host, Vercel (`docs/performance.md`, "After a deploy of this work"). Next: P22.6, then P22.7's list. |
| 2027-01-01 | claude/intelligent-meitner-f6u25w | Undo on the live site | **Undo did nothing on the live site** since 2026-10-20: a press on any toast's action threw before it ran, so what was deleted stayed deleted. A default parameter in `Toaster.jsx` that the build's compiler (esbuild 0.25.12, at Vite's own browser targets) turns into a name nothing declares; the dev server and the harness don't compile it, so no shot or check showed it. Mended, with `FilmSheet.jsx`'s missing import, and `check-names` finds both kinds. Seen in a production build: 42 entries, 41 deleted, 42 after Undo (41 before the fix). |
| 2027-01-01 | #213, claude/dazzling-sagan-luhocs | P7.8 | **The splash.** The owner sent a phone shot of the page a visitor sees while a new build installs (empty but for a small "Updating the app") and asked for a better updating and loading screen, animated, with the new mark. The plain loading page (BootScreen's `neutral`: nobody known, a flow's address before anyone is, and the landing, sign-in, Create an account, terms and deletion pages while their code comes) is now the splash: the mark on its tile, 96px (112px from 1000px), its sheets fanning out from the foot, the E's eleven days ticked in reading order, then a wave through them every 3s; the app's name; the update's words under it. A visitor's boot is the splash at every address (it was the address's shape with no chrome). It is one node outside the root (`ui/splash.js`, a string from `brandMark.js`; `ui/splash.css`, the fourth global stylesheet) that `vite.config.js#bootSplash` writes into `index.html`, switched by `html[data-splash]`: a pre-paint script shows it before the app's code where this device has no session hint and the address isn't a sign-in's return (`app/splash.js#SPLASH_PREPAINT_SCRIPT`, copied into `index.html`), `carried` (settled, the words up) on the build an update reloaded into, and BootScreen holds it after (`holdSplash`, a release and a hold in one commit leaving it running). Nothing is drawn for 600ms; one that is showing as the gate leaves booting dissolves into the page through the update's reveal (`useBootReveal.js` asks `splashShowing()`; `sealUpdateGate()` now always tells subscribers, `isUpdateSealed`). No new token and no new storage key. Signed in, loading is unchanged. **Checked**: `check-shell` 1,062 (59 new: the markup, `index.html`'s copy and slot, the script over fake storage, the keys against their owners, the switch over a fake page), `check-tokens`, every other `check-*.mjs`; `check-account-deletion` now follows a key written into a script's text by the name it is given (it knew only the theme's). Harness: `/ --updating --logged-out` in both sizes and themes, `--all` on a phone in dark and on desktop in light (80 routes each, every one on its screen), signed in `--updating` and `--booting` as they were, the gallery's Shell section with the splash in it (`check-controls` 322). **On the production build** (`vite build` served by `vite preview`, Chromium, the entry chunk held back): a quick load shows no splash; a slow one draws it from `index.html`, React takes it over without its motion starting again, and it crossfades into the landing or the sign-in; the build an update reloads into shows the settled mark and the words from its first frame; a device with the session hint gets none; reduced motion draws it still and the page at once. The harness can't show that part: its dev server brings the styles with the code (the harness README says so). **Not checked**: Safari or an iPhone, a real deployment, a real update's reload on a device. iOS: not carried (iOS spec 00, I-142). |
| 2026-12-31 | claude/laughing-cori-dea4b8 | P7.6, iOS | **The landing takes presses in the iOS app** (iOS spec 00: I-136 settled as (b), C-310). `landingPlay.js` ported to TrackerKit (`LandingPlayRules`), held to the web by `Fixtures/landing-play-london.json`, which `export-trackerkit-data.mjs` writes; the board's `Tile` is the button, Reading's clock ticks in a `TimelineView`, VoiceOver hears the web's names and what a press changed. Nothing is saved. Built on a Mac and seen on both simulators in light, dark and the largest text; a UI test presses three tiles. The web is unchanged. Counts and what was not run: `docs/ios/README.md`'s log. |
| 2026-12-31 | claude/discover-tiles, merged into `main` | The merge: Discover's tile and sheet, P16.2, two iOS widgets | The owner said to merge. `main` had moved 67 commits since the morning, then 17 more while the first merge was checked, so it was merged in twice. **Renumbered first**, since both sides had taken the same numbers that day: this branch's rulings are iOS spec 00's C-306 to C-309, its question I-141, and someone else's tracker's tile is spec §10.46 (the next free: C-310, I-142). **A break no conflict showed**: this branch had removed `friendsProfile.js#goalPhrase` with the Discover tile's goal, and `main`'s link previews (`pagePreview.js`, D-44) import it; `check-link-previews` and `check-sharing` failed until it was put back as `main` has it, with its checks in `check-friends` and `check-home` (`discoverLine` stays gone). **On a Mac for the first time**, `main`'s Swift of that day compiles as written; two of its tests were stale there (`PreviewWorldTests`' count, `DeleteAccountTests`' list of device keys, which lacked the free limits' `tracker-support-`). The app's mark was seen on an iPad simulator. A tracker past the free limit reads as archived on a widget, in words that don't name the limit: the owner's to say. **Run after the merges**: the 45 check scripts, `check-tokens`, the lexicons' lint and `npm run build`, twice; the iOS exporters (nothing written); the package (6,158 tests in 505 suites); `TrackerTests` (1,037 in 117 on an iPhone and an iPad over the first merge, 1,037 in 117 on the iPhone over the second); ten runs of `TrackerUITests` classes (`docs/ios/README.md`'s log has which). Discover and a tile's sheet shot from the merged code. **Not run**: the rest of `TrackerUITests`, a release archive, `cd backend && npm run check` (nothing of the backend's changed here). |
| 2026-12-31 | claude/discover-tiles | P16.2 (iOS); the boot screen's sidebar and the tab bar's height on iOS; two iOS widgets | The owner asked for `main` to be brought in, for what its sessions left open for the iOS app to be carried, and for widgets. **Carried**: Trackers opens on the board (iOS spec 00's I-137, settled as C-307), the loading screen keeps its sidebar on an iPad (I-138, C-308, `GatePhase.bootChrome` from `gate.js#bootChrome`), and the tab bar's height is `616b1224`'s token. **New, the app's own** (C-309, I-141; `docs/ios/port/21` §10.4 and §10.5): a widget for one tracker, chosen in its setup, saying what its page's head says, with a round button that ticks a yes or no or opens the log sheet, and on a medium one the last seven days; and a Log widget, a grid of trackers each one tap from logged. Nothing of the web changed. Run on a Mac: the package (6,076 tests in 500 suites) and the app's tests on both simulators (`docs/ios/README.md`'s session log has which); both widgets were put on the iPhone simulator's Home Screen and pressed. Not done: a device, the pressable landing on iOS (I-136). |
| 2026-12-31 | claude/discover-tiles | A Discover tile's sheet (web and iOS) | The owner, once a tile said only its kind: let it open in a sheet, to see the details first. A press on a Discover tile (anywhere but its dots and Track this too) opens a sheet, a dialog on desktop (`screens/friends/DiscoverSheet.jsx` over `friendsProfile.js#discoverDetails`; spec §6 "Friends", §10.46): the tracker's emoji and name, its description, then Kind, Goal (`trackerPage.js#goalRowWords`, the Goal row of someone else's tracker page) and how it is set up (a form's columns, a time tracker's categories, a list's choices, a project's count of steps), Whose it is, which opens their profile, what a copy takes, and Track this too, or Tracking it once you have your copy. All of it is the public record's, nothing of the owner's entries; a private column is named, since its name is public and comes with the copy. The tile is `ui/Tile`'s `onSelect`, named "Run by @jonasberg.bsky.social, An amount. See what it tracks"; a profile's tile opens nothing, as before. iOS the same (`DiscoverSheet.swift`, `FriendsProfile.discoverDetails`; 06 §2.5, 13 §2.10), with one ruling, C-306: the tile's button carries its kind as its value, and what a press in the sheet leads to is done once the sheet has closed. Left open (spec §10.46): the sheet doesn't reach the tracker's own page, doesn't say a unit where no goal does, a rating's range, a game's scorecard or a project's steps by name, and has no Report (the tile's dots have it). Checks: `check-friends` (82, one new), `check-home` (64), `check-social-models`, `check-preview-social`, `check-shell`, `check-trackers`, `check-glyphs`, `check-workouts`, `check-units`, `check-you`, `check-tokens`, `check-controls` (322) and the build; the open sheet shot with `--social --axe --focus-walk` in both themes and sizes, no violation and no focus problem; Track this too from the sheet with `--writes` (one public write, the copy with its `source`), and Escape with `--aria` (no dialog left). iOS: `FriendsProfileTests` and `DiscoverPageTests` (21 in 2 suites), `TrackerTests` (1,032 in 117) on both simulators (one keyboard test failed on the iPhone while both ran at once and passed alone), and of `TrackerUITests` the five classes that draw these tiles with `GalleryAuditTests`' `testTiles` (48 on the iPhone; 46 and 2 skipped on the iPad); the sheet looked at on the iPhone in both themes and on the iPad. Not done: the rest of `TrackerUITests`, a device, VoiceOver heard, Safari. |
| 2026-12-31 | claude/discover-tiles | A Discover tile says only its kind (web and iOS) | The owner, on Discover: a tile shouldn't show a tracker's description or the detail of how it is set up, just its type. A tile there is now its emoji, its name, what kind of tracker it is in D7's words ("An amount", "A form", "Notes"), whose it is and Track this too (spec §6 "Friends", §10.46). It printed the goal after the kind ("An amount · 20 km a week", "A project · 9 steps") and the description under it. `friendsProfile.js#discoverTile` builds it (over `kindWords`, sharing `tileBase` with a profile's tile); `goalPhrase`, `discoverLine` and `discoverParts` are gone with the short figure only they printed, and so are Discover's `TileWords`, its `.disc*` styles and the clock it no longer needs. Every tile is the same height, 202px on a phone and 206px on desktop, and the loading blocks take it. A profile's tiles are unchanged. iOS the same (`FriendsProfile.discoverTile`, `DiscoverPage.byline`; `TileNote` and `Tile`'s `notes`, which only Discover used, are gone; 06 §2.5, 10 §9.9, 13 §2.10), and owner question I-80 (a workout's count goal on Discover) is closed: there is no line left to word. Left open (spec §10.46): the handle at a tile's foot is words, not a way to its owner's profile. Checks: `check-friends` (81), `check-home` (64), `check-social-models`, `check-preview-social`, `check-workouts`, `check-units`, `check-glyphs`, `check-shell`, `check-trackers`, `check-you`, `check-tokens`, `check-controls` (322) and the build; `/friends` Discover shot with `--social --axe` in both themes and sizes, no violation. iOS: the package (6,062 in 499), `TrackerTests` (1,032 in 117) on both simulators, and of `TrackerUITests` the five classes that draw these tiles with `GalleryAuditTests`' `testTiles` (47 on the iPhone; 45 and 2 skipped on the iPad); Discover looked at on the iPhone in both themes and on the iPad. Not done: the rest of `TrackerUITests`, a device, VoiceOver heard, Safari. |
| 2026-12-31 | claude/discover-tiles | Someone else's tracker's tile (iOS) | The same tile in the iOS app, from the web's `e49254e4` (spec §10.46; iOS spec 10 §9.9, 13 §2.10 and §5.6): the tracker's emoji on a chip, the dots level with it and ending on the words' edge, the name at a section's size, a Discover tile's words breaking between their phrases, and whose it is at the foot. `Tile` has `emoji`, `titleSize`, `byline` and a note's `phrases`; `TrackerTile.emoji`, `FriendsProfile.discoverParts` and `DiscoverPage.Words.phrases` are the web's, held to its cases. The loading tiles take the new heights, and the boot screen's profile draws the chip in both apps (the web's `BootPlaces` too). At the largest text a long name takes every line it needs; the gallery's audit there calls a 22-point emoji clipped whatever stands round it, and is passed over for it with the reason (iOS spec 10's update log). No ruling, no question. **Checked**: the package (6,065 tests in 499 suites); `TrackerTests` (1,032 in 117) on an iPhone 17 and an iPad Air 11 simulator; of `TrackerUITests` the Friends, primitives, profile, public pages and remote tracker classes and the gallery's tiles audit, on both; the web's `check-tokens`, `check-shell` and build after the boot shape. **Not checked**: the rest of `TrackerUITests`; a device; VoiceOver heard. |
| 2026-12-31 | claude/discover-tiles | Someone else's tracker's tile (web) | After the owner's notes on Discover on a phone: no emoji, a small name, the three dots out of line. The dots were a 44px menu button in the tile's text slot, aligned by baseline, which pushed the name down and stopped the dots short of the edge. `ui/Tile` takes `icon` (the tracker's emoji on a surface chip), `control` (a corner control whose target reaches into the padding, so the dots sit on the content's edge, level with the chip), `titleSize` (`lg`: 19px display, two lines at most) and `byline` (whose it is, held at the foot above the action). Discover's and a profile's tiles (`PublicTiles`) use them, so every tile in a row lines up; `friendsProfile.js#trackerTile` answers `emoji` (`emojiFor`'s, the one every screen draws) and `discoverParts` keeps "An amount" and "20 km a week" whole where a narrow tile breaks the line, the dot between them drawn by the second phrase and cut off where it starts a line. Loading tiles take the new heights. Spec §5 `Tile`, §6 Friends, §10.46. **Checked**: `check-friends` (81), `check-glyphs`, `check-preview-social` (its one known gap), `check-social-models`, `check-you`, `check-tokens`, `check-controls`, the build; Discover shot in both themes and sizes, at 320px and with the menu open; a profile signed in on a phone and signed out at both sizes; the gallery's tile section on a phone; `--axe` and `--focus-walk` on Discover and a profile, signed in and out, in both themes and sizes: no violation, no focus problem. Signed out on a phone axe leaves ten `color-contrast` nodes to review that `main` doesn't: the taller tiles' third row now runs under the bar, where axe can't read a background (§10.46; the same tiles pass on desktop). **Not checked**: an iPhone itself, Safari, a screen reader; a profile signed in on desktop was run through axe but its shot not read. Not carried: the iOS app (`docs/ios/port/00-conventions.md`, Web baseline); the Trackers board's own tiles, which draw no emoji. |
| 2026-12-31 | claude/adoring-rubin-pw6frh | A fix, web and iOS: a challenge's window inside one month | A challenge that starts and ends in one month read "Reach 100 km between 1 and November 20" where the reader's locale writes the month first (en-US): `groups.js#ruleLine` joined the start's bare day number to the end's whole date. `dayRange` (new) says the month once on the side the locale writes it, "between November 1 and 30", cut from the date's own `formatToParts`, so the short day is in the same digits and calendar; en-GB reads as it did. `check-groups.mjs` runs the group again in processes started in en-US, ja-JP and fa-IR. Spec §7 has the rule. The iOS app follows (`Groups.dayRange`, `DateWords.parts`; iOS README's log): TrackerKit built and tested on Linux, the app not compiled, none of its files changed. `docs/ios/web-faults.md` AX. **Merged with `main`**, twice as it moved (levels, link previews, suggested trackers, teal.fm's plays; then `feedDetailText` removed; nine conflicts, all in logs and specs, both sides kept; `main` had given AW to a path through a list, so this fault was re-lettered): on the last merged tree all 45 `scripts/check-*.mjs` pass (`check-link-previews` among them, which says a card's window in its own words, `1 to 30 Nov`, and doesn't read `ruleLine`), the lexicons lint, the build succeeds, the exporter writes nothing, and TrackerKit runs 6,133 tests in 504 suites with the same 6 issues. |
| 2026-12-31 | claude/wizardly-einstein-vp95oa | A fault: `feedItem.js#feedDetailText`, removed | Met while link previews were built: the helper printed a form's number column that has a `scale` and no `dimension` as the integer it is stored as, "Bench · 5 · 5 · 550" for 55 kg over the harness's Strength tracker. The Friends card was never wrong: it reads a row through `friendsFeed.js#rowWords` ("Bench · 5 × 5 · 55 kg"). Nothing in `src/`, `api/`, `mcp/` or `backend/` called the helper, and nothing in `ios/` called its port, so both are gone rather than mended, with their assertions (`check-friends`, `check-social-models`, `FeedItemTests`), the rows that named them in data-map §7.1 and iOS spec 06, and a note in `docs/ios/web-faults.md` §2. Two of `check-friends`' assertions now ask `feedEntryText` what they asked the helper (no schema, no visibility). **Checked**: `check-friends` 80, `check-social-models` 495 (three fewer), `check-private-fields`, `check-workouts`, `check-routes`, `check-units`, `check-preview-social`, `check-sharing`, `check-you`, `check-bsky-graph`, the build; every check script and the build again on the tree merged with `main`, three times as `main` moved (link previews, suggested trackers and the levels; the link previews' fixes; teal.fm's plays), none of which calls the helper; TrackerKit's 6,128 tests on Linux on the last of those trees with the six failures it had before and no others; the exporter wrote nothing. **Not checked**: the iOS app, which only a Mac compiles; nothing under `ios/Tracker` changed. |
| 2026-12-31 | claude/dreamy-wozniak-4dxp84 | From another app: teal.fm's plays in both collections; a path through a list (web-faults AW) | A hand-off brief said teal.fm's plays are written to `fm.teal.feed.play` now, while the app knew only `fm.teal.alpha.feed.play`. **Verified first**: teal.fm's lexicon authority publishes `fm.teal.feed.play` (only `trackName` required; `playedTime` an optional datetime; `artists` a list of `{ artistName, artistMbId? }`; no `createdAt`) and no `fm.teal.alpha.*` schema; teal.fm's own repository calls the new one stable and the alpha one legacy, and its site still reads both. A third-party index counted about 14 million creates in 30 days on the new collection against about 13 thousand on the old. Not found: a date the old one stops. The published schema's own description still says it may change. **The fault was worse than the brief said**: a play has no `createdAt`, so a count on the new collection, read by `createdAt`, counted nothing at all. **Done**: `utils/connection.js#KNOWN_SOURCES` has both (eight sources), each named `teal.fm plays` and dated by `playedTime`; the older one's line in the picker is `Each song you play, in the older collection`, its name unchanged, so a tracker on it reads and saves as before. `connectionForm.js`' examples and `ConnectionFields.jsx`' icon and placeholder cover both. The two Music lover ideas (`onboardingPresets.js`) name the new collection, since that is where plays are now: an account that scrobbles only to the old one picks it by hand. The number lexicon's description examples follow (the published copy lags until `scripts/publish-lexicons.mjs` is run). No scope, SQL or backend change: reading a repo needs none. **Then, asked for by the owner in the same session, web-faults AW**: no real play carries a top-level `artistName`, so the idea "Discover 100 new artists" and the field's placeholder counted nothing, and so did `artists.artistName`, which Suggest fields offered, because a dot path stopped at a list. `getByPath` now reads through one: a part that is not the list's own (an index, `length`) is read from each thing it holds, so `artists.artistName` is every artist of a play and every suggested path can be read. Conditions pass on any of them, as they did on a list; a total and a date still read one value. The idea and the placeholder name `artists.artistName`. The checks' and the preview fixture's plays are shaped as real ones (no top-level `artistName`, no `createdAt`), which is why the old checks had passed. **Trackers already saved with `artistName`** (the owner said to update them): on either of teal.fm's collections that field is read as `artists.artistName` (`connection.js#fieldPath`, in `deriveEntries`, `cleanConnection`, and the form's `editableConnection` and `summaryRows`), so such a tracker counts on its next sync, its settings open on and say the path it reads, and its record takes that path the next time its connection is saved. No record is rewritten by itself, and opening the settings is no change. **Left**: a condition typed on `artistName` is as typed; and teal.fm's lexicon still allows the deprecated `artistNames` (a list of texts) in place of `artists`, which teal.fm's own reader falls back to and this does not read (none of 80 recent plays sampled had it). **Checked**: all 40 `scripts/check-*.mjs` pass (`check-connection` 252, was 205; `check-sync` 70, one new, an old tracker synced through the store against a fake host); the lexicons lint; `npm run build`; the harness's `/trackers/new/all?kind=auto --variant connected`, both sizes and themes, picking teal.fm plays (3 plays today) and How many new ones over `artists.artistName` (6 different values). iOS in the same change (specs 00, 05, 12, then `Connections`, `ConnectionForm`, `ConnectionWords`, the picker's icon, then the exporter, four files): TrackerKit's tests on Linux, 6,062 in 499 suites with the 6 known issues; the app's one changed file parsed, not built. Not tried against a real account's plays from the app. **Merged with `main`**, twice, since it moved while this was checked (the free limits, link previews and their fixes, suggested trackers, levels; six conflicts, all in logs and specs, both sides kept): D-45's suggestions already read both of teal.fm's collections and compare connections by `connectionDefinition`, so they take the new rule as it is; `KNOWN_SOURCES` has ten sources. On the merged tree all 45 `scripts/check-*.mjs` pass, the lexicons lint, the build succeeds, the exporter writes nothing, and TrackerKit runs 6,129 tests in 504 suites with the same 6 issues. One thing of `main`'s was put right on the way: `PreviewWorldTests.thereAreChecks` expected 91 worlds and the fixture has had 92 since D-45's `other-apps`, whose session ran no Swift; that world passes. |
| 2026-12-31 | claude/fervent-brown-gqqmb2 | P19.2 (D-44): the first deploy | The owner said to merge; P19.1 went to `main` and both Vercel projects deployed. **Asked from outside** with `curl` under seven link readers' and two browsers' `User-Agent`: the routing rule, a group's address, the shell, the emoji, the index at the edge, and cards for two real accounts, three of their trackers, three entries and a declared group all work (`docs/OG.md`, "What the first deploy showed"). **Two faults found there and mended.** Every face was initials: Bluesky's picture host answers a WebP whatever is accepted, the address it gives has no format at its end, and the renderer can't draw a WebP, so `og/read.js#drawable` asks such an address for its `@jpeg`. A bio of handles ran off its tile to the card's edge: Satori never starts a line with a word led by `@`, `#`, `-` and a few more, so `og/board.js#flow` lays such a text out word by word and cuts it by the two faces' real widths (`ADVANCES`). The checks missed both because the sample picture host answered a JPEG for anything and no sample text had such a word at a line's end; they now ask an address of Bluesky's shape on a host that answers as it does, draw a card of handles and look for ink past a box's edge, and hold the widths to the font files (29 checks; each mend put back fails one). **Not seen**: the mends deployed; a link pasted into any real service; a challenge, a route or a custom colour from a real record (the index has none). The session's network was moved from the Default environment to this repository's own, with the live site, the emoji host and Bluesky's two hosts allowed there. |
| 2026-12-31 | claude/festive-cannon-jqq64j | D-46 live | "Apply and merge". **Found before applying**: the live levels view wasn't `sql/023`'s but one from `trackerapp_025_review_fixes`, a branch never merged, which counts each follow and like once, leaves out self-referrals and reads one account at a time. `sql/035` as drafted would have undone that, so it was written again to keep it: the same XP for everyone, and one account's level in about 5 ms over 160,000 made-up entries where the draft took 300. `check-leveling` asserts the first two. **Applied**, and the live definition matches the file's. **Left**: the lexicons to publish. |
| 2026-12-31 | claude/festive-cannon-jqq64j | P21.3, P21.4 | "Build badges & goals". **Built** as `docs/design/leveling.md` had it, on the web, in `sql/035` (still not applied, so amended in place), in TrackerKit, and in the iOS app's three screens. **Changed from the draft**: what was reached scores three a month across the account, where the draft had one a tracker and nothing over all of them, which more trackers would get round. **Decided on the way**: a goal met by editing it, by imported history or by a log over a week late isn't written down; a private column's goal never is; an Apple Health figure kept on the device never causes one (iOS C-305). **To go live**: publish the lexicons, then `sql/035` with the web app. **Checked**: every `scripts/check-*.mjs`, the levels view in PGlite against the device's count over the same people, `/achievements` and both check-in summaries in the browser, TrackerKit's tests on Linux (`docs/ios/README.md`, the session log). Not checked: the iOS app, which this session can only parse, and anything against the live index. |
| 2026-12-31 | claude/festive-cannon-jqq64j | P21.2; D-46 decided | The owner took the draft with one change, that levels go on asking for more XP over time. **Built**: a day's first four trackers 20, 10, 6 and 4, an app's worth half, full weeks, caps on what can be made in one sitting, nothing for a log over a week late, and a level that costs 25 more than the last after the fifth (`LEVEL_RISE`); in `utils/leveling.js`, `sql/035` and `Leveling.swift`, and in both previews' stand-in servers. **Changed from the draft**: steps count three a day, not 20 a project, which more projects would get round. **On the way**: a past day logged again lost its `createdAt`, so it would have read as late; it keeps it now, on the web and in TrackerKit. Replacing the levels view would have dropped the live one's `security_invoker`; 035 states it and `check-leveling` holds it. **Checked**: every `scripts/check-*.mjs` (the SQL half in PGlite), `check-tokens`, `validate-lexicons` and the build; Achievements, the leaderboard and You shot in both themes and sizes; TrackerKit's tests on Linux. **Not done**: `sql/035` isn't applied, and the iOS app was only parsed. Next: P21.3 (goals' XP) and P21.4 (badges, the summary's line) |
| 2026-12-31 | claude/festive-cannon-jqq64j | P21.1; D-46 drafted | The owner asked how levels work and whether they feel rich and fun, then for the four faults found to be fixed and new scoring drafted. **Found** by running a year of made-up people (`scripts/leveling/people.mjs`) through the web's count and the real SQL view: the two agree on everything public, but the screens took the server's figure over the device's, so a level-up came one log late and a private tracker's XP vanished once anything public existed; list, form, game and check-in streaks earned no badge, and a badge went when its streak did. **On the way**: `checkin.js#streak` worked the longest run out again for every day, about 80 ms a check-in over three years; it is one pass now, as the iOS port already was, the same on 6,000 random cases. **Drafted**: `docs/design/leveling.md`, with nothing applied. The weights, the SQL and the consumer are untouched. **Checked**: all 41 `scripts/check-*.mjs` with `check-leveling` new among them (its SQL half run in PGlite), `check-tokens`, `validate-lexicons` and the build, on the tree merged with `main`; the level toast coming on the right log, in a browser against the fake backend; Achievements, the leaderboard and You shot. Not seen against the live index. TrackerKit has the same and its tests ran on Linux; the iOS app was only parsed (`docs/ios/README.md`) |
| 2026-12-31 | claude/keen-brown-u3tvsg | P20.1 to P20.3 (D-45), web | **Trackers suggested from the account's other apps.** The owner asked whether first run could look at an account's collections and recent activity and suggest trackers (teal.fm, Rocksky, Popfeed, Semble), saw a mock-up of the first step, and said to build it all, adding that teal.fm's current format is being mended in another session and should be supported. **Built**: `utils/appSuggestions.js` (six suggestions: Songs played, Books, Films, Episodes watched, Links saved, Articles published; each by the dates inside the records, so a collection that is merely there suggests nothing), `readOtherApps` and `importPastFrom` in the store, `hooks/useAppSuggestions.js`, the section in first run's ideas step and its two lines on the setup step, the rows in New tracker's From another app, "The days before · From 1 Dec" in a tracker's settings, Rocksky and Semble in the form's known sources, the `other-apps` preview variant, one line in the privacy policy (`POLICY_DATE` was already this day's). The music suggestion reads `fm.teal.feed.play` first, then the alpha collection, then Rocksky, and counts plays only, so it doesn't depend on the other session's fix. **Renumbered on the way**: this was written as D-43 until main brought the free limits under that number; it is D-45, Phase 20 and spec §10.45, since link previews took D-44, Phase 19 and §10.44 on main the same day. **A clash found after merging main**: the landing's new sample card (P7.7) shows `site.standard.document` by its NSID as the one source the form doesn't know, and `check-welcome` holds it to that, so standard.site's documents were taken back out of the known sources; a tracker suggested from them is named by the suggestion and its source reads as the NSID. **Checked** (after merging main at `0d13f908`): `check-app-suggestions` 193, `check-sync` 75 (six new cases: the 30 days each marked as past, days before them left alone, a non-day refused, Books with everything, made offline, a failed read never none), `check-welcome` 632, `check-connection` 172, `check-tracker-form` 1549, `check-tracker-models`, `check-shell`, `check-account-deletion`, `check-library`, `check-checkin-flow`, `check-home`, `check-you`, `check-terms`, `check-limits`, `check-glyphs`, `check-preview-social`, `check-tokens`, `lint:lexicons`, the build. In the harness (`--variant first-run,other-apps`): the ideas step at both sizes in both themes, Show 2 more, the setup step's lines, Finish with `--writes` (the trackers picked, the 30 days of Songs played marked `backfill`, Books with `backfilledAt`), Home afterwards, the tracker's settings row, and New tracker's rows with Links saved, Books and Songs played pressed; after the merge the ideas step, a Finish and New tracker's rows again, with axe (0 violations on either screen; it leaves six contrast items to review where the longer page runs under the foot's fade, which it can't measure) and a Tab walk (no problems). `export-trackerkit-data.mjs` was run for the new variant (three files). Main was merged once more at `2270de3e` (link previews, D-44), and the check scripts above, `check-link-previews`, `check-sharing`, `check-friends`, `check-groups` and the build were run again there; the harness was not. **Not checked**: no real account or host; the section arriving after picking had begun (its place under the typed field is from reading the code, not a shot); no Swift: the iOS app is unchanged, and the exporter's new vector has not been through TrackerKit's tests, since this session could not fetch a toolchain. **Next**: P20.5 (one real sign-in), P20.6 once the teal.fm fix is in, P20.4 (iOS, on a Mac). |
| 2026-12-31 | claude/fervent-brown-gqqmb2 | P19.1 (D-44): link previews | The owner asked whether pages had dynamic share images. They didn't: only links made by the app's share buttons (`/s?…`) got a card, and a page's own address, copied from the browser, got none. Three looks were drawn (a sheet, a board, a card) and the owner picked **the Board**: the light canvas, an ink panel saying who or what it is, the record as the app's board tiles in the tracker's colour. **Built**: `src/utils/pagePreview.js` (pure: an address to its card, the cards as models, the privacy rules), `og/read.js` (what a card reads with no session: the account's host, Bluesky's AppView, this app's index; https to a name only, no redirect followed, a size and a time on every read), `og/board.js` (the look), `og/tags.js` and `api/page.js` (the app's shell with the page's tags, handed to link readers by `vercel.json`'s `User-Agent` rewrites; a person still gets `index.html`), `api/og.js` (`?path=<address>`; the share links' cards redrawn in the same look, their params unchanged), default tags in `index.html`, `APP_ORIGIN`. **Held to the broadcast rules**: a tracker off its owner's profile, an entry moved off it (D-38), anything in a space, an undeclared group and an address that names nothing all get the app's own card byte for byte; a form's private and off-profile columns never reach a card. **A finding**: a group's name, about and members are not public, so its card says its handle only, not the "24 members" the drawn option showed. **A fix on the way**: an entry's card first printed a form's stored integer ("550" for 55 kg) by using `feedItem.js#feedDetailText`; it uses the Friends card's `rowWords` now. `feedDetailText` still does that, and no web screen calls it. **Checked**: `check-link-previews` (26 checks, over the harness's fakes, in UTC and en-US; three deliberate breakages each failed it), `check-sharing` 40, `check-tokens`, `check-shell` 1003, the build; cards looked at as PNGs, with their emoji once the owner allowed the emoji host from the build machine. After seeing them, a measurement's week (a weight) became a line between its own low and high, as the board draws a trend, where bars from zero said nothing. **Not checked**: anything on Vercel (the rewrite's rule, the address the function is handed, the shell fetch, `redirect: 'manual'` at the edge, whether `api/og.js`, about 50 KB gzipped larger, still fits the plan's edge size limit), and no real service has fetched a page: P19.2. The iOS app is untouched (it shares the same links; no spec quotes the card's look). **Numbers**: written as D-43 and Phase 18, then renumbered D-44, Phase 19 and spec §10.44 when main's free limits took those the same day; brought onto main at `0d13f908` and the checks run again there. |
| 2026-12-31 | claude/brave-darwin-nmj9pq | P18.5 (D-43), iOS | **The free limits in the iOS app**, the web's rules and words held to `utils/limits.js` by a fixture the exporter writes (iOS spec 00, C-304). The store marks and refuses, the screens say why and offer Support, and Siri, the widgets and Apple Health go by the same mark. Written with no Mac. TrackerKit's 6,072 tests ran on Linux, with the six failures it had before and no others. The app's own files are only parsed, so compiling them, running their tests and looking at the screens (`-limits 5/1` in a Debug build) is left for a Mac. |
| 2026-12-31 | claude/brave-darwin-nmj9pq | P18.1 to P18.4 (D-43), server and web | **The free limits.** The numbers come from the backend (`FREE_TRACKERS`, `FREE_BOARDS`, `lib/limits.js`) with the supporter status, and only while Stripe can take a payment, so nothing changes until P18.7. `utils/limits.js` (pure) has the rules and the words; the store marks what is past a limit in `set()` and refuses a log, a new tracker, an unarchive and a board's edit; `isReadOnly` took the place of `archivedAt` where a screen means "takes no log". The Support sheet became an app overlay, since every place a limit is met opens it. **A fault found on the way, before anyone had subscribed**: the Stripe account is shared with Anisota, whose webhook ends a membership on any cancelled subscription with a `user_did`, which is what this app stamped too. It stamps `ethogram_did` now, its webhook skips what isn't ours, and the billing portal takes a configuration of its own (`docs/SUPPORTERS.md`). **Checked**: `check-limits` (109, the store run over a fake host), every other check script and `check-tokens`, the build, the backend's `check-appstore`, `check-account-delete`, `check-account-terms`, `check-native-auth`, `check-spaces`, `check-push`, `check-groups` and `check-hosts`; the harness's new `--limits` at 5/1, 11/1 and 12/1 over the list, the board, tracker pages, New tracker, first run, New area, a challenge and the Support sheet, with axe and a focus walk on three. **Not checked**: a payment, a real webhook, `check-account-sql`'s SQL run (PGlite isn't installed here). |
| 2026-12-31 | claude/brave-darwin-nmj9pq | D-43 and Phase 18, written, not built | The owner chose limits over paid features: 10 active trackers and 1 custom board free, more for supporters, held by the app on what it lets you use rather than only on what it lets you make. Group size on our own host is left open: group-host has no member limit (read at `df9a0ee`), and joins from its console or another app don't pass through our backend. Checked the same day: no Stripe, App Store or Patreon settings in production, and no supporters, so nothing can be sold yet (P18.7). |
| 2026-12-31 | claude/inspiring-turing-xs4dda | P7.7: the landing under its board | The owner asked for the informational parts below the fold to be nicer and more minimal, for the page to sell more of what the app does (connecting any app's records to a tracker, challenges, Atmosphere Groups), and for a short line on the headline's card about owning the data and other apps reading it. **The headline's second line**: "You own the data. Other apps can use it too." (`utils/landingFeatures.js#HERO_SUB_LINES`), under the h1 on `--checkin-dim`. Three wordings were shot in place and the owner picked this one, asking that it not wrap badly on a phone: each sentence is one piece (`.subLine`, an inline block), so the line is one on desktop and breaks between the two on a phone (shot at 320, 360, 390, 1000 and 1280). The hero's padding and gap came in so the board still ends inside a 1280 by 800 window. **What else it does** (new, `screens/landing/Features.jsx`): three cards, each a sentence and three sample rows drawn as the app draws a row, Trackers that log themselves (Posts, New artists, Writing, each with the source it counts in From another app's own words; the one the form has no name for shows its collection, `site.standard.document`, which the public index shows about 4,700 accounts writing in a week), Challenges and Groups (tagged Beta, `GROUP_COPY`'s words), then Check-ins, Books and films, Workouts and routes and Agent access as short items. Reminders are left out: production has no scheduler to send one. Every sample is made up and nothing in the section is a control. **The two word sections**: How your data works and Coming soon to iPhone and iPad were an h2, a lede and three boxed cards each; each is now the h2 and lede beside one panel of three hairline rows from 1000px, and the rows on the page itself on a phone (`screens/landing/WordRows.jsx`, was `WordCards.jsx`; a `dl` of `div > dt + dd`). Their words did not change. **Checked**: `check-welcome` (632, one new group holding the new words to spec §7: no em dash or exclamation mark, the Atmosphere and never the protocol's words, nothing called private, sources as the form names them, the Beta tag, no reminders), `check-tokens`, the build; the landing shot signed out, the whole page, at 320, 390, 1000, 1280 and 1440 wide in light and at 390 and 1280 in dark, and read; `--axe` (no violation; what it leaves for review is on the board's tiles, as before), `--aria` and `--focus-walk` (52 stops, none with a problem; the new sections add no stop). **Not checked**: a real phone, a screen reader, `check-controls` (the gallery; no primitive changed). **Not carried to iOS**: its landing is as it was (iOS spec 00, I-139; 11 §10.1 names the differences); no Swift changed and nothing of it was compiled. **Found on the way, not fixed**: teal.fm's plays are now mostly written as `fm.teal.feed.play`, and From another app only knows `fm.teal.alpha.feed.play` (`utils/connection.js#KNOWN_SOURCES`); the landing names teal.fm in words only. |
| 2026-12-31 | claude/sleepy-cori-19gb0u | D-42 (the app's mark), P7.2's icons again | The owner chose the app's mark from drawn options: a tilted sheet of days on two sheets of paper, on the ink tile, its filled cells an E ("Paper"). **One drawing**: `src/ui/brandMark.js` (geometry, no colour; `markSvg(paints, opts)` builds the file form) and ten `--brand-*` tokens, the same in both themes. `ui/BrandMark.jsx` draws it in the Sidebar and `screens/auth/Brand.jsx` (the dot's CSS in `Sidebar.module.css` and `Brand.module.css` is gone; the tile's radius is 22.37%, was a third). `scripts/icons/render-icons.mjs` now generates everything in `public/` from it, the favicon too (two sheets, larger, since three run together under 24px; its tile lifts in a dark scheme), and the badge as a white silhouette with the E cut out; the four SVG masters in `scripts/icons/` are deleted, and `scripts/icons/lib.mjs` reads the paints from `tokens.css` so no script types a colour. `api/og.js` draws the mark as an image of its SVG (Satori has no filters of its own; the renderer draws the SVG's), `api/share.js` shows `/favicon.svg`. **`brand/`** is the kit for use outside the app (icons, profile pictures, five banners, a README), from `scripts/brand/render-brand.mjs` and `banners.mjs`; the banners copy the landing's sample week by hand, so a change to `landingSample.js` doesn't reach them. iOS: `NeutralTokens.swift` regenerated (71 tokens), `ContrastTests`' table and 10 §3.2, §3.6, §9.12 carried. **At the merge with `main`**, which had gained 1,832 commits: the decision is D-42 and its spec note §10.42 (it was written as D-32 and §10.36, numbers `main` had since given to Delete account, and D-40 and §10.41 went to the terms step, #204, while this was being checked); the tokens are `--brand-*`, not `--mark-*`, since a tracker's mark is now its emoji (D-37) and each label has a `mark` colour; the two banners with a headline say the new tagline; and the iOS app, built on `main` by then, has the mark too: `ios/Tools/export-mark.mjs` (new) writes its `AppIcon.png` and the `AppMark` image, `AppMark` draws it, `Palette` has the ten colours. **Checked** after the merge: the build, all 40 check scripts, `check-tokens`, `check-controls`, the lexicon lint, the sidebar, landing, sign-in, first run and boot screen shot in both themes, a share card rendered locally, and TrackerKit's tests on Linux (6,051 tests, 6 issues: the four known Linux-only ones, and two in `DesignMetricsTests` that come from the tab bar's `--tabbar-h` change, not from the mark). Not done: the artboards (spec §10.42), a trademark search (D-42), and a build of the iOS app, whose Swift was only parsed on Linux. |
| 2026-12-31 | claude/elegant-pascal-m72ww3 (after #204) | P17: live | The owner asked for it all merged and turned on. **Done, in this order**: `sql/034` applied to the live project (before the merge, checked in a rolled-back transaction); #204 merged as `20e07f7` (GitHub then marked #170 merged, its commits being in main); both Vercel projects deployed it; `ENABLE_EMAIL=true` set on the backend's production environment and the backend redeployed. **Checked on production, with no account**: before the merge the new addresses answered 404; after it `/account/terms` 401 with no session and 405 to a GET, `/account/email` 401, `/email/notify` and `/email/newsletter` 401 without their secrets, the client metadata unchanged (45 scope words, no `account:email`); `ethogram.app/privacy` and `/terms` carry the December 31 lines, no page errors. After the switch: the metadata has 46 words, the one added `account:email`; a sign-in started at `bsky.social` and at `pds.atpota.to` came back with each host's authorize address, the email word in the first request (the logs show no refusal); the public database key is refused on both private tables (42501), read and write. The only errors in the backend's logs since the deploy were this session's own three test calls (a host address is not a handle, so the scope registry's lookup fails and the base scope is used, as written). **Not checked**: no sign-in was finished, so the host's page with its email line, an address reaching the table and the terms step in front of a real account have not been seen; both tables were empty after the switch. **Left**: P17.4 (the owner's: one sign-in to look, a read of the policy, Resend), P17.3 (iOS, and the App Store label before any build goes out), P17.5. |
| 2026-12-31 | #204 (claude/elegant-pascal-m72ww3, with #170's commits) | P17.1, P17.2; D-40, D-41 | The owner asked for a step where people accept the terms, and for the account's email address at sign-in so there is a list of the people who use the app. Two questions, both answered the same day: everyone is asked once (D-40), and everyone's address is kept for notices, with anything else only for those who say yes (D-41). **A miss, found before anything was merged**: this session first built the email half a second time, not having found the owner's open draft #170 (two rows below), whose table was already in the live project. The owner chose to keep #170, so its branch was merged into this one and the duplicate removed (`account-contact.js`, the Email sheet, `useEmailSettings`). **What this adds to #170**: the `ENABLE_EMAIL` switch (the email word is an extra, never in the base scope), the ladder that asks a refusing host again without it, a four-second limit on the host read, `sql/034` (the private `trackerapp_terms_acceptances`; `withheld` with its trigger, for someone who asks that their address not be kept; the deletion functions with both tables, so 028, 031 and 032 need no re-run), `/account/terms`, the gate's `terms` phase and its page with the newsletter's tick where an address is held, `mayWrite` in `useEmailChoices`, the two email rows on Settings only, one policy from both branches (`POLICY_DATE` December 31, `TERMS_VERSION` 1). **Checked**: `cd backend && npm run check` whole (`check-account-terms` 135, `check-account-sql` 741 with 027_account_email, 028_email_sending and 034 run in PGlite); `check-oauth-scopes` 142 (#170's, moved to the switch; a failed send's reason now never repeats an address); `check-terms` 238, `check-shell`, `check-you`, `check-account-deletion`, `check-welcome`, `check-sharing`, `check-spaces`, `check-bsky-graph`, `check-social-models`, `check-tokens`, `check-preview-social`; the build; the terms page and the newsletter sheet at both sizes in both themes with axe (0 violations) and a focus walk (0 problems); `--all` with `--terms accepted --email kept`. `sql/034` was applied to the live project before the merge and checked there in a rolled-back transaction (`docs/SETUP.md`). **Not checked**: whether a host lets someone decline the email line; the words have had no legal review; no Swift ran (the iOS app is unchanged). What was applied and turned on, and what real hosts answered, is in `docs/SETUP.md`'s status. **Next**: P17.4 (the owner's: Resend, a read of the policy), P17.5 (notices to everyone, onboarding mail, bounces), P17.3 (iOS, needs a Mac; with the switch on an iOS sign-in's address is kept too, so the App Store privacy label must say so first, `docs/ios/app-review.md`). |
| 2026-12-31 | claude/gallant-allen-qqi42b | P16.1 (D-39); the boot screen's sidebar | **Trackers opens on the board** (the owner's ask, D-39): the place's own page is `/trackers/board` (`nav.js#TRACKERS_PATH = BOARD_PATH`); `/trackers` is still the list (`LIST_PATH`), so no address changed what it opens. What only the list does goes to it by name: "See archived trackers" (Home, the log sheet), the board's "See them in the list", an area's Back and Open on Trackers. The switch still reads List, Board. **The boot screen on desktop** (the owner's report: a skeleton with no sidebar when the app first loads): `gate.js#bootChrome` answered `'bare'` for a signed-in account whose preferences weren't read yet and for a sign-in that had just come back, so from 1000px the loading shapes spanned the window and jumped aside when the app landed. It has a third answer, `'side'`: the sidebar from 1000px and no tab bar (`<Shell booting tabs={false}>`), so a phone still shows no tabs before first run. Two more of the same kind mended: the one render between the session's answer and the store starting drew the bare page for everyone (`store.status === 'idle'` now keeps what the wait drew, so `hadSession()` is what the device knew as the page loaded), and a sign-in's return is known before the session check (`oauth-client-backend.js#isSignInReturn`, which only looks; `useAuth.js#signingIn`). The cost: a brand-new account sees the sidebar for the moment before first run takes the page on desktop. Checks: `check-shell` 984 (the three answers, the idle render, `isSignInReturn` against a stranger's link, the board as the place's page and its transitions); every other `check-*.mjs` (`check-services`' two stubs of the client gained the new export), `check-tokens` and `npm run build`; the harness's `--all` at both sizes (160 shots), the signed-out sign-in round trip at both sizes, and `--first-load hold --variant first-run` shot at both sizes and themes, where the desktop has the sidebar and the phone no tab bar. Seen while there, and left: the list keeps a 760px measure on desktop while the board takes the content's 1120px; no artboard draws the desktop list, so the measure is the build's, and the owner asked about it. Not done: the iOS app (P16.2; no Swift toolchain in this session, and its gate has no sidebar to draw), and a sign-in against a real host. |
| 2026-12-31 | claude/blissful-newton-2356u7 | The cards' last sentence; the landing's iPhone and iPad section | **The cards.** A card with no figure, and the invite's card, said "Your records stay in your own account, not in the app.", and the privacy page says the server keeps its own copy of public records: ", not in the app" is gone (`utils/shareText.js`, two places; the Swift's `ShareText.yours` and specs 06 and 13). **The landing** (the owner's ask): a second section of words under How your data works, "Coming soon to iPhone and iPad", in the same shape (an h2, a lede, three cards: Apple Health, Shortcuts and Siri, Widgets; `screens/landing/IosSoon.jsx`, spec §6 "Landing" has the words). Each card says only what the built app does (docs/ios/port/21, 25); nothing in it is a link while the app isn't on the App Store, so when it is, this section wants a link and new words. The card list moved to `screens/landing/WordCards.jsx`, which `DataLevels` and `IosSoon` both draw with. Shot signed out, the whole page, both sizes and themes, with `--axe` (no violations). The iOS app's landing doesn't draw the section (00 §7, C-303). Nothing of the Swift was compiled or run (Linux, no toolchain). |
| 2026-12-31 | claude/blissful-newton-2356u7 | The tagline | The owner's line, "Track anything in your life, alone or with friends.", in place of "Check in once or twice a day. Track anything." The owner also ruled out copy that explains the word ethogram or takes a naturalist's or field-notes voice (D-14). `APP_TAGLINE` (`src/constants/app.js`), so `APP_DESCRIPTION`, the manifest, `index.html`'s description, `/s` and the OG card's default line, and every card that ends on the tagline follow; the landing's h1 (typed in `Landing.jsx`) and its tab, now "Ethogram · Track anything in your life". The headline wraps to three lines at both sizes and the dark tile keeps its size (shot signed out, both sizes, both themes). `check-sharing`, `check-welcome` and `check-shell` pass. iOS: `AppInfo.tagline`, the landing's scene title, the tests and specs 00, 01, 05, 06, 11 and 13 carry the words; edited on Linux with no Swift toolchain, so nothing of the Swift was compiled or run. Open: the invite card still says "Your records stay in your own account, not in the app.", and the privacy page says the server keeps its own copy of public records. |
| 2026-12-31 | claude/charming-archimedes-3huvtm | P7.6: the landing takes presses | The owner asked for the signed-out landing to be a little interactive: tiles that track when pressed, figures that add up, one a live timer already running. Six of the board's tiles take a press now (Run, Water, Stretch, Mood, Reading, Kitchen reno); Weight and Garden log don't. A press is an entry in the sample as the store would write it, drawn again by the board's own `tileModel`, so nothing on the page is a mock-up: Run logs the 5.9 km its dashed bar waits for and the challenge ranks it ("Now 2nd. 4.8 km to 1st."), Water adds a glass to the day's 8, Stretch ticks today, Mood rates today, Kitchen reno ticks a step, and Reading's clock opens 12 minutes in and counts, Stop logging the session. Every press comes back to where it began, so there is no reset control. `utils/landingPlay.js` (pure) and `hooks/useLandingPlay.js` are new; `ui/Tile` takes `pressed` (a toggle's `aria-pressed`); `landingModel.js` and `landingSample.js` are untouched, so the iOS fixtures made from them hold and no exporter needs running. The sample line says "Press a tile to try it: nothing is saved." **Checked**: `check-welcome` (603, two new groups), `check-tokens`, `check-controls`, `check-shell`, `check-home`, `check-trackers`, the build; the landing shot signed out at both sizes in both themes, before and after seven presses, and read; `--axe` (no violation; the one more item it leaves for review on a phone is the clock's line under the sticky foot), `--aria` and `--focus-walk` (52 stops, none with a problem). The harness pins the clock, so the counting was read off the production build in a browser with a live one: "Running · 12:00", then "12:03" 3.2 s later, Stop logging the session. **Not checked**: a real phone or a screen reader. **Not carried to iOS**: its landing is as it was (iOS spec 00, I-136; 11's landing section says so). |
| 2026-12-31 | claude/group-host-live | New group starts groups on our own host (D-34) | The switch `group-host/README.md` left for last, both halves together. **The policy** (`src/constants/legal.js`, `POLICY_DATE` December 31, 2026): a group started in the app is kept by a host we run at `groups.ethogram.app`, under this policy, and any other group by its own host; a Groups we host line under What our server keeps (the group's account, members and roles, invites, requests to join and their words, reports to its moderators and who was removed, sign-ins for up to 90 days unused); the group host's logs, 30 days; DigitalOcean named under Services we rely on; backups kept up to three weeks; Your choices says a deletion leaves a person's groups, so leave or delete one first; the terms' Moderation says we can take down a group on our host. `account-deletion.md` §15.1 has what each period rests on, §6 that a deletion calls no group host, ours included. **The host**: `setup.sh` now holds the droplet's journal to 30 days in a day's files (it was pruned by size alone, so a line could outlast the 30 days the page names); sent and run on the droplet, no container restarted. **The setting**: `GROUP_HOST_URL=https://groups.ethogram.app` on the backend's Vercel project. No scope changed (`rpcScope` is `aud=*`), so nobody signs in again; groups started at `canopy.site` stay there. Left for the owner: whether Delete my Ethogram data should leave or delete a person's groups on our host for them. Checks: `check-you` 75, `check-account-deletion` 142, `check-atgroups` 25, the backend's `check-groups` 23 and `check-hosts` 177; `/privacy` and `/terms` shot signed out, both sizes and themes (the harness's only complaint was the web fonts not loading). Not run: the backend's `check-spaces` (`@atproto/space` isn't installed in this checkout) and `check-native-auth` (it hangs here, on `main` too); New group from the app with a real account. |
| 2026-12-31 | claude/group-host | A group host of our own (infra, D-34) | `group-host/`: what a droplet needs to run Bluesky's group-host 0.16.0 at `groups.ethogram.app`, so New group starts groups that live with us at `<name>.ethogram.app` (the owner's ask). Settings, a Caddy proxy that fetches a group's certificate on its first request (no DNS credentials on the droplet), and setup, upgrade and backup scripts; its `README.md` is the runbook. **Installed the same day** on a droplet of its own (`ethogram-groups`, 162.243.106.183, 1 CPU, 2 GB, 30 GB), with the `groups` and `*` records of `ethogram.app` pointing at it: the host answers at `https://groups.ethogram.app`. The first `setup.sh` run stopped before starting anything (group-host caps the host at 2 CPUs, which Docker refuses on a machine with one and compose's own check doesn't catch); `GROUP_HOST_CPUS` in `.env` mends it. **Checked** from outside: health over a Let's Encrypt certificate, `describeServer` (`.ethogram.app`, `inviteCodeRequired: false`), the console, the firehose websocket through the proxy, no certificate for a made-up name, the app's own names unchanged; on the droplet, one backup run. The owner then started the first group in its console, `community.ethogram.app`: its address fetched a certificate of its own on the first request, and the network resolves its handle. **Not done**: `GROUP_HOST_URL` is still `canopy.site`, so nothing has been started from the app; `upgrade.sh` and a restore have never run. **For the next session**: the README's "Pointing the app at it". The owner's choices are in the README (`GROUP_HOST_INVITE_REQUIRED=false`, since `createGroup` takes no invite code; the operator is the `ethogram.app` account). Going live also wants the privacy page's group-host words and `POLICY_DATE`, and a look at `account-deletion.md` §6, which says a person's place in a group stays, written when every host was someone else's. One rule from now on: nothing of ours sets a cookie for `.ethogram.app`. |
| 2026-12-31 | claude/tabbar-browser-inset | The tab bar in a mobile browser | Owner's screenshot (iOS 26 Safari): too much space under the tabs. The bar kept at least 24px for the home indicator, also where there is none: Safari reports no bottom inset while its own toolbar shows. The least is now 8px, as above the tabs, in one token (`--tabbar-inset`, `ui/tokens.css`) that the bar, the clock strip, the sticky Saves and the scroll padding read; `--tabbar-h` follows it (spec §4.1). **Checked**: `check-tokens`, `check-shell`, the build, and Home and a tracker's Goal shot before and after: with a 34px inset not a pixel moves. Not seen on a real iPhone. **Seen, not changed**: the tab bar's fade can dim the foot of a sticky Save that has nothing under it (a tracker's Goal, after a pick), and the feet with a floor of their own (30px) may look loose in Safari too. |
| 2026-12-30 | claude/testflight-ready | P15.2, D-38; the polish pass's two rules (iOS) | The iOS app level with the web again, and ready for a first TestFlight build but for the owner's steps (`docs/ios/README.md`, "Yours to do, in order": 11, 12, 13's record, 15). A tracker's old check-ins leave the feeds with it; what a load brings in is never celebrated; one confirmation shows at a time; and the Friends feed reads on, or offers Try again, where it used to say there was nothing. **Checked**: TrackerKit's 6,063 tests; `TrackerTests` and the whole of `TrackerUITests` on an iPhone and an iPad simulator, with `FriendsUITests` again over the feed's last fixes; an unsigned release archive with the real addresses through `check-release.mjs`. **Not checked**: a signed build, a device, a real account. Not carried: a toast's swipe, and the web's motion in place. |
| 2026-12-29 | claude/feeds-follow-tracker | P15.1, D-38 | A tracker taken off its owner's profile takes its old check-ins with it, in the feeds and on the profile, as the privacy policy already said. The app reads a view that was already in the shared project; `sql/033` makes it on a fresh one. **Checked**: the web's `check-*.mjs` but two, `check-account-delete`, `sql/033`'s own group of `check-account-sql`, and the feeds' query against the live view with the app's key. **Not checked**, for want of memory where it was built: `check-sync` (the store it tests compiles to the same code as before), `check-services` but for the three tests that load what changed, and the rest of `check-account-sql`. Nor the harness's screens (no Playwright there). Next: P15.2, iOS. |
| 2026-12-29 | claude/group-buttons | Rows that do one thing (web and iOS) | After the group's rows below the owner asked where else it helps. A project's steps (the page's Edit steps, settings, New tracker) and a time tracker's categories had two arrows and a menu or a × beside every field, so a name had half the row: a field has one control now, and Change the order (spec §6, "Putting a list in order") is a mode of its own, as on Check-ins. `screens/shared/OrderList.jsx` is Check-ins' list lifted out, with a moved row sliding to its place, and the Rules sheet's order page is it now too; iOS's `OrderList` drags too. A match's Change and Discard are in three dots. Sign out and Forget in the Accounts sheet's and Welcome back's Edit, and Remove beside a picture, are filled; Add trackers and challenges and Add a step linked to a tracker are outlined. Left as they are: an area's Edit, Arrange, metrics (no fields to crowd), and Remove on a settings card and Discard on the clock's card (a fill doesn't show on either). Checked: the pure checks of every screen touched, `check-tokens`, `check-controls`, the build, and each screen shot in both themes and sizes with `--axe` and `--focus-walk`; a row taken to each end of its list with motion on, on the project page, New tracker and Check-ins, its button never under the page's foot or a running clock's strip (the harness reduces motion unless `--motion` is given, so ordinary shots never slide a row). Not checked: Safari, a screen reader, Edit profile's and first run's Remove on screen. |
| 2026-12-29 | claude/group-buttons | D-34, a group's actions (web and iOS) | The bare words the Rules sheet's change left, which the owner asked to have look like buttons. In either kind of group, what is done to a member (Change roles, Remove from group) is in three dots on their row, `More for {name}`: filled buttons were tried first, two to a row, and the owner found they crowded the list. Turn down (an invite, a request), Take back, Sign out as the group and Delete the group are filled buttons (`secondary`). `ui/Menu` takes `describedBy`, the line that says why its items wait offline. **Checked**: `check-atgroups`, `check-groups`, `check-spaces`, `check-shell`, `check-friends`, `check-preview-social`, `check-tokens`, `check-controls`, the build; the harness on both pages in both themes and sizes, the menu shut and open, with axe, a Tab walk, a removal read from `--writes`, and offline; iOS: `docs/ios/README.md`. **Not checked**: a real group host. |
| 2026-12-29 | claude/policy-consumer-lines | P11.4 (part) | The privacy policy says what only the consumer does, now that it is live: a silent host (six weeks), an account that is gone (two weeks), one paused or taken down (90 days), and sign-in steps gone within a day; `POLICY_DATE` moved. "If your account host deletes your account" became "tells us it no longer has your account": a host that still lists it, as `deleted`, is `paused` to the consumer, and takes the 90 days (contract §15.1). **Checked**: `check-you`, `check-account-deletion`, `check-shell`, `check-tokens`, the build. Next: `docs/ios/README.md`, "Yours to do, in order", 6. |
| 2026-12-29 | claude/polish-pass | Polish and motion (web) | After the owner's notes on the phone: the tab bar's current tab is one shape under the icon and the word (spec §4.1; D1's 60×30 pill is gone); toasts go with a swipe, have a bigger close button, are as wide as their words on a phone, and a new confirmation replaces the last (`toastStore`'s `brief`); a goal, streak or checkpoint is no longer celebrated for what a load brings in (`completions.js#rebaseOnLoad`, `GoalWatcher` on `settledAt`: it used to fire at launch for entries logged on another device); the checkbox is drawn, not native (`ui/Checkbox`, shared by ChoiceCard and the check-in's workout card). Motion (spec §3.5): in a check-in the answered card leaves as the next comes in (`ui/CheckinCard`'s ghost; the way is `checkinFlow.js#cardEnter`, known in the render that draws the card, and `useCheckinFlow`'s late `enter` state is gone); one screen's other view crossfades (`pageTransition.js`' `swap`: Trackers and Board, a profile's views, settings sections); `ui/Swap` (Friends' scope) and `ui/Tick` (a row's line, a tile's number, a head's value after a log); a disclosure's content eases in; the like's heart springs. The harness has `--swipe`. **Checked**: `check-shell` (953), `check-checkin-flow` (448), `check-timeprojgame` (223), `check-checkin`, `check-home`, `check-trackers`, `check-friends`, `check-controls` (322), `npm run build`; shots and `--motion` frames on a phone in both themes. `check-tokens` fails only on `src/constants/schemes 2.js`, an untracked duplicate the sync made. **Not checked**: an iPhone itself (the swipe and the springs were seen only in headless Chromium), desktop frames of the leaving card, the iOS app (unchanged: its tab bar is the system's). |
| 2026-12-29 | claude/rules-sheet | D-34, the Rules sheet (web) | An Atmosphere Group's Rules sheet, after the owner found its Move up, Move down and Remove were bare words that didn't look like buttons. It is three pages now: the rules, each row opening its editor with nothing under it; Change the order, a button under two rules or more, with Check-ins' round up and down buttons, whose moves stay on the device until one Save; and the editor, which holds Remove this rule. `groupStore.js#setRuleOrder` over `atgroups.js#orderRules` takes the place of `moveRule` and `reorderRules`: a put for each rule whose number changes, and the roster read again when a save stops half way, which Save can then finish. The harness's `--writes` lists what is written as a group too. **Checked**: `check-atgroups` (the new store action against a fake host), `check-groups`, `check-spaces`, `check-shell`, `check-preview-social`, `check-tokens`, the build; the harness on every page in both themes and sizes with axe, a Tab walk of the order page, four rules with a title at its 64 characters, twelve rules, a 360px phone, a short window and text at twice its size, a save refused at each of its writes and pressed again, rules changing under each page, and a save read from `--writes`. **Not checked**: a real group host. Left for the owner: the other bare words in Run the group (Members' Roles and Remove, Sign out as the group, Take back). |
| 2026-12-28 | claude/ios-spaces-groups | P13.4, P14.4 (built and run), D-34 on iOS | The iOS app on `acf0bef2`: private spaces in the live form and Atmosphere Groups (iOS spec 13 §6.10; rulings C-290 to C-302), and the first Xcode build of D-36 and D-37, with what it found mended (the emoji sheet's search, Return in a sheet over New tracker, the status bar over a pale colour, emoji in a tinted widget). **Checked**, on 28 and 29 December 2026: the package (6,035 tests), `TrackerTests` (1,026) and `TrackerUITests` (347) on an iPhone 17 and an iPad Air 11, where one interface test failed by its own typing and was mended; every web check; an unsigned release archive. **Not checked**: a device, a real account, a real group host. On the web, `check-sync`'s clock case no longer depends on how fast it runs, and `docs/ios/web-faults.md` has what the port found and left (AA to AU). Next: the owner's list in `docs/ios/README.md`. |
| 2026-12-28 | claude/friendly-hypatia-bmkxxo | P14.4 (written, not built) | Emoji and any colour in the iOS app. TrackerKit: a hex's roles (`CustomColor`, held to `customColor.js` by `custom-colours.json`), the emoji tables and rules (`tracker-marks.json`), the form's and first run's emoji; 5,572 tests on Linux, all passing but the four Linux-only `TypedNumberTests` checks. The app (every row, tile, card and widget, the two sheets, New tracker's "Pick an emoji") and its tests were only parsed: nothing was built with Xcode, so P14.4 stays unticked. The web's two sheets now take their words and rules from `src/utils/pickers.js` (no behaviour changed; `check-glyphs` asserts it), which is what the Swift is held to. The iOS app's two web-writes fixtures were pressed through the harness again. iOS rulings C-285 to C-289, owner question I-135 (the system colour picker or a field of our own). CLAUDE.md's `ios/` and `docs/ios/` bullets now describe the app as built. **Merged with main** (#192 and #193) the same day: Bluesky follows and blocks had taken D-36, Phase 13, spec §10.38 and iOS rulings C-283 and C-284, so this was renumbered first to D-37, Phase 14, §10.39 and C-285 to C-289 (commits before that name the old numbers). After the merge: the 39 check scripts, the token check, the lexicon lint and the build pass; the harness's `colours` and `bluesky` variants draw; TrackerKit has 5,615 tests on Linux, all passing but the four Linux-only ones; the app was only parsed. |
| 2026-12-28 | claude/friendly-hypatia-bmkxxo | P14.1 to P14.3, D-37 | Emoji and any colour, from the owner's mock-up. A tracker's mark is its emoji everywhere (a stand-in from its name or kind until one is picked; nothing written for old trackers, and settings never ask); New tracker asks for one ("Pick an emoji"). A colour can be a hex in `color` (no lexicon change): its roles are derived and checked over a 7,102-colour sweep in both themes, and about a quarter of colours are drawn a shade darker or lighter so words read. A legacy hex now draws as itself, not its nearest label. Found on the way: a form submitted in a sheet also submitted the page's form behind it (React carries submit through a portal), fixed in `ui/Sheet`; a caller's `kind` could beat a project's substrate when picking a glyph, fixed in `glyphNameFor`. Verified: every check script, `check-tokens`, `check-controls`, the build, the harness in both themes and sizes (`--variant colours`), axe and a Tab walk on both sheets, a create and a save read from `--writes`. TrackerKit's tests on Linux: the token and preview-world tests are green again; `LexiconFixtureTests#item1EveryFile` fails as it did before this work (it expects 27 lexicon files; there are 28 since the spaces change of 2026-12-27) and `TypedNumberTests#groupedAsItsLanguageGroups` is the documented Linux-only one. Not done: the iOS port (P14.4), skin tones, and no artboard exists for any of it (spec §10.39). |
| 2026-12-28 | claude/happy-hypatia-j40z0q | P13.4 (D-36) | iOS counts your Bluesky follows and blocks too, over the same setting: first run's profile step, the Settings row and sheet, Blocked accounts, the toasts, and the AppView reads through sql/032's views. A spec of its own, `docs/ios/port/27-bluesky-graph.md`. **Checked** on Linux: TrackerKit's tests, and the preview's worlds against the web's. **Not checked**: the app target, only parsed, over a `main` whose app was built and tested on a Mac the day before (#192). In the web, Try again in the settings sheet asks again when the AppView couldn't say (`useBskyGraph.js`): it did nothing. Next: P13.3. |
| 2026-12-27 | claude/happy-hypatia-j40z0q | P13.1, P13.2 (D-36) | Your Bluesky follows and blocks count here, read live, once you say so in first run or Settings. **Built** as D-36 says; no new collection and no new scope. **Checked**: `check-bsky-graph` (new), the consumer's bench, `sql/032` in PGlite over `001` to `031`, the harness's `bluesky` variant in both themes and sizes with `--axe`, and the subscription by account against two live Jetstream hosts (nothing before the hello; one quiet account brought nothing; an empty list is everyone, so the consumer never sends one). **Not checked**: the consumer against the real database, and a real account's lists end to end. Next: P13.3, then P13.4. |
| 2026-12-27 | claude/keen-hawking-zpb19n | D-35, P12.1, P12.2 | New trackers start Public, and a health one (named for sleep, mood, weight and the like, in bpm or mmHg, or linked to Apple Health) has no default: whatever makes one asks. The account's default is read through `healthData.js#startsAs`; a stored record with no `visibility` still reads as Off your profile, so don't "fix" those reads. iOS's `first-run-writes.json` and `new-tracker-writes.json` hold what the web writes now: every run this changes was pressed through again (three of first run's, two of New tracker's). A web copy no longer carries another app's Apple Health link. Next: P12.3. CLAUDE.md was left alone; the words for it are in `docs/ios/claude-md-words.md`. |
| 2026-12-27 | claude/beautiful-sagan-gknrg3 | A sheet over the iOS keyboard | Owner's report (iOS 26 Safari, Add a book): with a sheet's field focused the page showed, undimmed, between the sheet and the keys. Cause, read in WebKit's source: the keyboard never resizes the layout viewport, the sheet's fixed layer ends where the keyboard's cover begins, and with the content inset fill on (iOS 26) `RenderLayerCompositor::viewportConstrainedSublayers` gives every fixed layer a clipping layer at that edge while the page is drawn on under the glass (keyboard, its bar, Safari's pill). So nothing fixed can cover it, a bleed on the sheet included. Fix: a fill beside the layer in the sheet's portal, `position: absolute` (page content), kept where the layer ends (`ui/useKeyboardFill.js`, rules in `utils/keyboardFill.js`, `ui/Sheet.module.css`): the scrim's dimness across the page, the sheet's surface under the sheet, on from the moment a keyboard field takes focus, a screen tall, past the page's end (a screen at most) only once the keyboard is measured up; iOS only (`@supports (-webkit-touch-callout: none)`), a Dialog has none. Checks: `check-shell` (the fill's rules), `check-tokens`, the build, and `check-controls` 322, which now simulates that keyboard on the gallery's sheet (the layer pushed up 340px and clipped, a faked `visualViewport`, the iOS-only rules copied out of their `@supports`: on at focus with the page no longer, where the layer ends and down to the screen's bottom, following a scroll, a screen past the page's end at the most, gone with the keyboard and on close; never on off iOS or under a dialog; with the fill switched off, 8 of them fail); shot before and after in both themes and at a tablet's width, and the harness's Add a book unchanged in both themes. **Not run on iOS**: what WebKit paints, and the timing of `visualViewport`'s events as the keyboard rises, need an iPhone (Safari and the home-screen app, a long page and a short one, both themes). Open: on iOS the scroll lock doesn't hold with the keyboard up, and at a page's end the fill gives the page behind up to a screen more to drag; `hooks/useKeyboardInset.js` is still unused. |
| 2026-12-27 | claude/pensive-hamilton-9jkfgd | D-33 | A sign-in asks for the published permission set `app.ethogram.authFull` in place of 23 collections (word by word again when a host refuses it, `scopes.askInTurn`), and for Bookhive's and Popfeed's records, so a first book or film needs no second trip. |
| 2026-12-27 | #183, claude/pensive-hamilton-9jkfgd | P11.4 (part) | The iOS branch merged into `main` (the web and the backend deployed with it), then `sql/028` on the live database after its five questions (`docs/SETUP.md` §1). The policy says what the app and the server delete; the consumer's four lines wait for the consumer. Next: `docs/ios/README.md`, "Yours to do, in order", 4 and 6. |
| 2026-12-27 | claude/pensive-hamilton-9jkfgd | D-34 | Private spaces and Atmosphere Groups brought from `claude/wonderful-pascal-hkl3yd` onto main, as `app.ethogram.*`, with what main had gained since. **Backend**: every read of someone else's host goes through `lib/hosts.js` (public https only) with a time limit; a sign-in as a group is kept by its own sign-in alone (`sessionStore.whileSigningIn`) and given back on sign-out and on Delete account; sign-in asks for the published set `org.atgrp.authParticipate`, with a plain form to fall back on; `sql/031` teaches account deletion and the sweep about 029's and 030's tables. **Web**: `listSpaces` is asked per type (the reference server refuses one of every type), an old build's alpha addresses are dropped from the cache, and a device forgets an account's groups with the account. **Checked**: every bench (the fakes speak the live format now), the published `org.atgrp.*` definitions compared with what the app sends, and pds.atpota.to and bsky.social both answering the spaces methods. **Not checked**: a private space or a group with a real signed-in account; the iOS app, which still speaks the alpha (its exporter reads the sample account in that form). |
| 2026-12-27 | claude/ios-app-build | D-14 | The iOS app's Apple identities moved from `to.atpota.tracker` to `app.ethogram` before anything was registered (the owner): the bundle ids, App Group, URL scheme, product ids (`backend/lib/appstore.js` too), Handoff types and Health keys. Next: the README's Mac step, and `NATIVE_REDIRECT_URIS=app.ethogram://oauth/callback` when the app's sign-in is turned on. |
| 2026-12-27 | claude/ios-app-build | D-14 | The rename finished in TrackerKit's tests and the iOS specs, each new value worked out by the web's JS (`docs/ios/README.md`, the session log); `DeleteAccount.jsx`'s comment says Ethogram. The lexicons are as they are to be published: the space declarations have a `title` where they had `name`, the descriptions lose their dashes, and `scripts/publish-lexicons.mjs` writes them to the brand account. TrackerKit runs on Linux with 4 issues in 5,516 tests, all of them Linux's own. All 36 check scripts, the backend's and the consumer's, the lexicon lint and `check-tokens` pass, and the iOS exporters write nothing. Next: build the iOS app on a Mac and run its tests, which nothing has done since the rename. |
| 2026-12-27 | claude/pensive-hamilton-9jkfgd | D-14 | The owner named the app: **Ethogram**, at ethogram.app. `constants/app.js#APP_NAME`, the backend's `client_name`, `Sidebar.jsx`'s default, the check scripts and the docs that quoted the placeholder. `POLICY_DATE` moved on, since the legal pages say the name. The lexicons moved from `to.atpota.tracker.*` to `app.ethogram.*` with no migration (no users yet); a deterministic rkey hashes the record's address, so every one changed, and `check-preview-social`'s digests were re-taken after checking the fakes differ only in the names, those hashes and the order they sort in. `api.ethogram.app` is the backend (`docs/SETUP.md` "The domain"). Left for the iOS build's branch: `ios/` and `docs/ios/`. The Apple bundle id, App Group, URL scheme and product ids stay `to.atpota.tracker`. |
| 2026-12-26 | claude/ios-app-build | P11.1 to P11.3 | Delete account on the web, iOS, the backend, `sql/028` and the consumer (D-32), checked against fakes only: nothing of it is deployed. Next: P11.4, the owner's. For whoever adds a collection, a storage key or a table: architecture rule 17. |
| 2026-12-17 | #176, claude/charming-mendel-3ce2m9 | Scroll edges (spec §5, §10.35) | Owner's ask: where a page runs on under a bar or a box scrolls, content stopped at a hard cut and nothing said there was more (New tracker's kinds under Create it, the first sighting). `ui/ScrollFoot.jsx` (a bar the page runs on under: a 32px fade rising from its top edge in its own background while content is hidden under it, measured from the element before it; with `hint`, the arrow: a 44px round button that rises half a second after a step opens with more than 16px hidden, bobs twice, goes at the first scroll and scrolls the page on when pressed) on New tracker, Start something together and first run (with the arrow, keyed to the step), the check-in summary, Edit profile, a tracker's and a challenge's foot, Groups' Start, the sticky Saves of a check-in's setup and a tracker's settings, the landing's foot and the public bar. `ui/scrollEdges.js` (measured, written only when the answer changes): `useScrollEdges` puts a mask on a box that scrolls itself (base.css, `--edge-start`/`--edge-end` registered so they ease) on every Sheet's body (ReportSheet's own fade and hairline retired for it), the Inspector's, Ledger, the Friends groups row and a game's scorecards; TabBar fades `<main>` into its top edge (above the running clock) unless a page's own bar is fading. Tokens `--fade-edge` 24px, `--fade-foot` 32px. Every fade and the arrow lift while keyboard focus is on the page (§8). Gallery: Shell's Scroll edges. Checks: every `check-*.mjs` passes, check-controls 277, check-tokens (only the two `#747` street-address hits in `constants/legal.js`, there before), the build; the harness in both sizes and themes (New tracker both pages, a check-in's setup, Edit profile, a tracker's page and settings, Friends, the log sheet, a book's sheet, first run, Start something together), `--axe --focus-walk` on six of them clean (0 WCAG, no covered stop; axe's color-contrast "to review" on text under a bar, as before); in a browser, the arrow's press scrolled its box by 60% without taking focus, a box at its end dropped its fade, a row scrolled sideways gained its start fade. Open: the sidebar and the drop-down popups don't fade (a mask would cut what they draw outside themselves). |
| 2026-12-17 | #176, claude/charming-mendel-3ce2m9 | D-31, P10.1 to P10.3 | Written as D-30 and §10.33, renumbered D-31 and §10.34 when P9.2 (#177) landed first with both; the harness's `library` and `pace` variants each make a Books and a Films, so `library` refuses `pace`, and a tracker named Films (pace's, 🎬) now wears the film glyph. Owner: track books and films in the apps people keep them in, "separate book and movie trackers ... with a nicely designed form", no TMDB at first. The study is `docs/books-and-films.md`. **Books** keeps the shelf in Bookhive (`buzz.bookhive.book`), **Films** the diary and watchlist in Popfeed (`social.popfeed.feed.log`, `…review`, `…listItem`, `…list`): each a connected number tracker whose connection is fixed, so goals, streaks, metrics, challenges and XP are any connected tracker's, and no lexicon, SQL or consumer change. Their records are written over the network (never the outbox): read, change only what the sheet edits, keep every field this app doesn't know, `swapRecord`, roll back a create when a later write fails; find before create; never an invented `hiveId`. A film is found through Wikidata's SPARQL (TMDB and IMDb ids, no key), so no posters. Fixed on the way: the count after a read was handed whole rows (`{ uri, cid, value }`) and counted nothing, so it took every day away (`syncLibraryCount` maps to values; `check-library` asserts it); a bare `YYYY-MM-DD` was read as UTC midnight, a day early west of Greenwich; the sheet's scroll padding (`ui/Sheet.module.css`) so a ring under focus clears the foot, for every sheet. Harness: `--variant library` (a shelf of 12, a diary of 9 and a watchlist of 3; `detail:Books`, `detail:Films`), Bookhive's search and Wikidata answered by fakes. Checks: check-library 119, check-controls 277 (the stars), every other `check-*.mjs` passes (check-glyphs and check-preview-social learned the two trackers and the lazy sheet), check-tokens but for `legal.js`'s street number, which was there before; axe and the focus walk clean on both pages and both sheets in both themes and sizes. Open: spec §10.34. |
| 2026-12-17 | claude/friendly-cori-dbd6al | P9.3, D-30 | The owner's follow-up to P9.2: "fix these things and test the new system … sometimes you don't know all the checkpoints up front". **Fixed**: the goal form keeps a reach's `cadence` while it reads the same (`goalForm.js#keptShape`, `reachShape`; Water's daily cadence survives an edit). **Counting from a date**: `goal.countFrom` (`'start'` or absent, on the five `#goal` copies) on a total or a count with a plan; the engine counts from the plan's start (`goals.js#countFromDay`), the head says "Since 9 Oct", settings' Counts (Everything, From a date). **Start again** on a plan whose date has gone by, or a total or a count met: the same plan moved on (`goalPace.js#restartedGoal`, `startAgainGoal`: from the day after its date when that went by within the month, whole months kept, a checkpoint never past the date), counting from the new start, saved at once with Undo, the dates it would run between beside it (`startAgainWords`). **Checkpoints as you go**: dated without By when (the line runs to the last), Add from the page once none is ahead (`?add=checkpoint`, used once), a missed one re-anchoring the line, marked when before the start or out of order. **A checkpoint reached toasts** (`completions.js`' `checkpoint` events; an edit to the goal is a new baseline, `goalSignature`, so Undo of Start again or a lower target celebrates nothing). **Pace in a few words** on Trackers' rows, board tiles, Home's rows, the check-in's card and its summary (`paceShort`, `paceReading`'s `line`: "past 31 Dec" alone only after "of 24 books"). Also: At this rate shown only where it agrees with the pace's words; a challenge on pace whose rate falls short says just "On pace."; a count's rate keeps its place ("1.1 runs a day", `groups.js#challengeFigure`); the lot reads in weeks or months ("4 books in 6 months"); the auto-share latch keys on a start only when the goal counts from it; a time limit's hours cap by its Each; `kept.js#paceFor` spreads a count as a sum, none for a count in all; the presets due in a year are a plan from today ("Read 24 books in a year"), Run 100 km a month's total. Harness: `--variant pace` adds Films (counting from its start, its date gone by), Books and Sketchbook in the evening check-in. Verified by a workflow (two test writers, an adversarial review, a verifier; 8 of 9 findings real and fixed, the ninth specified wording). The harness caught `CheckinDone.jsx` reading `partsState` out of scope (the summary crashed), fixed. Checks: check-goal-pace 405, check-trackers 848, check-tracker-form 1436, check-tracker-models 1631, check-checkin-flow 415, check-social-models 470, check-timeprojgame 203, check-home 60, check-glyphs 32, check-preview-social 96, and every other check script passes; `--all --variant pace` and `--all` land every route. Left: "1 books" (a free-text unit is never singular, older than this); the board tile's title can break mid-word (`Tile.module.css`, older). |
| 2026-12-17 | claude/friendly-cori-dbd6al | P9.2, D-30 | Pace toward a goal, asked for as "see projections, see if you're on target" with "a way to add a milestone towards your goal that might help impact the projections". **The record**: the shared `#goal` gains `startDate` and `checkpoints` (at most 12 `#checkpoint`: `value`, `date?`, `name?`), byte-identical on the five copies (`validate-lexicons.js` checks it, and that the challenge's `#goal` carries none). **The model** (`utils/goalPace.js`, pure; `check-goal-pace` 165): which reach goals build over time (a total in all, a count, a latest reading; not an average, a total per period, a per-day reading unless it comes down, a workout's moving time), the plan from where the goal stood on its start day through the dated checkpoints to the deadline (`goals.js#goalSeriesDays`), on pace or behind by how much, At this rate once a tenth of the plan has gone, To get there, each checkpoint's state, the bar's mark, the challenge's words; `mapGoalFigures` moves the checkpoints with the goal's other figures (a connection, a measure). **Settings**: By when and Checkpoints under the amount (`settings/GoalPlanFields.jsx`; New tracker's goal step too), Add a checkpoint starting halfway, Remove with Undo, a checkpoint past the goal or after By when marked and blocking Save ("Fix the marked checkpoint to save"); the goal's words end "by 27 Dec". **The page**: a number tracker's head says "9 books to go, on pace for 27 Dec." and marks the bar (`ProgressBar`'s `mark`, through `SolidHero`); Pace and Checkpoints after the metric tiles, the inspector too (`TrackerBody.jsx#GoalPlan`, `trackerPage.js#goalPlanSections`). **Challenges**: the dead `challengeView.js#paceLine` is rewritten and drawn under your figure and on Home's card ("Behind the pace, 3.7 km a day reaches 100 km."); `pace.js`'s unused `targetPace` and `targetPaceForTracker` are gone. Harness: `--variant pace` (Books, Sketchbook, Autumn kilometres with a target), named shots. Checks: check-goal-pace, check-social-models, check-tracker-form, check-tracker-models, check-trackers, check-home, check-checkin, check-checkin-flow, check-metrics, check-units, check-groups and the rest pass; `--all --variant pace` lands every route; check-controls 268; axe clean on the new screens in both themes and sizes. check-tokens' two failures are older (`constants/legal.js`). Found, not fixed (older than this): `goalForm.js#goalFromForm` drops a reach goal's `cadence`, so editing such a goal in settings loses it (a counter's daily cadence, Water's); a counter's reading never takes a date, whatever its cadence. Open: spec §10.33. |
| 2026-12-16 | claude/relaxed-mayer-tzi771 | Boot reveal after an update (spec §3.5, §10.5) | The launch update gate's reload no longer shows: the old build leaves a mark (`tracker-update-reveal`: when, and whether "Updating the app" was up), and the build it loads takes it at start, says the words from its first frame (until sealed, `CARRY_MS` 4s) and wants a reveal (`updateGate.js#wantsUpdateReveal`; a hold that gives up wants one too, without the words). `app/useBootReveal.js` keeps the drawn phase booting (`gate.js#drawnPhase`) while the words fade and their line closes (`html[data-reveal]`, `SyncStatus.module.css`) and the next screen's code loads (`screens.jsx#whenScreenReady`, 2s at most), then `viewTransitions.js#revealTransition` (kind `reveal`) crossfades the boot screen into the app as it settles 8px over `--dur-reveal` (480ms), the seal inside `flushSync`, the tab bar and sidebar holding still; `mix-blend-mode: plus-lighter` keeps a shape both share solid mid-fade. Reduced motion or no View Transitions: the app at once, sealed in a layout effect so carried words never paint. Harness: `--updating reload` (the fake worker takes control, the run fails if the app still says the words; `-carried-` and, with `--motion`, `-reveal-<ms>ms-` frames). `check-shell` 870 after merging main (+26). Shot: Home, Trackers, You and a tracker on both sizes and themes, and the landing signed out. `check-tokens` fails twice on `#747` in `constants/legal.js`, as on main. Not tried on an installed iPhone or Android app. |
| 2026-12-16 | claude/nifty-goldberg-sf439k | P9.1, D-29 | Sign-in and accounts on anisota's pattern. **Sign in** is steps (`screens/auth/SignIn.jsx`, `AuthFrame`'s `step`: each step's h1 takes the focus, the steps slide): Welcome back (the device's accounts, a press signing back in at its host or switching to one still signed in here, Edit's Forget, Use another account), the handle (Continue looks it up: `services/identityService.js#resolveSignInIdentity` over the public AppView, the DID document and the PDS's protected-resource metadata; no such handle under the field; a failed lookup offers Continue anyway), Is this you? (the face, "Continue at bsky.social" with an arrow, "You sign in on bsky.social’s own page, then come straight back.", Not you?), signing in by the DID. **Accounts** sheet (`screens/accounts/`, `app/overlays.js#openAccounts`, the Accounts row in You and Settings, "2 signed in"): the account you're in, the others signed in here (a press switches and reloads; changes that couldn't sync ask first), Signed out (sign back in), Add an account (the same lookup; "Switch to @…" for one signed in here), Edit's Sign out (another account: its snapshot, check-in times and spaces cache go; a clock only this device has asks twice) and Forget. **Client**: a token per DID with the active pointer as before, plus the device's list (`utils/accounts.js`, `tracker-accounts`, public fields only, twelve kept), `accounts()`, `switchTo`, `checkAccounts`, `signOutAccount`, `forgetAccount`, `updateProfiles`, `nextAccount`; `signOut()` carries on as the next account signed in here (Sign out's question says "You’ll carry on as @…", and the push subscription stays); a session refused at launch stays listed, signed out, and isn't the current account. No backend change (the BFF already kept sessions per DID; its login takes a DID). The privacy page's On your device names the list (`POLICY_DATE` December 16, 2026); the iOS specs (03 §2.2a, 11 §11.1, 13 §11.2 and §12.10) carry the change. Harness: `--accounts` (Mira signed in, Jonas signed out; a switch's document stays hers), the round trip's Continue at bsky.social, `socialNet` answers the PDS's protected-resource metadata. Checks: check-shell 844 (the identity and accounts models, the client's several accounts against a fake backend, the Accounts overlay), check-you, check-welcome, check-preview-social (the fifth lazy module), check-controls 268, axe and the focus walk clean on every new step. check-tokens' two failures are older (a postal address's "#747" in `constants/legal.js`). Open: spec §10.32. |
| 2026-12-16 | claude/nifty-goldberg-sf439k | P9.1 review | The owner's notes on P9.1. **The Atmosphere**: the interface calls the network the Atmosphere and an account on it an Atmosphere account, never atproto or AT Protocol (spec §7): the sign-in's lede ("Use your Bluesky account, or any Atmosphere account.") and "New to the Atmosphere?", Create an account, the landing, the spaces' alpha line, the share cards and invite (`shareText.js`, `shareBoard.js`'s tagline) and the legal pages, which name the protocol once; Agent access's instructions, written for an agent, keep the protocol's words. The iOS specs (00, 01, 06, 11, 13, 25) carry the quotes. **A lit row**: `ui/ListRow`'s rules give way either side of the current row, the hovered one and the focused one, so a rounded fill or ring never meets a straight line (the Accounts sheet's account you're in, the leaderboard's You, Settings' focus). Checks: check-social-models, check-sharing, check-shell, check-welcome, check-spaces, check-you, check-controls 268. |
| 2026-12-14 | claude/account-email-scope | Email through Resend | The backend sends through Resend's HTTP API with no package (`backend/lib/email-send.js`: config, composing with footer, postal address and RFC 8058 one-click unsubscribe headers, HMAC-signed unsubscribe links, only our own links clickable). `lib/email-runs.js`: a daily digest of in-app notifications per opted-in, confirmed account (`/email/notify`, a daily `crons` entry at 14:00 UTC; leaves out blocked accounts; `notify_sent_until` from `sql/028_email_sending.sql` so nothing is sent twice) and a hand-run newsletter (`/email/newsletter`, `EMAIL_ADMIN_SECRET`, dry run by default, idempotent per issue). `/email/unsubscribe` shows a button, then turns the choice off. Privacy policy names Resend and the daily digest. `check-oauth-scopes.mjs` 112 checks. `sql/028` applied Dec 14; two email secrets set on Vercel. **Was on hold** for the name and domain; with Ethogram and ethogram.app (Dec 27) it sends from `updates.ethogram.app`, and the Resend key and From address are left (docs/SETUP.md §9a). |
| 2026-12-14 | claude/account-email-scope | Sign-in asks for the account's email | `account:email` (read only) joins the base scope (`backend/lib/scopes.js#EMAIL_SCOPE`, `allowsEmail`, `describeGrant().email`). The callback reads the address and `emailConfirmed` from `getSession` and keeps it in `trackerapp_account_emails` (`sql/027_account_email.sql`, private; `lib/account-email.js`, fails soft). Two opt-ins beside it, the newsletter and email notifications, both off until chosen: Settings rows "Email newsletter" and "Email notifications" (shown only once an address is kept; `hooks/useEmailChoices.js`, `services/emailService.js`, `GET`/`POST /account/email`). Privacy policy updated (what's kept, why, the opt-ins, how long, deleting it). `check-oauth-scopes.mjs` 76 checks. Open: `sql/027` to apply; nothing sends email yet (no sender chosen). |
| 2026-12-14 | claude/vigilant-volta-dyvqc9 | SQL applied | The leaderboard's rebuild, section 3 of `sql/025_units.sql`, is applied on the shared project (migration `trackerapp_025_units_leaderboard`), so every AppView migration through `026` is in place. Checked live: the dimension rule, the newest-participant dedupe, the allowlist and `score`; the four indexes; SELECT for anon and authenticated; nothing depends on the matview. Docs only. |
| 2026-12-14 | claude/completion-motion | Motion polish (spec §3.5) | A one-tap toggle on a row (`ui/TrackerRow`) or a tile (`ui/Tile`) turning done pops and draws its check in, once (`ui/useJustDone.js`; nothing on first draw, reload or undo). `ui/ProgressBar`'s fill moves to a new value. A dismissed toast fades out over `--dur-fade` before it is taken out (`toastStore.js#LEAVE_MS`, inert meanwhile; `toastShowing` is false at once). Reduced motion: no pop, the check fades, the fill jumps. `check-shell.mjs` covers the leaving toast. Not shot in the harness here (no browser in this environment): check on a device. A menu fades out as it closes (`ui/Menu.jsx` LEAVE_MS, inert and `aria-expanded` false at once), and the check-in's undo strip settles each new answer in (keyed by its words) with its buttons fading in. Open: a project step's native checkbox has no tick animation. |
| 2026-12-13 | #163, claude/vigilant-volta-dyvqc9 | merge main; SQL applied | Merged main (#165's iOS specs, #166's granular scopes) into #163. `…entryPart` and `…folderPart` are record lexicons written only into the personal space, so the base scope never asks a `repo:` grant for them: `backend/lib/scopes.js#SPACE_ONLY_COLLECTIONS`, and `check-oauth-scopes` asserts the two lists cover the record lexicons between them, that the personal space declares both and no group space does, and that neither the base, the metadata nor a step-up grants them. Applied on the shared project: `025_units.sql`'s columns (`trackerapp_025_units_columns`) and `026_routes.sql`. The leaderboard's rebuild, section 3 of `025_units.sql`, is not: it was rewritten over the live board (`trackerapp_025_review_fixes`, from a branch never merged: the newest-participant dedupe, the allowlist and `score`) and passed a rolled-back dry run, but its DROP waits on an approval this session couldn't get, so it is run in the SQL editor. `026` re-creates `trackerapp_feed_entries` so it carries `route`; the harness's fake board carries `score`. `docs/SETUP.md` §1 says what is applied. |
| 2026-12-13 | claude/narrow-oauth-scopes | Granular OAuth scopes, step-up access | Sign-in drops `transition:generic` for `repo:<nsid>` per record lexicon, `blob:image/*` and Bluesky posts (create and update) (`backend/lib/scopes.js`). Writing another app's lexicon is asked for when needed (`POST /oauth/step-up`, `hooks/useWriteAccess.js`); new NSIDs are registered (`sql/025`, `lib/scope-registry.js`) so the per-request client metadata declares them. `/oauth/session` returns `grants` and reads the profile from the public AppView; the proxy and upload answer 403 `SCOPE_MISSING`. `check-oauth-scopes.mjs`. Open: no screen writes another app's records yet, so nothing calls `useWriteAccess`; a "disconnect" for connected collections (`sql/025_oauth_scopes.sql` is applied). |
| 2026-11-05 | #163, claude/vigilant-volta-dyvqc9 | Phase 8 final review | A review of the whole PR after each item's own verification, then a hardening of the private parts it turned up, each step a workflow with adversarial skeptics running the real store against a fake PDS with two devices. The review (five lenses: features together, the leak rule across all three parts, the docs, code health and size, deploy readiness; each finding reproduced by a skeptic) confirmed 16 findings, fixed: a workout's clone takes only the metrics its columns can read; Private spaces and a tracker's Export count private routes; three one-function imports no longer pull lazy screens' models into the entry chunk (920 to 883 kB); one table of duration unit words; dead code; SETUP's order and spaces steps; the docs. Its own fix for an orphaned part (a sweep deleting a part whose entry a read found gone) lost values, so the private-part writes were rebuilt until no probe or fuzz sequence could lose one: no sweep of rows' parts and no blind part delete (a part is deleted only where it is held; an orphan is kept, Known gaps); the drain sends a part only after its entry's, tracker's or folder's queued writes (`drainOrder`); each entry or folder op and its part op queued in one outbox transaction under one per-tab lock with the drain's snapshot; a part op keeps `versions` tagged by the write each rode with, so a refusal removes only its own (`partDecision`); a write that may have landed (not queued by this page, or unanswered) is never undone as if it hadn't (`mayHaveLanded`); after a refusal nothing is written from a part this device can't see (`partsAt` cleared, `holdSentPart`, `_partsDecidedAway`, `unholdDroppedPart`, `_partsDropped`); the area sweep counts a folder with a queued delete as present and keeps the part of an area deleted here for its Undo. `check-spaces` 255 to 357, every case for a probe that once lost a value, each fix mutation-tested. Verified: every check, check-tokens, check-controls, the backend's check, the consumer and MCP sources; the whole route table (304) and the spaces shots (29) identical at a678ba6, the phone light table (76) identical at dd148d8; a fuzz of 7200 sequences (edits, clears, flips of two private columns, deletes and Undo, area moves, relaunches, sign-outs, closes mid-request, lost replies, 503s and refusals) lost one value, traced and fixed, then 2628 sequences (that seed, the 26 an earlier round lost, 2600 fresh) lost none. Open: Known gaps (Phase 8's final review) and spec §10.26 to §10.31. |
| 2026-11-04 | #163, claude/vigilant-volta-dyvqc9 | P8.6 | Routes, built as one workflow (the core in four steps after two container restarts stopped it, then seven builders on disjoint files: the store, settings, drawing, import, broadcast and the server, the harness, the docs; an integration pass, five reviews by lens, four fixers, then two rounds of four read-only verifiers). The core: `routes` (`#routeSettings`) on the dataset lexicon, `route` (`#route`) on the entry and the part, `tid.js#tidFrom`, the pure `utils/route.js` (`check-routes`) and the route split in `fieldPrivacy.js`. Then the Routes choice in a workout's settings, `trackerStore#importWorkouts`, `RouteLine` and `RouteFigure`, the import sheet over a Web Worker (`check-workout-import`), public routes on the Friends card, Activity and the summary's OG card, `sql/026_routes.sql` and the consumer's mapping, `--variant routes` and `--upload`, and `docs/design/companion-app.md`. An integration pass applied the builders' handoffs (a workout found in a file of another sport reads its own pace or speed; yesterday's evening check-in in `--variant routes` answers Running with its routed run, so the summary and its post's card are shot). Fixes after the reviews (14 findings, 4 major or worse): the public trim no longer trusts the file's first and last points (points at 0,0 dropped, points read in time order, a stray fix cut off by an impossible hop at either end dropped before the trim, and the check after it tested against the first and last ten points and thirty seconds, not one fix; on the reviewer's commute files the stored lines now start 591 m from the door, not 0 m and 408 m); two imported workouts sharing a start are no longer read as a clock's double stop (`analytics.js#findSessionConflicts` skips form rows); a file that can't be read is announced; an imported workout answers that day's check-in, so its route reaches the summary and its post's OG card; the main-thread fallback refuses a file too big to parse without a worker. After the verifiers: re-importing a workout after its tracker's routes setting changed keeps the route where it was saved; the settings preview's board tile draws the route as the board does. Verified: the whole route table (304 shots) and the 29 spaces shots byte-identical to the P8.5 baseline (a workout without routes and every other tracker untouched); the privacy proof run with `--writes` (four sample files into Running, Public: every route `{ polyline, trimmed: 500 }`, decoded and measured 590 to 617 m from the original start and end; into Cycling, A private space: no route key in any public entry, the routes only in the parts; re-importing the same files writes the same rkeys and no new entries; `--spaces off` writes no route and says why; a friend's and a visitor's views carry public routes only; the OG URL carries the coarse public route and none for a private one); axe and a focus walk on settings, the import sheet and the page; every check (`check-routes` 817, `check-workout-import` 168, `check-private-fields` 2938, `check-spaces` 255), check-tokens, check-controls, the backend's check, the consumer and MCP sources. Deploy: `sql/026_routes.sql` before the consumer (`docs/SETUP.md`). Open: spec §10.31 (the 500 m trim and the 48-hour backfill rule were chosen in the build, and the words). |
| 2026-11-03 | #163, claude/vigilant-volta-dyvqc9 | P8.5, P8.7 | Workouts and their templates, built as one workflow ahead of P8.6, since P8.7 needs only P8.4 and P8.5 and its workout templates are what New tracker's sport step offers (the core first, then seven builders on disjoint files: New tracker and settings, the page, logging, the surfaces, the store and agents, the harness, the docs; an integration pass, four reviews by lens, four fixers, then two rounds of four read-only verifiers). The core: `entryMode` (generic, workout) and `sport` (run, ride, swim, walk, hike, row) on the dataset lexicon and the challenge's `#template`, the pure `utils/workout.js` (`check-workouts`), its hooks in `units.js`, `figures.js`, `duration.js` and `trackerMetrics.js`, the six workout presets, Bike maintenance and the Running and Cycling area templates. Spec §6 "Workouts", §7 "Workout words", §10.30; data-map §4.9 and §6.6a; the build spec §10; harness `--variant workouts`. Fixes after the reviews (10 findings, 5 major): a workout challenge matches only workouts of its sport; a sport change keeps a default metric the owner gave a target; a new workout's page and row say there is nothing yet once, not three times; a goal on Moving time is typed and printed as a time; New tracker's typed idea search reads as before for everything but a workout (`SEARCH_PRESETS`). After the verifiers: Start something together counts a workout in its sport's nouns, `check-journalboard` builds its rows the new way, the docs name Discover's tenth kind and a challenge's time words, and a Field in error with keyboard focus draws the focus outline beside its error ring (`ui/Field.module.css`; the moving-time error was the first to show it, an older gap in the primitive). Verified: the whole route table (304 shots) against the P8.4 baseline, 300 identical and the 4 that differ only New tracker's What kind (the tenth kind, the form's "Lifts, meals"), then the phone light half again after the Field fix; the data proof run with `--writes` (a run, a ride and a swim made through New tracker; 10.2 km and 52:10 stored as 10200000 and 3130; 6.34 mi and 8:14 /mi, yd and /100 yd on imperial; Duplicate and a challenge's clone keep `entryMode` and `sport`; the MCP server's `list_trackers` and `log_row`); axe and a focus walk on New tracker's workout steps, the log sheet and settings; every check (`check-workouts` 661, `check-metrics` 1040, `check-tracker-form` 1171), check-tokens, check-controls, the backend's check. Open: spec §10.30 (whether heart rate defaults private, and the words). |
| 2026-11-03 | #163, claude/vigilant-volta-dyvqc9 | P8.4 | Areas, built as one workflow (the core first, then seven builders on disjoint files: the store, the area page, Trackers and the word, a tracker's area choice, first run, the harness, the docs; an integration pass, four reviews by lens, four fixers, then two rounds of four read-only verifiers). The core: the new `to.atpota.tracker.folderPart` (`{ folder, members, createdAt, updatedAt? }`, the folder's rkey, `members` the area's whole order; it names its folder, never the reverse) declared in the personal space only, `constants/areaTemplates.js` (one template per first-run persona but Essentials, named for what it holds: Training to Games) and the pure `utils/areas.js` (`check-areas` 292: the join, the split by `privatePartSpace()`, the part's gate, the words, the templates' checklist, first run's areas). The UI says Area wherever it said folder; the record, the code, `?group=folder` and `/folder/*` keep "folder". Your own folder's permalink is the area page (`screens/area/`, through `RecordRoute`, a page further in from Trackers): the head and its reading line ("5 trackers and 1 challenge"), the trackers as Trackers draws them, the challenges with their standings, Edit (Move up, Move down, Remove with Undo, Add with Trackers' search), More (Edit details, Open on Trackers, Delete area with Undo), the empty state, and the lock line with `notEncrypted` for trackers kept in the personal space; someone else's opens their profile, and signed out it is the sign-in (D-22). Trackers grouped by area links each heading to its page; New area starts empty or from a template ("You have Water: it joins the area.") and opens the new area's page; first run makes one area per template two of its picks come from and says so in one line. Every members write goes through `setAreaMembers`' split (the folder gets the public members, the part the whole order when any is private); deleting an area deletes its part; enqueue refuses a folder naming a space URI and a part bound anywhere but the personal space. XP never counts a part. Nothing server side. Harness: `--variant areas` (with `--spaces`, Body holds Resting pulse through its part) and `area:<Name>`. Fixes after the reviews (20 findings, 5 major): Move up and Move down where the part is held but can't be read here; a tracker in your personal space offered the areas it may join, with its own line, and a group-space tracker refused with its reason; New area's Start from choices taking a tap; deleting or leaving a challenge taking it out of its areas; an area of challenges only no longer reading empty on Trackers; XP and Achievements counting areas, not a group's descriptor; the docs left P8.4 unticked until verified. Verified: the whole route table (304 shots) against the P8.3 baseline, 278 identical and the 14 that differ only the intended ones (the folder permalink drawing the area page, "Areas" in Achievements' XP line and a tracker's settings, Resting pulse's settings offering its areas); the data proof run with `--writes` (adding a space tracker writes only the part in the personal space with the area's rkey, a mixed add writes the folder without any space URI and then the part, removing it deletes the part, Delete area deletes both and Undo puts both back, a template writes its new trackers then the folder in the template's order, first run makes Training from two of its picks); axe and a focus walk on the area page, Edit and New area; every check, check-tokens, check-controls, the backend's check. Round one's leftovers were docs only (the part's delete rule, the plain area's raw write, the first-run gate counting a group's name). Open: Known gaps (P8.4's) and spec §10.29. |
| 2026-11-03 | #163, claude/vigilant-volta-dyvqc9 | P8.3 | Private fields, built as one workflow (the core first, then eight builders on disjoint files: the store, settings, logging, the broadcast surfaces, someone else's view and challenges, the MCP server and exports, the harness, the docs; an integration pass, five reviews by lens, five fixers, then two rounds of four read-only verifiers). The core: `#field.visibility` on the dataset lexicon (public, unlisted, private; absent = public), the new `to.atpota.tracker.entryPart` (same rkey as its entry, naming it, never the reverse) declared in the personal space only, and the pure `utils/fieldPrivacy.js` (`check-private-fields` 2698). A row with private values is two writes through the outbox: the public entry without them and the part in the personal space (`privatePartSpace()`); the owner's load joins them by rkey, so their screens, metrics, goals, exports and History read whole rows; deleting a row or a tracker deletes its parts; enqueue refuses a part bound anywhere but the personal space and an entry gaining a private value. Off your profile keeps a value in the public entry but off the broadcast surfaces (the Friends feeds and cards, Activity, public profiles, Bluesky posts, OG cards); a metric or a total is as private as its most private input, and a challenge can't count a private column (a joined one stops, with Join again). Where spaces don't work a private column's input is locked with its reason and nothing is written public. Goals, linked steps, celebrations, Export and Your data wait for the parts rather than read a row without them (`getPartsState`, `usePartsState`, `goalPartsHold`, `completionSnapshot`, `accountPartsHold`). Settings: Who can see it ends each column's card (only the chosen card speaks; A private space always carries `notEncrypted`), the moved notes ("The 15 rows already logged keep their …"), a metric's reading line, Sharing's line for columns that follow their tracker to Public, Private spaces listing the columns it keeps. The MCP server refuses a private column (`mcp/src/privacy.js`) and Agent access names it so an agent leaves it out. Nothing server side. Verified: the whole route table (292 shots) and the 29 spaces shots byte-identical to the P8.2 baseline; the privacy proof run, not read (every write path in `--writes`: 60 writes, no private value or space URI in any public one; the feed, a friend's view, a visitor's pages and posts carry none; `--spaces off` locks the input); axe 0 violations and the focus walk 0 problems over 558 stops; every check, check-tokens, check-controls, the backend's check. After the verifiers: the check-in summary's line carries `notEncrypted` when a column is kept; the column helpers moved from `WhoFields.jsx` into `trackerForm.js` (asserted); a locked input on the workout card takes the whole line on desktop too. Open: spec §10.28 (owner decisions) and Known gaps. |
| 2026-11-03 | #163, claude/vigilant-volta-dyvqc9 | P8.2 | Metrics on a tracker, built as one workflow: the core first (the `#metric` def, byte-identical on the number, time and dataset lexicons, which `validate-lexicons.js` now checks with `#goal` and `#cadence`; `utils/trackerMetrics.js`, frozen with `units.js` and `figures.js` once it was in), then builders on disjoint files, an integration pass, reviews by lens and fixers. A metric reads the value, a column, a total, a count of entries or a ratio of two columns (pace and speed: the total over the total, never a mean of ratios) over today, the Monday-start week, the month, the year or all time, with an optional target of its own, computed on record numbers and printed in the viewer's units; derived, never stored, and the main `goal` stays the only one Home, check-ins, challenges, linked steps and auto-share read. Tiles under a tracker's head (`MetricTiles.jsx` over `trackerPage.js#metricTiles`; someone else's and the public page read the owner's entries through `useRemoteEntries`), lines under a row in Trackers (`boardTiles.js#metricLines`, `ui/TrackerRow`'s `details`, and the settings preview's row draws them from the draft), and the Metrics section after Goal (`MetricsSection.jsx`, `MetricsEditor.jsx`, `utils/metricForm.js`, through the one Save). One fact, one place: a tile or a line repeating the head's or the row's figure is left out, and the page's own figures yield to a tile printing the same one. A metric whose column, total or category is gone is broken and kept; removing a column or a total names the metrics that stop counting. Duplicate and Track this too keep metrics, a challenge's template carries none, and connecting re-writes their targets on the amount. Nothing server side. A tracker with no metrics is untouched (the default fixture has none). The harness's `--variant metrics` (Run, Strength, Reading and a new form, Ride). Fixes after the reviews: the harness names only the trackers the metrics variant adds (Ride), so older variants' shots keep their `<collection>-<rkey>` names (checked against aa30204 over 13 variants × 16 targets: identical); a form's Best yields a column's line to a "most, all time" tile on that column (`trackerPage.js#formBests`, wired in `TrackerBody`), so Ride's Best reads only its moving time beside Longest ride; a form's duration column has a Unit select (min, h, s) in `FieldsEditor`, so Pace and Speed are offered on forms made in the app; a temperature never totals (no Total offered, a stored one broken: "A temperature doesn’t add up"); a target at or below zero fills its bar once met; How from a count to a Total (or back) drops a target typed for the other figure; Add a metric takes the next period or option rather than repeat the head, the row or a metric already in the list; the settings preview's row draws its metric lines; a tap on a row's lines opens it (no new focus stop). Verified in two rounds of four read-only verifiers (the whole route table against the aa30204 baseline, the metric shots on metric and imperial, axe and a focus walk on the editor, someone else's tracker and the public page, and every check): round one found P8.2 ticked before it was verified and someone else's entries read before the block answer came back (now `useRemoteEntries` waits for `useBlockedBy` to be known); round two only that the spec left out the section shown on another kind already holding metrics, the temperature rule and the harness's signed-out names carrying no variant, all now written down. `check-metrics` 718. Open: spec §10.27 and the category removal (Known gaps). Three container restarts stopped the workflow; each time the tree was committed and the run resumed from its journal. |
| 2026-11-03 | #163, claude/vigilant-volta-dyvqc9 | P8.1 | Units, built as one workflow (a map of every figure the app prints or takes, eleven builders on disjoint files, an integration pass, four reviews: data, coverage, the screens and a regression against a baseline of the whole route table, then fixes and a verifier). `utils/units.js` (seven dimensions, base units at fixed scales, Metric or Imperial from the device's region, a pin per tracker for its owner) and `utils/figures.js` + `figureHelpers.js`, the one adapter: every print is `measuredFigure(...) ?? <the old code>`, so a free-text tracker is untouched (the default route table is pixel-identical but for the new Units row). The Units row (`setUnits`); Measures and Unit in New tracker and How you log it, "Measure as …" offered from a typed unit, locked once logged; form columns and totals (`inferRollupDimension`); `cleanMeasure` on every create and update; challenges match on dimension and Track this too drops a pin; `sql/025_units.sql`, the consumer, `mcp/src/units.js` and the MCP `log`/`log_row` `unit`; CSV in the exporter's units; the harness's `--units` and `--variant measured`. After the verifier: a quick pick on a measured tracker reads its figure, since a stored label that is only a figure ("5 km") read kilometres to an imperial owner whose chips said miles (`figures.js#pickName`; a named pick keeps its name), and the How it will look preview reads pick names as the real card does. `check-units` 671. A container restart stopped the workflow in its verify step; it resumed from its journal. |
| 2026-11-02 | #163, claude/vigilant-volta-dyvqc9 | D-24 to D-28, Phase 8 | Docs only. The owner asked what tracker templates exist and for runs and rides with a map. Today there are 70 presets in 15 personas (42 number, 10 project, 9 form, 5 time, 3 notes, 1 game), first run's 15 ideas and the game scorecards; fitness is a daily km figure, there is no cycling, and nothing holds a place. Decided: D-24 (physical quantities stored in base units, Metric or Imperial per account, a unit pinned per tracker), D-25 (each viewer's units) and D-27 (every folder a system with a page; its name open). Written up for the owner: D-26 (one tracker with many figures; a visibility per field, private fields in a private part in the personal space) and D-28 (a workout kind with routes and a map; four questions). D-13 superseded in part. Phase 8 schedules them; P8.1 needs no open decision. |
| 2026-12-01 | claude/wonderful-pascal-hkl3yd | Atmosphere Groups: running a group, notifications, finding groups (D-34 follow-up) | **Run the group** is a list of rows, each a sheet (`screens/groups/GroupAdminSheets.jsx`): Roles (make, change and remove `org.atgrp.role` records; `utils/atgroups.js#ROLE_CAPABILITIES` names four permission sets and four narrow grants, other permissions kept; what you may give from group-host's `getGroup` where it answers; a held role and `member` can't go), Rules (add, edit, move, remove), Who can see it (the meta space's `publicRead`), Who can find it (the group's `org.atgrp.declaration`, the one public-repo write, allowed only for that record in `/groups/act` and asked as `repo:org.atgrp.declaration`), Who takes part in tracking (the tracker space's policy), Invites waiting with Take back, Delete the group; Turn down for an invite. **Notifications**: in-app rows for an invite, being let in and people waiting (`groupNotifications`, merged in `state/notificationStore.js`; no AppView needed), and invites by web push through the spaces beta's `notify` registration on your inbox (`backend/lib/space-notify.js`, `api/space-notify.js` at `/xrpc/*`, `sql/029`). **Finding groups**: the consumer indexes `org.atgrp.declaration` (`sql/030`), and Groups and challenges shows Find a group (`findGroupRows`). Also: checkbox rows pad a wrapped description; a role's holders count confirmed members only. Harness: the admin sheets work against the fake host, two declared groups (one with a members-only profile), declarations indexed under `--social`. Checks: every `check-*.mjs` passes (check-atgroups 24, check-you 33, check-shell 708, check-social-models 355), backend checks (push 38604, spaces 12, groups 7, three of them playing the PDS's side of the notify registration), check-tokens 520, check-controls 268, lexicons 25, the build, `--all` in both sizes and themes (288 shots, every route on its screen), the group screens with `--groups --group-session --social` in both sizes and themes (28 shots, no WCAG violations); axe clean on every new sheet, Notifications and Find a group in the shots taken (phone and desktop, light and dark); driven in the harness: make a role, add and move a rule, list the group, open a found group. Open: nothing ran against a real PDS or group host; the push reaches only browsers with a reminder subscription; whether a host grants `repo:org.atgrp.declaration` to a group session is unsettled; moderation stays out (D-34). |
| 2026-12-01 | claude/wonderful-pascal-hkl3yd | Spaces beta, Atmosphere Groups (D-34) | **Spaces beta** (`docs/SPACES.md`, "From the alpha"): URIs are `at:space/{authority}/{type}/{skey}[/…]` (`utils/spaceUri.js`, `isAtUri`; the backend's parser, the report endpoint, `nav.js` and `moderation.js` follow); the declarations say `title`; spaces are made and changed through `com.atproto.space.{createSpace,updateSpace,deleteSpace,getSpace}` with a policy (`personalspace` for the personal space, a `memberspace` that publishes its policy and members for a friends group, so a member who isn't the owner sees the roster); members through `com.atproto.memberspace.*`; the backend's credential flow is `authorizeSpaceSync` with a P-256 `did:key` and RFC 9421 signatures (Node `crypto`, checked against `@atproto/space`'s verifier in `backend/scripts/check-spaces.mjs`), `listWriters`, one credential per read, and the authority's `!takedown` labels honoured. **Atmosphere Groups** (D-34, `docs/GROUPS.md`): a group of its own beside the private groups. Backend: the member-side scopes and the group-session scopes (`ENABLE_GROUPS`, `GROUP_HOST_URL`), per-person group sessions (`lib/group-oauth.js`: one client per person, namespaced keys, the approving member checked), `/groups/*` (`api/groups/[action].js`: resolve, login, callback, session, logout, act, upload, rpc, host, blob); `backend/scripts/check-groups.mjs`. Frontend: `constants/groups.js`, `utils/atgroups.js` (`check-atgroups.mjs`, 17), `services/groupService.js`, `state/groupStore.js`, `hooks/useAtGroups.js`; Groups' Groups section with invites and Join a group, a group's page (`AtGroupPage.jsx`: join states, challenges in its tracker space, members and roles, rules, requests, Run the group with Sign in as the group, Leave), New group asking which kind (`NewAtGroupForm.jsx`), Start something together offering a group's tracker space. Harness: `--groups`, `--group-session`, `group:longrun|walkers` (`scripts/preview/groups.mjs`, a fake group host); the beta methods under `--spaces`. Checked: every `check-*.mjs` passes (check-spaces 59, check-groups 39, check-shell 708, check-moderation 29, check-you 32), backend checks (push 38604, spaces 12, groups 4), check-tokens 520, lexicons 25, the build, `--all` on a phone (72 routes), axe and a focus walk on the group screens in both sizes and themes (no violations). Driven in the harness: join an open group from its invite, the sign-in-as-group round trip, let someone in, make a group, set up tracking. Open: no run against a real PDS on the Spaces beta or a real group host yet; group-host starts groups through its own `org.atgrp.internal.createGroup` (the spec's `prompt=create` isn't one it takes); the iOS specs still describe the alpha's spaces and have no groups. |
| 2026-11-02 | #164, claude/clever-galileo-y3ptzm | "Updating the app" | Owner: the hold should say it is updating, as anisota's splash does. A hold that lasts 1.5s (`updateGate.js#isUpdateAnnounced`) reads "Updating the app" where the sync words go (`syncWords.js`, `SyncStatus`, signed out too), in the shell's sidebar on desktop, under the title on a phone, in a flow's bar, and in the loading shapes of You, a profile and a tracker's hero (`BootPlaces.jsx`, where their pages draw it); the plain page centres it; the status label says it for a screen reader. Signed out, a held boot is now the plain page (it drew Home's signed-in skeleton). Two fixes from real builds with a service worker: the hold starts at `updatefound` (`update()` queued behind the browser's own navigation check and answered only once that install was done, so the hold began about 1.2s late), and the words' clock runs on through the reload, which waits about a second on the worker activating (8 of 8 fast runs: the words at about 1.7s, the new build at 2.9 to 3.4s; at 150ms a response the words at 2.1s until the hold gives up at 10.6s). Harness: `--updating` (a fake worker whose install never ends; README). Checks: check-shell 708 (+14), every `check-*.mjs`, check-tokens 520, the build; `--all` both sizes lands every route; `--updating --axe` on Home, Trackers, a tracker, a check-in, You, a profile and signed out, both sizes and themes: no violations. |
| 2026-11-02 | #164, claude/clever-galileo-y3ptzm | launch update gate | Owner: anisota updates people who open it with an old cache; the tracker should too. The tracker already reloaded when a new worker took control (`versionService`, a port of anisota's), but on a cold open the old build was drawn first: against two real builds with the service worker, the old landing at 0.36s and a reload under it at 4.9s, and at 150ms a response the old build still in use 15s later. `utils/updateGate.js` (anisota's `splashUpdateGate`) forces `registration.update()` in `main.jsx` beside the session check; AppRoot holds `booting` while it asks and while a found build installs, then reloads behind the boot screen when it takes control (sealed once the app is drawn). Same runs after: the old build is never drawn, the new one at 3.3s; at 150ms a response the hold gives up at 10s, the old build is drawn, and the update waits for a calm moment (`versionService#deferNextUpdate`) instead of reloading under the user. Checks: check-shell 694 (+39: the gate over a fake worker, mutation-tested), every `check-*.mjs`, check-tokens 520, the build; `--all` lands every route. Open: see Known gaps (the chunk cascade, a device check). |
| 2026-10-30 | #162, claude/gifted-heisenberg-2qxdd5 | P7.5 | The landing recut as a board (owner's pick of five directions drawn on a design canvas): the headline is a tile on the check-in ink with the way in, then Run, Water, Stretch, Mood, Reading, Kitchen reno, Weight and Garden log as the real tiles (`LANDING_TILES`) and the Autumn kilometres standings two by two; a phone shows six tiles and the challenge. The check-in hero, the Mood card, the week ledger and the three sections of words are gone, and `landingModel` is now `{ moment, sample, tiles, challenge }`. How your data works stays under the board (the honest visibility words and `notEncrypted`). Shot at phone, 1024, 1280 and 1440 in both themes; axe and a focus walk clean. Checks: check-welcome 455, check-shell 647, check-tokens 520; the build passes. Open: nothing on the page now shows a check-in itself, only the headline names it. |
| 2026-10-29 | #161, claude/optimistic-planck-61fo1n | boot screen | The loading screen after a sign-in (owner: slow, and a generic skeleton that didn't fit the app) is now each page's own shape at both sizes (`app/BootPlaces.jsx`): Home's real date, greeting and head buttons over the ink hero and today's rows, on desktop the wide hero, the week's ledger card and the rail; Trackers and its board; Friends; You; someone's profile; a tracker's or a challenge's page; any other page in the 680px column. Signed in with no snapshot, the store publishes the preferences record as soon as its one read lands (`trackerStore.load`), and the gate draws the shell around the loading screen once `onboardedAt` says first run won't open (`gate.js#bootChrome`); before that, and for an account that looks new, it stays bare as before. Signed out, the landing, the sign-in and Create an account load on a plain page (the address's shape would be the signed-in app's). Checks: check-shell 655 (+10, `bootChrome`), check-tokens 520, check-tracker-models 892, check-social-models 355, check-checkin 501, check-welcome 525, check-home 46; `--all` both sizes lands every route; `--axe` on the boot shapes (32 shots, both themes) finds nothing. Open: the first load itself is unchanged (about 17 reads through the BFF, all entries paged, painted only when every read lands); an account that looks new still boots on Home's shape before first run replaces it. |
| 2026-10-21 | #160, claude/motion-ios-viewport | P7.4 | **The floating tab bar** (owner's screenshots, an installed app on iOS 26): with `viewport-fit=cover` and the translucent status bar, iOS sizes the viewport short by the status bar's height while the page is shorter than the screen, so `position: fixed; bottom: 0` sat 62px up until a scroll. `ui/base.css` keeps `html` at least the screen's height in `display-mode: standalone` (`min(100lvh, calc(100% + env(safe-area-inset-top)))`, the fix frappe-ui shipped for the same bug); not reproducible headless, so it waits on a device check. **Motion** (spec §3.5): route changes are view transitions through React Router's `viewTransition`, asked for by `app/viewTransitions.js#withPageTransitions` (it wraps `router.navigate` and hears popstate first) with the kind from the pure `app/pageTransition.js#transitionFor` (`check-shell` +38): on a phone an iOS push and pop, a flow rising and falling, a crossfade between places, New tracker's steps sliding; desktop shifts and crossfades; the same screen never moves. The tab bar, sidebar (its paint moved to the sticky inner column), clock strip and toasts hold still. A screen whose code isn't in would be captured as its loading frame (and the transition then skipped when the tab bar disappears), so such a navigation changes at once, every screen loads once idle after boot (`screens.jsx#preloadScreens`), and a loaded screen's `lazy()` draws in the same render. First run and Start something together step through `stepTransition` (`[data-step]`, a fade-through). Sheets rise solid on `--ease-settle` (420ms in, 280ms out), and one opened as another goes takes its scrim over (`data-handoff`). Harness: `--motion <ms,...>` and `--motion-rate` shoot frames mid-transition (README). Checks: check-shell 647, check-welcome 525, check-controls 268 (the responsive sheet is measured once risen), check-tokens 520, lexicons 25; before/after shots of eight screens in both sizes and themes are pixel-identical but the desktop sidebar (anti-aliasing, at most 3/255). Open: the iOS fix and Safari's view transitions need a device check; drag-to-dismiss on sheets isn't built. |
| 2026-10-21 | #159, claude/p619-public-pages | P6.19, P7.1, P7.2, P7.3 | **P6.19** (D-22): a profile, a tracker, a challenge and a check-in render signed out (`nav.js#publicPageOf`, `gate.js#signedOutView`, `app/PublicLayout.jsx` and `PublicBar.jsx`: a foot on a phone, a banner with the brand on desktop; `hooks/useSignedOut.js`, `nav.js#usePublicBack`); nothing writes (49 `noAccount()` guards in the store before any optimistic change, the log/report/compose overlays closed, Follow/Like/reply/Track this too/Join/Share/Report/Block absent, likes and replies as figures); sign-in returns to the page. Review fixes: a cold Back's replace is marked (`nav.js#isPushed`, signed in too), crafted addresses (`/profile/Edit`, empty segments, malformed escapes) never reach the wrong screen or crash the root, a link carrying `?session=&did=` no longer signs anyone in (a one-time sign-in nonce; `/s` drops those params). Harness: signed-out public shots (`public-<name>`), any signed-out write fails the run, the sign-in round trip, `--expect-path`, `--absent`, `--list`, `--pds`. **P7.1**: the Multitrack, GRAIN and Observatory docs deleted and every citation reworded; CLAUDE.md's layout, commands and Status rewritten for Concept D; data-map, spec §6/§10, architecture and the ui README brought up to date; the SALVAGE list trimmed. **P7.2**: the icon, maskable, Apple and badge icons and the favicon are the Concept D mark (`scripts/icons/`); the splash is the check-in ink; the OG card and share page in the new look; the app's name and tagline in `src/constants/app.js`, read by every surface (D-14 is one edit). **P7.3**: `--axe`, `--aria`, `--focus-walk` and `a11y-report.mjs` in the harness; the sweep (--all both sizes and themes, --social, --offline, --spaces, --first-load fail, signed out) went from 110 WCAG violations in 94 shots and 24 covered focus stops to none (288 + 144 shots strict, 6,100 focus stops). Fixed on the way: typing an amount or a time on a touch device, focus under the tab bar, a sticky foot or a staying toast, names that didn't start with their visible words, page titles, pausing action toasts, focus after sheets and flow steps, unannounced statuses. Checks: every `check-*.mjs` passes (check-shell 609, check-social-models 355, check-tracker-models 892, check-checkin 501), check-tokens 520, check-controls 268, lexicons 25. Open: see "Next session: start here". |
| 2026-10-20 | #158, claude/p618-states | P6.18, owner decisions | P6.18 finished: the 47 findings in the (now retired) `docs/design/p618-findings.md`, the builders' follow-ups and a states audit of the Trackers area, run as five area rounds (fix, two reviews, fix, verify) and a cross-area round, every screen shot in both sizes and themes. The parked `claude/p618-fixes-wip` round was finished here. What changed, by kind: a failed load is never read as none or gone (`utils/trackerPage.js#missingState`, `utils/ownRecords.js`; Join, Follow, likes, blocks, Track this too and "No challenges yet" wait until the store's lists are known); one card says a failed first load and the app's toast stands aside (`state/loadErrorStore.js#useLoadErrorCard`, `hooks/useLoadRetry.js`), a Try again stays busy through the store's own retry (`retrying`), and refused tracker writes are a store fact (`state.refused`, `claimRefused`); failed AppView reads say so with Try again (leaderboard, profile tabs, follower counts, older pages; `screens/friends/ReadFailed.jsx`); offline words never offer an action that can only fail; Back returns focus to the control that opened the page (`app/useRouteFocus.js`); flows boot as flows; a toast that stays never hides the check-in card's head on a phone; a blocked-you profile, check-in or people list is unavailable, and a failed block read fails closed. Also: Home's rail ranks via `groups.js#gapWords` ("Level with 1st" for a shared 1st, days on streak boards), reminders are promised only when push can reach the device (`hooks/useRemindersLive.js`), followers and following on You (`hooks/useYouFollows.js`), Agent access in Settings (`screens/settings/AgentSheet.jsx`), deep links survive the landing and first run, an entry with photos is never deleted without asking (`utils/entryActions.js`). Harness: `--variant no-trackers|all-archived|reminders-off`, `--goto`, `--preload` (on with `--offline`), `--cold`, `--first-load fail|hold`, friends' evening check-ins under `--social`. Owner decisions: D-8, D-22 (P6.19), D-23, amounts, the main action, the reply row, the ledger's 37px targets, toasts in a check-in, failing closed on blocks. Checks: every `check-*.mjs` passes (check-shell 255, check-home 46, check-social-models 344, check-tracker-models 892), check-tokens 520, check-controls 268, lexicons 25. Open: see "Known gaps P6.18 left" above; failing closed was extended from a tracker and a profile to someone's check-in and their people lists. |
| 2026-10-20 | #156, claude/concept-d-build | P6.18 (partial), handoff | PR #156 merged Phases 1 to 6 into main. The P6.18 states audit was built for all four areas and is on main; its fix rounds were cut short by container restarts, so the review findings are listed, unfixed, in `docs/design/p618-findings.md`, and a partial fix round for Home and the check-in is parked on `claude/p618-fixes-wip`. `check-controls` now counts a focus ring drawn on `::before`/`::after`. See "Next session: start here" at the top of this file. |
| 2026-10-19 | claude/concept-d-build | cohesion | One tracker glyph and colour everywhere: `utils/trackerGlyph.js#glyphNameFor`/`colorIdOf` (emoji, then name words, then how it's logged, then substrate) and `screens/shared/TrackerGlyph.jsx`; the three old tables and six colour helpers are gone; challenge icons go through `ChallengeIcon`; New tracker's preview reads the draft as a tracker. `check-glyphs.mjs`. Every --all shot is pixel-identical before and after except a connected tracker on Home, which now wears its plug as it does elsewhere. Open: name words for cycling, swimming and walking (the emoji already map to the run glyph); a challenge's colour comes from two rules (the counted tracker on Home and Friends, `groups.js#challengeColor` elsewhere). |
| 2026-10-19 | claude/concept-d-build | P6.15 | Invites at `/settings/invites`: share or copy your link, post the invite on Bluesky, how many joined (AppView-backed, never a made-up figure), and a ladder that shows only rewards that exist (referral XP, the Recruiter, Evangelist and Ambassador badges, the ranks; decision D-23 is open on the scheme and perk rungs). One invite prompt for first run and settings (`hooks/useReferralInvite.js`), supporter badges beside names on You, feed cards, replies and the leaderboard, the Support sheet's honest copy and re-checks after checkout (`utils/referrals.js`, `check-referrals.mjs`). App-wide sheets sit inside an error boundary in `OverlayHost`, so one that can't load closes with a toast. Open: `FirstRun.jsx` still keeps a now-unused invite state and profile read; `backend/api/stripe/status.js` passes a null supporter through when the Supabase read errors; a `--referrals <n>` harness flag would let the ladder's reached states be shot. |
| 2026-10-19 | claude/concept-d-build | P6.12, review fixes | The one report sheet (`screens/moderation/ReportSheet.jsx`, opened with `app/overlays.js#openReport` from every person, tracker, check-in, reply, note and challenge; the privacy sentence sits in the sheet's head so it is never cut; a lapsed sign-in offers Sign in and keeps the draft; busy while it holds one), Block with Undo that hands focus to the toast's Undo and then the screen (`screens/moderation/block.js`), one way of naming a person and one honest block line (`utils/moderation.js#personWords`, `blockWords`: blocks are public records), someone's tracker page honours blocks both ways, who can like and reply named by its visible words, the account default worded as what new trackers start with. Backend: not set up (no Supabase, or no table) answers 503 not_configured before the session check, the reporter is the session alone, repeats answer with the open report, 20 an hour. `check-moderation.mjs` (27). Second round: the privacy sentence is a PrivacyNote (eye-slash) in the head; a lapsed sign-in turns Send into Sign in; every state fits a 390x844 phone whole, and a fade and a hairline show when the body scrolls (the 1280x800 dialog with a state's line); `shoot.mjs --report <mode>` shoots each backend answer, `--click` presses an aria-disabled control, and the social fixture has someone else's note (Jonas on 100 km in November). Open: CLAUDE.md's Moderation paragraph still says a tracker without `engagement` inherits the account default (viewers read it as everyone); the You and Settings row "Who can like and reply · People you follow" (D16's words) reads as account-wide though the default only reaches new trackers, which needs an owner decision (docs/MODERATION.md §2). |
| 2026-10-19 | claude/concept-d-build | P6.10, harness | Private spaces at `/settings/spaces` (which gate failed, Check again, your personal space and its trackers, your groups), a Private spaces row in settings, New group as a flow (`/friends/groups/new-group`; a half-made group is reported), standings on a group page, another member's space tracker read-only, the who step's space choice with reasons (`utils/spacesView.js`, `check-spaces.mjs`). Harness: `--social` lights a fake AppView built from the consumer's own mapper (`scripts/preview/appview.mjs`, `socialFixture.mjs`, `socialNet.mjs`; the artboards' people and figures), plus `--referral`, `--stripe`, `--bsky-profile`, `--offline`, `choose:` steps, `board:` targets and variant-aware shortcuts; default output byte-identical; `check-preview-social.mjs`. Open: D-8 (the not-encrypted wording; the constant still has an em dash and "PDS"); `createGroup` writes the group's name last, so a half-made group has no name; NewChallenge's own new-group path doesn't detect a half-made group; challenges have no rolling window ("Start any day" in D12 needs a lexicon field). |
| 2026-10-19 | claude/concept-d-build | P6.18 (harness part), review fixes | The preview harness's `--social` mode (`scripts/preview/appview.mjs`, `socialFixture.mjs`, `socialNet.mjs`, `flags.mjs`): a fake AppView indexed by the consumer's own registry and mapper, as strict about columns as PostgREST, the people of D11 to D16, and `--appview hold/error/empty`, `--unread`, `--fail-writes`, `--referral`, `--stripe`, `--bsky-profile`, `--offline`; `check-preview-social.mjs` drives the app's own feed and notification services over it. Fixed in the app where the lit AppView showed the screens falling short of their artboards: a time tile with a mean goal reads the average day (D15 "7h 20m · average this week", `utils/friendsProfile.js`); Friends' card and rail row read the same board as Groups ("3rd of 6", `GroupsStrip.jsx` on `useChallengeBoard`, the rail with the challenge's own glyph); DD5's featured card falls back to the soonest public challenge from the AppView with "214 people in, including Jonas" (`hooks/useFeaturedChallenge.js`, `utils/friendsGroups.js#featuredFromDiscovery`); Home's rail draws the public board's top three and "4.4 km to 2nd." (`HomeChallenge.jsx`); a challenge's head counts the people in it ("Public challenge · 214 people", `hooks/useChallengePeople.js`) and, online with an empty board, says the standings start when it does. `person:blocked-one` shoots as `profile-blocked-one`. Open (README "Known gaps"): D12's "Start any day" needs a rolling window the challenge lexicon can't hold (start and end are required); Friends cards print the time without "Evening check-in ·"; DD5's "You follow them on Bluesky" isn't built; Notifications names people by handle; You differs from D16 (the longest streak, 24, not the evening's 23; 7 badges; "Check-ins · 3"; the Show my streak row's words; the extra settings rows); the app doesn't read time boards (Read every day shows your own figure); DD1's bell dot needs `--unread`. |
| 2026-10-19 | claude/concept-d-build | P6.14 | The real Bluesky composer (`app/Composer.jsx` on `hooks/useBskyCompose.js`): editable message with the 300-grapheme budget, removable mentions (handles looked up), the link card, Copy link, Post with a View link, offline and space refusals, a first-run preview whose Not now records nothing (the next post asks again, with a Turn off action). Share to Bluesky beside Done on the check-in summary (public, non-space answers only: `shareText#checkinSummaryPayload`), on a custom board and a saved chart (public trackers only), challenge invites with correct mention facets; `referralInvitePayload` for the invites page. postService: the mention reserve matches the budget, mention facets cover exactly `@handle`, the OG thumb waits at most 5 s. `check-sharing.mjs`. Open: a signed-out reader of a shared board, chart or challenge link meets sign-in first (the gate); `api/share.js` copy and colours (P7.2). |
| 2026-10-19 | claude/concept-d-build | P6.14 | The Bluesky composer (`app/Composer.jsx`, `hooks/useBskyCompose.js`, `utils/shareCompose.js`): the message with its budget ("167 left, mentions included"), removable mentions that say who when a handle can't be found, the link card, Copy link, Post (never natively disabled: it keeps focus while it posts and after a failure, and reads why it waits, announced once). Entry points: D3's "Share to Bluesky" (public answers only; a dataset posts its rows' names; the check-in alone when nothing public was answered), a board's ⋯ and a chart's sheet (`utils/shareBoard.js`; the public charts' figures; a chart's Share waits while the sheet holds changes), a challenge's share and invite, a tracker's "Preview a post" (built from the settings on screen). Auto-share's figure is `utils/shareLog.js#logShareFigure` (a summed goal in its window: "Run this week: 14.1 of 20 km"); Include the figure off keeps every figure out of the text, the card and the OG image. Decided here: a first-run preview is consent only when posted (Not now, Esc, the scrim and the close button skip that one post, so the next asks again); a preview held during a check-in opens on the summary; every shared link is public (a permalink or your profile, never the Board); a post about a tracker off your profile says it is public on Bluesky anyway. Shared: `ui/Sheet.jsx` (a sheet opened from a closing sheet gives focus back to that sheet's opener; `closeDisabled`; `data-overlay="closing"`), `ui/Toast.module.css` (toasts at the top on a phone while a sheet is open), `ui/Chip` (`removeDisabled`, the remove ring inside the chip), `state/trackerStore.js` (`logShareContent` and the milestone share use the pure builders; `previewTrackerShare(t, { share })`). `check-sharing.mjs`. Open: NewChallenge (groups) still says "Share on Bluesky"; the harness can't drive a slow or failed post, offline, or a DID-only mention (a scratch driver did). |
| 2026-10-19 | claude/concept-d-build | P6.1–P6.9 | Landing at signed-out `/` built from a live sample week (`utils/landingSample.js#buildLandingWeek`, `utils/landingModel.js`), sign-in with a handle typeahead, create account; first run in three steps (ideas, how friends see you with the referral invite, when and who) seeding trackers and `times` check-ins (`utils/firstRun*.js`, `check-welcome.mjs`). Reminders by web push, env-gated (`docs/design/reminders.md`, `sql/024_push_reminders.sql`, `backend/api/push/*`, `public/sw-push.js`, `check-reminders.mjs`, `backend/scripts/check-push.mjs`); turning one on sends that check-in's times to the app's server, noted under D-1. Time (running clock, categories, double-stop reconcile), projects (steps, linked steps, reorder), games (matches, rounds, cricket, the record, an editor after create) (`check-timeprojgame.mjs`). Journals with photos and dashboards on the Board (`check-journalboard.mjs`). Auto-tracking from another app (`utils/connectionForm.js`, `check-connection.mjs`). Fixture variants `depth`, `double-stop`, `journal`, `dashboards`, `connected`. Open: deploy steps for reminders (apply `sql/024`, VAPID keys, a cron: `*/5` needs a paid Vercel plan); `useReminderSync` runs only on check-in pages; `metrics.habitStreak` reads the real clock instead of `now`; delete the unused `buildLandingSample` and `LogBodies.jsx` ListBody once nothing pins them; boards inside a space; the landing keeps `data-screen="sign-in"`; `[App name]` waits on D-14. |
| 2026-10-19 | claude/concept-d-build | P6.7, P6.8 | Journals: a list tracker's page draws its entries by day with photos, a viewer (Previous, Next, a live line), Edit through the log sheet, Delete with Undo (an entry with photos asks first, no Undo: the PDS drops the blobs); the composer keeps, removes and adds photos up to four, None lets a pick go, Log it says why it can't save, no photos in a private space (`docs/SPACES.md`). Boards (D-4): the Board Select, New board, Rename, Delete, charts as tiles (calendar on a soft-to-mark ramp), Add a chart, Arrange, search narrows a board; "Days the goal was met" is judged per period by the goal engine (`utils/dashboard.js#goalRate`) and only offered with a per-period goal. `utils/journal.js`, `utils/dashboard.js`, `check-journalboard.mjs`; fixture variants `journal`, `dashboards`. No delete of an entry with photos offers Undo anywhere (`utils/entryActions.js#deleteEntry`; its toast names the photos), and History asks first for a dataset row with photos as the journal does. Open: sharing a board or chart (P6.14); your own card in Friends (and the activity page, your profile's check-ins) deletes an entry with photos without asking first (`FriendCard.jsx` passes no `confirm`); on a phone with no boards yet, New board is at the end of the board (D5's tool row has no room). |
| 2026-10-19 | claude/concept-d-build | P5.1–P5.5, P6.11, P6.13, P6.16, P6.17 | Friends (Following, All, Discover; grouped cards, likes, replies inline on desktop, the Activity page, people search, Invite), someone's profile with tabs, followers and following pages, Track this too, Follow, the More menu (a minimal Report and Block); Groups and challenges (`utils/groups.js`, `check-groups.mjs`): the list, a challenge with standings, joining with your tracker or a copy, leaving, Start something together; You (profile edit, level and badges, every settings row), Notifications, Achievements, the leaderboard, Blocked accounts, export (`utils/exportData.js#exportDocument` now covers every record kind). `check-friends.mjs`, `check-groups.mjs`. Open: no screen for a private group itself (members, delete group; members are added from the challenge); owner edit of a challenge beyond name; leaving doesn't offer to delete the cloned tracker; a challenge `color` field (lexicon, additive); the harness keeps the AppView dark, so notifications with rows, others' notes and live engagement counts are unshot (a `--social` fixture mode would cover them); the Bluesky composer is still the preview (P6.14); P6.12 and P6.15 are partial. |
| 2026-10-19 | claude/concept-d-build | P2.11 (deletion half), review fixes | Deleted the legacy UI: `src/components/` (incl. `mt/`), `src/styles/main/`, `src/App.jsx`, `public/theme.css`, `dev/`, `scripts/build-main-css.js` (and the `build:main-css` prefix on `dev`/`build`: both are plain `vite` now), `scripts/check-timeline.mjs`, `scripts/preview/fetch-fonts.mjs`, `chromeStore`, `timelineStore`, `screenStore`, `clockStore`, `useChrome`, `useClosePage`, `sheetRoutes`, `utils/timeline.js`, the view-model utils and `constants/uiStyles.js`. `check-tokens.mjs` bans any import of a legacy path from `src/app`, `src/screens` and `src/main.jsx`. The harness targets the new routes (`shoot.mjs --all`) and spawns vite directly, killing its process group on exit. Review fixes: an empty snapshot waits on the loading screen for this session's first load (`store.settledAt`, `gate.js#awaitingFirstLoad`), signed in with nothing to show the boot screen is bare (no tabs before first run) and says when the device is offline; a failed first load with no snapshot raises a Try again toast (`effects/LoadErrorPrompt`); the signed-out toast can't be dismissed and comes back (`effects/useStateToast`); the sync status reads `useAuth().offline` ("Can’t reach the server"), sits on its own line on a phone and under the FocusBar in flows; opening Notifications marks them read; a flow's route error has Leave, no raw exception, and a failed chunk reloads once; Checkin preloads CheckinDone; the sidebar is an `aside`, the clock strip a region; `tabForPath` knows your handle; the check-in page sets the theme-color meta; the List/Board switch keeps focus; sign-in errors are plain words, a back/forward-cache restore unlocks the sign-in buttons, and Create an account returns to the deep link it came from. Unreferenced salvage is listed in data-map §7.4 and bundled by `check-social-models`. Checks: check-tracker-models 881 (`CHECK_WITHOUT_LEGACY=1` too), check-social-models 332, check-checkin 549, check-shell 187, check-tokens 520, check-controls 268. CLAUDE.md still describes the legacy tree and commands: its rewrite needs the owner (P7.1). |
| 2026-10-19 | claude/concept-d-build | P2.8–P2.10, P2.11 (boot half) | `index.html` boots the new app: `src/main.jsx` (ref capture, theme, data router over `app/routes.jsx`), `app/AppRoot.jsx` (effects above the gate; `html[data-app]`), `Shell`/`FocusLayout`, `nav.js`, `overlays.js` (the composer placeholder, held during a check-in), `keyboard.js`, `SyncStatus`, `RunningClock`, every route as a lazy placeholder screen under `src/screens/`, the minimal sign-in. `state/uiStore.js` is the composer registry only. Legacy files are still on disk but unreachable; deleting them is the rest of P2.11. `check-tokens.mjs` now also checks `src/app`, `src/screens` and the `index.html` pre-paint script. |
| 2026-10-19 | claude/concept-d-build | P3.1–P3.7, P3.9 | Home (`utils/homeModel.js`, `check-home.mjs`) with the ledger, rails and every undrawn state; the check-in flow and summary (`utils/checkinFlow.js`, `check-checkin-flow.mjs`); check-in setup (`utils/checkinSetup.js`). Open: "Let it go" on an unfinished catch-up is not yet respected by the check-in route; a challenge rank source for "Now 2nd in …"; reordering check-ins; fixture variants for no trackers and running-clock catch-ups. |
| 2026-10-19 | claude/concept-d-build | P3.8, P4.1–P4.5 | Trackers list and board with the desktop inspector, a tracker's page with history, the log sheet, New tracker (four steps and one page) and tracker settings. `check-trackers.mjs` (108). Open: folder editing (D-13 gap), game editor after create, linked project steps in create, the connecting UI (P6.9), a fixture with dashboards. |
| 2026-10-19 | claude/concept-d-build | P2.8–P2.11 | The swap: new boot, gate, global effects, Shell/FocusLayout, lazy routes with placeholders, sign-in, harness rewritten for the new UI (`--all`, both themes), legacy UI deleted; `check-shell.mjs` (187). Pre-registered for the screen groups: the `log` overlay (`openLogSheet`) and `/friends/groups/new`. CLAUDE.md updated for the new layout. |
| 2026-10-19 | claude/concept-d-build | P2.1–P2.7, salvage | `src/ui/` (tokens light and dark, self-hosted fonts, about 60 primitives with a gallery at `ui-gallery.html`; `check-tokens.mjs` 520 pairs, `check-controls.mjs` 268 checks, `shoot-gallery.mjs` 44 shots). Salvage modules and hooks for P2.11 with `check-tracker-models.mjs` (2758) and `check-social-models.mjs` (990). CSS Modules chosen (P2.3). |
| 2026-10-19 | claude/concept-d-build | P1.1–P1.8 | Check-in records, store actions, `utils/checkin.js` (491 assertions), leak fixes, offline and session robustness, fixture. Left for the shell: mount `useForegroundResync`, show `useAuth().needsSignIn`, gate first run with `utils/onboarding.js#needsOnboarding`. Open edge: a transient space read failure can make a space clock look orphaned (`localClockOrphaned`). |
| 2026-10-19 | #155 | P0.4 | Owner accepted the recommendations, with changes: hard swap (no users yet), any number of check-ins with four schedule kinds, Trackers kept as a complete direct path, a one-page create. D-8 still open. |
| 2026-10-19 | #155 | P0.1–P0.3 | Design docs, artboards and renderer committed; CLAUDE.md updated. |
