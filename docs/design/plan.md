# Concept D: build plan

The plan for replacing the Multitrack UI with Concept D (`docs/design/spec.md`).
It is meant to be picked up by any session, so keep it current.

There are no users yet, so the new UI **replaces the old one outright**
(decision D-7): no switch, no parallel tree. The legacy UI is deleted once the
new shell and sign-in exist (P2.11), and features come back as they're rebuilt.

## Next session: start here

Where the build stopped (2026-11-01, on `claude/gracious-clarke-i18xpk`, not
merged yet: P6.20, P7.6 and P7.7). Every item in this plan is done. What is
left is not code the plan can schedule, in this order:

1. **Deploy steps nothing in the code can do.** `docs/SETUP.md` has each step
   and "The orders that matter"; these are the ones this branch adds or moves.
   1. **Supabase.** Apply the SQL in file-name order through
      `sql/025_review_fixes.sql`, and expose the `trackerapp` schema. `025`
      goes in before the backend's supporter checkout (it records each
      Checkout Session in `stripe_checkout_session`, and without the column
      every checkout answers `unavailable`), before the frontend that reads
      `trackerapp_feed_entries` and orders standings by `score`, and before
      the consumer (it calls the three-argument `trackerapp_purge_accounts`).
      Then run `REFRESH MATERIALIZED VIEW trackerapp.trackerapp_challenge_leaderboard`
      once. Running `010`, `012`, `016`, `018`, `019`, `020`, `022` or `023`
      again after `025` puts back an older version of something `025`
      replaced, so apply `025` again after it and refresh once more
      (`docs/SETUP.md` §1, which records only `001`, `002` and `010` to
      `014_social_graph_engagement.sql` as applied on the shared project).
   2. **The backend**, redeployed: the shared session restore
      (`lib/restore.js`), one-record space reads, the outbound host rules and
      the bounded Stripe and push runs are all new. `PLC_URL` must pass the
      host rules (https, the default port, a public name), or every did:plc
      lookup for reminders and spaces fails; the backend warns at start. Set
      `STRIPE_PRICE_PREVIOUS` whenever a Stripe price is rotated, or a
      checkout opened on the old price and paid after the switch never gets
      its badge.
   3. **Reminders**: the VAPID keys, `CRON_SECRET`, Supabase, and a scheduler
      that calls `/api/push/send` every 5 minutes (`backend/vercel.json` has
      no `crons` block; `docs/SETUP.md` §8).
   4. **Private spaces and groups**: publish the lexicons
      (`scripts/publish-lexicons.mjs`, all 27) and add the `_lexicon` TXT
      records it prints, then set `ENABLE_SPACES` and redeploy the backend,
      then deploy the frontend (§9). Open Social groups come on with
      opensocial.fyi unless `GROUP_HOSTS` names other hosts or `off`;
      `SPACE_SCOPES=wildcard` is for development. Anyone signed in before
      signs in again to get the space grants.
   5. **The consumer**, on a long-running host, after `025`: without it the
      consumer skips account purges, so deleted and taken-down accounts would
      stay on every surface. Its settings are in
      `jetstream-consumer/.env.example` (only `SUPABASE_URL` and
      `SUPABASE_KEY` are required). Until it runs, the social surfaces say
      they are coming online.
   6. **What only a real deploy or device can check**: the OG card's fonts
      (it falls back to the bundled sans if Vercel's edge bundle leaves the
      `@fontsource` files out: `docs/OG.md`), the iOS standalone viewport
      fix and Safari's view
      transitions (P7.4), and a Vercel Firewall rate-limit rule for the
      sign-in routes (the backend's own limits count per instance, §3).
2. **D-14, the app name.** Naming the app is one edit to
   `src/constants/app.js` (the manifest, `index.html` through the Vite
   `appWords` plugin, the OG card, the share page, Brand, the sidebar and the
   composed Bluesky posts all read it), plus `backend/lib/config.js`'s
   `client_name`, which an account's host may show at sign-in (the backend is
   its own project and keeps its own copy). Until then composed posts and the
   OG card say "[App name]".
3. **Owner decisions**, this branch's first:
   - **The copy** in "Copy waiting for sign-off" below.
   - **D-26 to D-30**, built as defaults and waiting for the owner
     (`decisions.md`): a group closed to you holds your records and refuses
     new writes, but lets deletions through (should a deletion still go into
     a closed group?); a link into a group that isn't yours asks before it
     reads; your records in a space that can't be read now stay, marked,
     including after a definite refusal of your own read, for as long as the
     space is in your list; a tracker already in a group its admins opened
     to anyone keeps taking your logs, while nothing new (a tracker, a
     challenge, a copy) is made there; the group host lookup is off on each
     device until you turn it on.
   - **`OUTBOUND_BUDGET`** (`backend/lib/spaces.js`): one `/spaces/read`
     makes at most 200 calls. Each writer costs a DID document (unless the
     instance has it cached) and a page per collection, so in a large group
     a cold read names the writers past the budget `budget`, and its board
     and members say not every member could be read. Raising it lets one read
     make more outbound calls inside its 20 s.
   - **Stripe `incomplete` subscriptions**: checkout refuses a second
     subscription only while Stripe says the tracked one pays (active,
     trialing or past_due: `backend/lib/stripe.js#PAYING_STATUSES`). A first
     checkout whose payment is still `incomplete` doesn't block a second, so
     if the first is paid later both could be paying.
   - **Delete what I wrote across tabs**: `clearing` and `cleared`
     (`state/spaceStore.js`) and the tracker store's `_clearedAt` are per tab.
     The outbox discard is shared, but a put another tab already has in
     flight into the group when this tab clears it isn't deleted again if it
     lands after the clear. Fix it (a message between tabs) or accept it.
   - **iOS, `docs/ios/port/00-conventions.md` §8**: I-10, a nonce on the
     native sign-in redirect, which would close the case of a page inside
     the sign-in sheet redirecting to the app's scheme with a session it
     holds (the default ships v1 without it; it needs the backend change 03
     §2.5 plans, `isAllowedNativeRedirect`, to admit exactly
     `?signin=<32 hex>`), and I-30, 44pt ledger rows on iOS against the
     web's 37px (10 §12 item 3 and 11 disagree until the owner answers; the
     44pt default binds meanwhile).
   - **Smaller calls**: an app-made group's member count, for its owner,
     includes people added who haven't joined (`hooks/useGroups.js`); while
     a group's writer list is cut short, the people whose joining isn't
     known (`spaceService#loadGroupMembers`, `joined: null`) are listed as
     members, so Copy invite link may hide, and the partial line says only
     that someone may be missing (`groups.js#splitMembers`); a group
     opened to anyone keeps the lock icon and `notEncrypted` under
     `hostedOpen` on its page; the 400-day flag after an authorization server
     refuses the space grants (`backend/api/oauth/callback.js#SPACES_REFUSED_TTL_MS`)
     keeps Private spaces on "refused" until a new sign-in; the consumer asks
     again at every sweep about an account its PDS answers `RepoNotFound` for
     (purging it would act on a host's answer, not a firehose event).
   - **Still open from before**: whether "[App name]" may appear in real
     posts before D-14; the dark manifest splash on a light device (spec
     §10.6); the store writes `share` on every tracker kind and
     `preferences.autoShareEnabled`, but only the time, game and project
     lexicons declare `share` (without `trigger`) and `preferences` declares
     neither; the 9 modules data-map §7.4 lists with no importer (keep or
     delete) and whether to archive `docs/tracker-framework*.md`; spec §10.20
     (the current-tab pill's fill under 3:1); the desktop toast band's 280px
     floor, which lets a brief toast reach over the main column between 1000
     and about 1240px.

**Known gaps** (none blocks a user; each is noted where it lives):
- P6.18's: the harness can't end a session, fail one page or one
  collection, hold the store's own retry, push another device's edit or hold
  a Bluesky post, so those states were checked by reading the code; after a
  refresh that fails, Home and Friends show the cache without a word; folders
  can't be ordered among themselves and D12's "Start any day" needs a rolling
  window (both need a lexicon field); the neutral boot for a flow address
  relies on this device's session hint.
- P6.19's (spec §10): a failed OAuth lands on the bare origin and loses the
  link (the backend returns errors to `FRONTEND_URL`); the link rides router
  state, so reloading `/sign-in` loses it; a device with a stale session hint
  flashes the app's chrome before a public page.
- P7.3's (spec §10.25): axe's "needs review" items left are false positives
  (the ledger's `th-has-data-cells`, contrast it can't judge on a key hint or
  a ring); a few names contain their visible words without starting with
  them (the people picker's matches, the presets and +1); the tab bar's badge
  name reads "You , 5 new notifications" (not voiced); the check-in summary
  has no scroll padding for its sticky Done (no walk found a covered stop).
- P6.20's and P7.6's: a closed code the store noted from your own listing
  (the alpha's `SpaceDeleted`, `AppNotAuthorized`) stays for the session
  after a later listing comes back whole, until a read through the backend
  clears it; the harness can't make a sign-in that covers one space type and
  not the other, so that state is checked by `check-groups` only; photos,
  charts and XP in a space, Leave, and joining or leaving an Open Social group
  from the app wait (`docs/SPACES.md`). Backend: the push store's Supabase
  calls have no timeout of their own; a push run starts no reminder after
  15 s and leaves the rest due for the next run (`skipped.budget`); a
  webhook that chains three slow Stripe calls can pass 30 s (Stripe retries
  it, and handling is idempotent); a checkout Stripe opens after the 25 s
  answer is expired only if the platform lets the late work run, else Stripe
  expires it after 24 hours; one session restore try and the proxy's
  non-space calls have no timeout of their own. Consumer: taken-down and
  suspended accounts aren't swept and wait for their own event or `node
  src/backfill.js <did>`; a did:web over http can't be read back in
  development even with `ALLOW_INSECURE_REPO_HOSTS`.

**How the build was run.** Each item was one group with file ownership: a
builder (or a few, each owning its files), then reviewers by lens (looks and
accessibility; behaviour and data; an adversarial pass for writes, hangs and
leaks; a signed-in regression diff against the previous main), a fixer, and
a verifier, with a second round when the verifier found leftovers. Every
screen is checked by shooting it with the harness in both sizes and themes
and reading the PNGs against its artboard; `--axe`, `--aria` and
`--focus-walk` (P7.3) check what a screen reader and a keyboard get, and
`check-store` runs the store and outbox whole against a fake PDS and two
tabs. Commit and push after each area: container restarts lose uncommitted
work.

## Copy waiting for sign-off

Every line users see that this branch added or changed (P6.20 and P7.6,
2026-10-31 to 2026-11-01), each once, as the source has it. It was checked
by pulling every string in `src/` that main (efc5032) doesn't have and
matching it here, and each line here against `src/`; lines a later round
replaced are left out, and so are error messages no screen prints.
`{name}` and the like are what the screen fills in; "[App name]" is
`APP_NAME`. To agree a line, delete it here; to change one, change the
source and this list together.

**Who can read it** (spec §7's privacy notes)
- `SPACE_COPY.ownGroupLead`: "Whoever made this group decides who’s in it,
  and anyone in it can read everything here, through any app they use."
- `SPACE_COPY.hostedLead`: "The group’s host keeps a copy, and the group’s
  admins decide who can read it. They can open it to anyone."
- `SPACE_COPY.hostedOpen`: "Anyone can read this group’s [App name] data."
- `SPACE_COPY.openUnknown`: "Opening it tells whoever runs the group who you
  are."
- `SPACE_COPY.inviteSend`: "Adding someone doesn’t tell them. Send them the
  link privately."
- `SPACE_COPY.hostedLookUp`: "This asks opensocial.fyi which groups you’re
  in." (another host: "This asks {host} which groups you’re in.")
- Groups and challenges; Friends: "Only members can open a group, unless its
  admins open it to anyone." / "Only members can open a group and see its
  standings."
- A tracker's page, in your own space: "Only you can ask for {name}."; a
  member's tracker in a space of no group kind: "Only the group’s members
  can ask for it."
- The log sheet and the match sheets: "{name} is in your private space, so
  only you can ask for this entry." / "{name} is in a private group, so only
  its members can ask for this entry." / "{name} is in a group, so only the
  people its admins let in can ask for this entry." / "{name}’s group is open
  to anyone, so anyone can read this entry and its note."
- Home, over today's rows: "{name} is in your private space." / "{names} are
  in your private space." / "{name} is in a private group." / "{names} are in
  private groups." / "{names} are in your private space or a private group.";
  with an Open Social group among them: "{name} is in a group." / "{names}
  are in groups." / "{names} are in your private space or a group."
- Home's challenge card and a challenge in a group this app made: "Only the
  group’s members can see these standings."; Home's card in your own space:
  "These standings are in your private space." (or "These standings are in
  a private space." in a space of a type this build doesn't know).
- The join sheet: "Joining shows your name and {scope} to everyone who can
  read the group. Leave any time; what you log stays yours." (after
  `hostedLead`) / "Anyone can read this group, so your name and {scope} show
  to anyone who opens it. Leave any time; what you log stays yours."
- Start something together: "Only the group’s members can open it." / "The
  group’s admins decide who’s in it." / "Only the person who made the group
  can add people."; after the picked group's lead, "Its members see how
  {tracker} is set up.". Take part: "{name} is in a private group, so a new
  one set up the same way counts for you." / "{name} is in another group, so
  a new one set up the same way counts for you in the group." (and "your
  private space", "a group").
- Invite, on a challenge in someone else's group: "Invite people to the
  group", then "Only the person who made the group can add people. Someone
  they’ve added joins from its link."
- Who can see it, for a tracker in a group: "A private group", or "Open to
  anyone" once a group host's admins open it. List rows: "· your private
  space", "· private group", "· open to anyone"; Add a chart's picker:
  "{name} (your private space)", "{name} (private group)", "{name} (open to
  anyone)". Under a tracker that can't leave its space, after its group's
  lead: "It can’t be moved out."; the choice itself: "Only you, or a group
  you pick. It can’t be moved out later." / "Only you. It can’t be moved
  out later." (curly apostrophes now, as beside `notEncrypted`); New
  tracker's summary for the step: "A private group". A challenge's Counted
  with reads the same word as the tracker's page.
- What a tracker in a space can't do, by where it is ("your private space",
  "a private group", "a group"; in New tracker "a private space or a private
  group"): "It never posts to Bluesky, and it can’t be liked or replied to,
  so nothing here leaves the group." ("…your private space.") / "A tracker
  in {place} can’t be liked or replied to." / "Folders are public records, so
  a tracker in {place} isn’t filed in one." / "Check-ins are public records,
  so a tracker in {place} can’t be in one. Log it yourself from Trackers." /
  "In {place}, so it can’t be added: anyone can look up a check-in" (a
  check-in's setup row, "In your private space, …").
- Private spaces, under the wide development grant: "This sign-in lets [App
  name] open every private space you can, and change or delete the ones you
  own, whichever app made them."

**Groups, their pages, and links into them**
- Rows: "Not added yet", "Didn’t finish adding", "Its host didn’t answer",
  "Can’t be opened here"; closed: "Not open to you", "Deleted", "Switched
  off", or "Can’t be opened here" (a server [App name] doesn't know, one
  that doesn't let it in, one it can't read yet); members: "Added, hasn’t
  joined yet".
- Lists: "Loading your groups"; "Couldn’t load your groups." / "Your groups
  need a connection."; under rows while your own listing is out, "Couldn’t
  load all your groups, so some may be missing."; Your challenges then, "A
  challenge in one of your groups may be missing."
- The group host lookup: "Your groups on {host}" with Look them up (read
  aloud while busy, "Looking"), and on Private spaces "Look up my groups on
  {host}"; "Looking up your groups on {host}" / "Couldn’t look up your groups
  on {host}." / "Looking up your groups on {host} needs a connection." /
  "You’re in more groups on {host} than this shows."
- A group's page: "This group didn’t open" / "Couldn’t open the group." /
  "Opening the group needs a connection."; "Couldn’t check whether groups
  work here" (with Check again); "This group isn’t open to you" / "It may
  have been deleted, or you’re not in it."; "[App name] isn’t open to this
  group’s members right now" / "Its admins can change that on the group’s
  site."; "This group was deleted"; "This group is switched off"; "This
  group can’t be opened here" / "It’s on a server [App name] doesn’t know."
  / "It doesn’t let [App name] open it." / "It’s on a server [App name]
  can’t read yet." / "Groups on other servers aren’t available on this
  account."; "Sign in again to open it". Ready: "Start a challenge here",
  "Open the group’s site"; a host that didn't answer: "Couldn’t reach the
  group’s host." / "The group’s host needs a connection.".
- Someone added who hasn't joined: "You were added to {name}." (or "…to
  this group.") with Join; "Joining needs a connection." / "Couldn’t join
  the group. Try again."
- Delete what I wrote: "Delete what you wrote in {name}?" (or "…in this
  group?"), "Your {2 trackers and 41 entries} in it go for good. What others
  have already read can’t be recalled." or "Nothing you wrote in it is
  left.", the button "Delete what I wrote"; "Deleting it needs a
  connection." / "Couldn’t delete it. Try again."
- Adding the app to a group host's group: "Add [App name] to this group" /
  "With [App name] in it, its members can start challenges here and log to
  them."; "An admin of the group can add [App name]."; when it didn't
  finish: "Adding [App name] didn’t finish, or the group removed it. Its
  admins can sort it out on the group’s site.", "Add [App name] again" /
  "It still didn’t finish."; refused: "Couldn’t add it to the group." (a
  definite no) / "Couldn’t add it to the group. Try again." (no answer) /
  "Adding it needs a connection." / "This group is switched off." / "This
  group is on a server [App name] doesn’t know." / "This group isn’t open to
  you."
- Toasts as a group changes: "[App name] is in {name} now." / "You’re in
  {name} now." / "Added {who} to {name}." / "Added {n} people to {name}." /
  "What you wrote in {name} is deleted."; refused: "Only the person who made
  this group can add people." / "Couldn’t add them. Try again." / "Couldn’t
  take them out. Try again." / "Couldn’t delete the group."
- New group where groups don't work: "Groups need private spaces, which
  don’t work on this account yet."; one left half made: "It’s made, but its
  name didn’t save, so it shows as “A private group” for now, and {the
  person you picked isn’t} in it yet." (or without the people) / "Setting it
  up stopped part way." / "Adding people stopped part way, so {2 of the 3
  people you picked aren’t} in it yet."
- Start something together offline: "You’re offline. Making a group needs a
  connection." / "You’re offline. Adding people to the group needs a
  connection."; its toasts: "You can’t start a challenge in that group." /
  "Couldn’t make the group." / "The group was made, but its name didn’t
  save. Name it from its page." / "The group was made, but not everyone was
  added. Add them from its page."; its done screen: "Open it" / "The group’s
  members can open it once it syncs."
- A link into a group that isn't yours: "Open this group?", then "A private
  group" over "Made by @{handle}", or "A group" over its handle, then
  `openUnknown`, Back and "Open it" (read aloud while busy, "Opening");
  offline: "Opening it needs a connection."
- A record this session can't read at its link: "This tracker can’t be
  opened here" / "This challenge can’t be opened here" / "This check-in
  can’t be opened here"; "It’s kept in your private space, and private
  spaces aren’t available on this account." / "It’s kept in your private
  space. Sign out and back in to open it."; "Couldn’t check whether private
  spaces work here"; "This tracker didn’t load" / "It’s kept in your private
  space, and it couldn’t be read just now. Try again later."; "This tracker
  needs a connection" / "It’s kept in your private space. Opening it needs a
  connection." (in a group, "your private space" reads "a private group", or
  "a group" for an Open Social group)
- Someone's tracker in a group, by why it can't be read: "It’s kept in a
  private group, and only its members can open it. This account isn’t one
  of them." / "It’s kept in a group, and [App name] isn’t open to its
  members right now." / "It was kept in a group that was deleted." / "It’s
  kept in a group that is switched off right now." / "It’s kept in a private
  group that doesn’t let [App name] open it." / "It’s kept in a private
  group on a server [App name] can’t read yet." / "It’s kept in a group on a
  server [App name] doesn’t know." / "It’s kept in a private group. Sign in
  again to open it." / "It’s kept in a private group, which only its members
  can open once signed in." / "It’s kept in a private group, and not all of
  it could be read. Try again later." / "It isn’t in the group any more.
  Its owner may have deleted it." In an Open Social group each "a private
  group" above reads "a group" ("It’s kept in a group, and only its members
  can open it. This account isn’t one of them.").
- A member's check-in one read can't reach: "Its owner has more in this
  group than [App name] can read at once."
- A challenge you joined in a group waiting on Open: "It’s in a group you
  haven’t opened here yet. Open it to see it."
- A challenge in a group closed to you, said once (its standings, else
  beside the foot, else its notes):
  "This group isn’t open to you." / "[App name] isn’t open to this group’s
  members right now." / "This group was deleted." / "This group is switched
  off." / "This group is on a server [App name] doesn’t know." / "This group
  doesn’t let [App name] open it." / "This group is on a server [App name]
  can’t read yet." / "This group can’t be opened here."
- Private spaces where they don't work: "Sign in again to use them" with
  "This app’s server turned private spaces on after you signed in, so your
  sign-in doesn’t cover them yet." or "The server that hosts your account
  says your sign-in doesn’t cover private spaces.", then "Sign out and back
  in to use them."; "Not allowed by your account yet" with "Your account’s
  sign-in server doesn’t allow this yet, so everything you track stays on
  the public network for now.", then "Once it does, sign out and back in to
  use them."

**A group read in part**
- A board: "Not every member could be read, so someone may be missing.
  Places show once they can be."
- Members: "Not every member could be read, so someone may be missing.";
  offline: "Someone may be missing. Loading the rest needs a connection."
- Challenges: "Not every member could be read, so a challenge may be
  missing."; both at once: "Not every member could be read, so a challenge or
  someone’s figures may be missing. Places show once they can be."
- A partial board's list, read aloud: "Figures so far" / "Figures so far,
  {challenge}".
- Under a board: "Averages in {unit}, from each person’s tracker for this
  challenge." / "Latest figures in {unit}, from each person’s tracker for
  this challenge." / "Averages in hours and minutes, from each person’s
  tracker for this challenge." / "Latest figures in hours and minutes, from
  each person’s tracker for this challenge."

**A tracker in a group closed to you, open to anyone, or not read now**
- Its lock line: "The group it’s in isn’t open to you any more, so you can’t
  log to it or edit it." / "[App name] isn’t open to its group’s members
  right now, so you can’t log to it or edit it." / "The group it was in was
  deleted, so you can’t log to it or edit it." / "The group it’s in is
  switched off, so you can’t log to it or edit it." / "The group it’s in
  can’t be opened here, so you can’t log to it or edit it."; beside a live
  Stop: "Stop still works, and keeps the session on this device."
- More's Duplicate, where the store wouldn't make a new tracker in its
  group (the same reasons as the store's toast below, worded for a copy):
  "Its group is open to anyone, so a copy can’t go in it." / "Its group
  hasn’t added [App name] yet, so a copy can’t go in it." / "Its group
  hasn’t loaded, so a copy can’t go in it." / "Your sign-in doesn’t cover
  groups yet, so a copy can’t go in its group. Sign out and back in to use
  them." / "Couldn’t check whether groups work here, so a copy can’t go in
  its group." / "Groups aren’t available here yet, so a copy can’t go in its
  group." / "Your sign-in doesn’t cover groups on other servers, so a copy
  can’t go in its group."
- How you log it's lock note, where Duplicate makes no copy: "Fixed once you
  log: {n} entries already use it." (elsewhere it goes on "Duplicate the
  tracker to start fresh."); for one entry, "Fixed once you log: 1 entry
  already uses it."
- Its row: "Its group isn’t open to you", "Its group was deleted", "Its group
  is switched off", "Its group can’t be opened here"; a record that may be
  stale: "May be out of date", or "{reading} · may be out of date".
- Private spaces: "Your tracker in your private space shows as this device
  last had it." / "Your {n} trackers in groups show as this device last had
  them." (also "in your private space and in groups").
- Trackers and the board: "These may be out of date: [App name] couldn’t
  read them all."
- The toast: the group's refused line and "That change wasn’t saved." ("This
  group was deleted. That change wasn’t saved."), or "This group isn’t open
  to you right now. That change wasn’t saved."

**Held private changes** (the sync words)
- "{n} private changes are waiting: this app’s server hasn’t turned private
  spaces on." / "… your account’s sign-in server doesn’t allow private spaces
  yet." / "… your account’s server doesn’t offer private spaces yet." / "…
  the server they’re kept on can’t take them yet." / "… their server isn’t
  answering." / "{n} private changes are waiting to be saved." One change:
  "1 private change is waiting: …", with "the server it’s kept on can’t take
  it yet" and "its server isn’t answering", or "1 private change is waiting
  to be saved."
- "1 private change is waiting. Sign in again to save it." / "{n} private
  changes are waiting. Sign in again to save them."
- "1 change can’t be saved: its group isn’t open to you." / "{n} changes
  can’t be saved: their groups aren’t open to you." (They do go if a later
  read says the group is open again, so "can’t be saved" may be too strong.)

**Other toasts and lines**
- "That day hasn’t loaded yet. Try again in a moment."
- "This clock was stopped on another device." / "This clock was stopped in
  another tab."
- "Saved, but some changes didn’t go through." (a tracker's settings)
- "The server didn’t answer in time." (a backend call that timed out, where
  a toast prints the error: checkout, billing, Edit profile)
- "This browser won’t let the app keep changes offline. Keep it open until
  they’ve synced."
- A post kept for later: "Couldn’t post to Bluesky. It will go out later." /
  "You’re offline, so the post to Bluesky will go out when you’re back
  online."; one that can't go: "Couldn’t post to Bluesky."
- A streak in a post, by the goal's period: "{7}-week streak on {name}." /
  "· {7}-week streak" / "{7}-week streak: {name}" ("day", "week", "month" or
  "year").
- The leak rule's refusals, {place} being "your private space", someone
  else's "a private space", "a private group" (one this app made), "a
  group" (an Open Social one) or the places joined ("your private space or
  a private group"), and {noun} "space", "group" or "space or group": "A tracker in {place} can only be in a folder
  in the same {noun}." / "A project can only link to a private tracker kept
  in the same {noun}." / "Trackers in {place} can’t be added to a dashboard
  yet." / "Likes aren’t available in {place} yet." / "Replies aren’t
  available in {place} yet." / "Trackers in {place} can’t be in a
  check-in." / "A change that would have made something in {place} public
  wasn’t saved."
- The composer, {place} as above: "That’s in {place}, so it isn’t posted
  to Bluesky." / "This is in {place}, so it can’t go on Bluesky."
- An entry in a space: "Likes and replies aren’t available in a private
  group yet." (and "…in a group yet.", "…in your private space yet.", "…in
  a private space yet.")
- Add a chart: "{name} is in a private group. Charts of private trackers
  can’t go on a board yet." / "{name} is in your private space. Charts of
  private trackers can’t go on a board yet." (and "…is in a group. …")
- The composer's photos: "Photos can’t go in a private group yet." / "Photos
  can’t go in your private space yet." / "Photos can’t go in a group yet."
- Home's desktop week: "Not counted" (a connected tracker that isn't
  counting); its caption, read aloud: "Your trackers outside your private
  space, Monday to Sunday" (or "… outside groups", "… outside your private
  space and groups").
- A new tracker the store won't make in a group host's group: "This group
  is open to anyone, so a new tracker can’t go in it." / "This group hasn’t
  added [App name] yet, so a new tracker can’t go in it." / "Your sign-in
  doesn’t cover groups yet, so a new tracker can’t go in this one. Sign out
  and back in to use them." / "Couldn’t check whether groups work here, so a
  new tracker can’t go in this one." / "Groups aren’t available here yet, so
  a new tracker can’t go in this one." / "Your sign-in doesn’t cover groups
  on other servers, so a new tracker can’t go in this one." / "This group
  hasn’t loaded, so a new tracker can’t go in it." (the join sheet says the
  same under its choices, and adds "None of your trackers in the group can
  count for it." when nothing can join).
- Home's challenge card in a space that isn't a group: "Private challenge".
- Agent access, by where the trackers it leaves out are: "Your tracker in
  your private space isn’t in them, because what an agent logs is public."
  (or "…in a private group…", "…in a group…") / "Your {n} trackers in your
  private space aren’t in them, because what an agent logs is public." (or
  "…in a private group…", "…in a group…", "…in groups…", "…in your private
  space and a private group…", "…in your private space and a group…", "…in
  your private space and groups…").
- Achievements, when the server's total is higher: "This device counts {n}
  XP. Your total, {m} XP, comes from the server, which also sees what other
  people’s records add."

**Connections**
- "New ones aren’t being counted" (a tracker's head, its Trackers row, its
  board tile).
- Settings, a distinct count over too many records: "There are too many
  {posts} to tell which values are new, so nothing new is counted. Counting
  how many {posts} there are would work, but it counts every {post}, not
  just new values."
- Settings, a day from another field over too many records: "There are too
  many {posts} to read them all, and each one’s day comes from another field,
  so nothing new is counted. Leaving “The date it counts on” blank would
  work."
- Bring in past history: "There are too many records to tell which ones are
  new, so nothing was brought in." / "There are too many records to read
  them all, so nothing was brought in."

**Supporters**
- The Support sheet: "Checking your supporter status" (read aloud) / "Your
  supporter status didn’t load." with Try again.
- Back from Stripe: "You’re already a supporter, so nothing was charged." /
  "Couldn’t check whether you already support the app, so checkout didn’t
  open." / "Couldn’t start checkout. Nothing was charged." / "Sign in again
  to start checkout. Nothing was charged." / "Couldn’t open your billing." /
  "Sign in again to manage your support." / "This account has no Stripe
  billing to manage."

**Worth a second look**:
- Home names a tracker in a private Open Social group "· private group" in its
  row (`utils/spacesView.js#spaceRowWord`, by whether the group is private)
  and "a group" in the line over the rows (`utils/homeModel.js#spaceSentence`,
  by its kind), so the same screen says both. Each follows spec §7; pick one.
- "This group hasn’t loaded, so a new tracker can’t go in it." (and
  Duplicate's "Its group hasn’t loaded, …") is also said where the host did
  answer but didn't say the group is private (no `readableBy`, or a group
  opened from a link whose host didn't confirm you're in it):
  `groups.js#newTrackerGroupCode` reads both as `unknown`.
- "Your sign-in doesn’t cover groups on other servers, …" offers no "Sign out
  and back in": a new sign-in helps only once the server asks for the
  `hostedGroup` grant.
- The place select under "A private space" in New tracker is named "In which
  space" (`screens/tracker/settings/WhoFields.jsx#VisibilityChoice`; its
  visible lead is "In"), and it lists groups, so its accessible name calls a
  group a space (spec §7). The docs and the iOS spec quote it; rename it with
  them.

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
  (doesn't block until P6.10) and D-14 (deferred).

## Phase 1 · Check-in data (D-1, D-2, D-11 decided)

- [x] **P1.1** Lexicons (additive): an optional `prompt` on the tracker
  lexicons; `to.atpota.tracker.checkins` (singleton, rkey `self`: each
  check-in's id, name, ordered trackers and schedule shape, never clock times);
  `to.atpota.tracker.checkin` (one record per check-in occurrence, rkey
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
- [x] **P6.20** Private spaces on the October 29 alpha, with Open Social
  groups beside the app's own (D-24; its defaults are D-26 to D-30):
  `com.atproto.space.*` and `com.atproto.memberspace.*` with space
  credentials and `space:` grants in place of `simplespace`; the space types
  `…personal`, `…group` and `…hostedGroup` and the record `…membership`;
  another member's records read in the backend (`/spaces/read`) and a group
  host asked only through `/groups/host`; the groups and private-spaces
  screens in every state they can reach, and the harness's `--spaces` world.
  Needs: P6.10.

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
- [x] **P7.6** A review of the whole repo and its fix rounds: the store and
  outbox, connections, leveling against `sql/025`, the feeds, the backend,
  the consumer and the SQL, and the security guards, each fix checked by a
  verifier; `check-store`, the backend's `check-session`, `check-spaces` and
  `check-stripe`, and the consumer's tests (`npm test`) join the checks.
- [x] **P7.7** The iOS port specs refreshed against the web app (D-25): pass
  1 (9fecf6f) the drift outside spaces, pass 2 the spaces and groups
  sections.

---

## Session log

Newest first. One line per session or PR: date, PR, items, anything the next
session should know.

| Date | PR | Items | Notes |
|---|---|---|---|
| 2026-11-01 | claude/gracious-clarke-i18xpk | P6.20, P7.6, P7.7, D-24 to D-30 | **Spaces on the October 29 alpha** (D-24): `com.atproto.space.*` and `com.atproto.memberspace.*` replace `simplespace`, in three space types: `…personal` (skey `self`, a personalspace only you read), `…group` (skey TID, a memberspace this app made, whose owner adds and removes people, published as `com.atproto.memberspace.member` records) and `…hostedGroup` (skey `self`, the app's space in an Open Social group, whose authority is the group's own DID on a group host); `…membership` (rkey `self`) is how someone added to an app-made group joins it, since a PDS lists a space (`listSpaces`) only once you wrote into it. Your own records in a space go through the proxy with the NSIDs passed raw (`backend/lib/spaces.js#rawXrpc`); another member's need a space credential, minted from a delegation token and held by the backend, so `POST /spaces/read` reads them: a space across its writers, or one record by a credentialed `getRecord` (`Atproto-Space-Want-Mac` with a fresh P-256 key share), 20 s a read, at most 200 calls split in equal shares between the writers in DID order, each writer cut short named with a code (`READ_FAILURE_CODES`). The `space:` grants are one per space type (`hostedGroup` only while `GROUP_HOSTS` names a host) or one wide grant under `SPACE_SCOPES=wildcard`; an authorization server that refuses them gets the person signed in once more without spaces. **Open Social groups**: `POST /groups/host` (`lib/groupHost.js`) asks only the hosts in `GROUP_HOSTS` (opensocial.fyi unless set) for `fyi.opensocial.getActorGroups`, `getGroup` and `createSpace`, with service auth your PDS mints, and only under D-30's rule. Groups and Private spaces list both kinds; a member holding `space.create` adds the app to a group; the app never adds people to or deletes an Open Social group, whose admins run it. **Screens and the harness**: a group's page in every state it can reach (loading, the ask, an invitee's Join, refused by code with Delete what I wrote, stuck with Add again, an unreached host, a partial board through `HeardFrom.jsx`), Private spaces, New group, Start something together's Who step, the join and invite sheets, Who can see it (only groups that keep it private are offered), a member's tracker, one of yours at a link this session can't read (`tracker/OwnSpaceRecord.jsx`) and the ask on record links (`shared/SpaceLinkConfirm.jsx`, D-27). `scripts/preview/spaces.mjs` fakes the alpha PDS, `/spaces/read`, `/groups/host` and opensocial.fyi behind the backend's own checks, and fails a run on a leak, a write into a closed group or an owner-only call on someone else's group; `--spaces` takes words for each state, `--groups error|hold|truncated|slow` makes the group host misbehave. **The review and its fix rounds** (P7.6): a review in eleven areas kept 80 of its 83 findings, a second review read the branch's own diff, and each fix round had a verifier. The store and outbox: one drain across tabs under the Web Lock `tracker-outbox-<did>`, each op read again just before it is written, public and space lanes with their own retry (5 s doubling to 5 min), an in-memory outbox when IndexedDB won't open, the snapshot written 400 ms after changes and held to 2.5M characters (`trimmedBefore`, with day writes refused before it), a resync that skips the public reads while `getLatestCommit` says the head hasn't moved, the clock singleton never written blind (`timerPlan`), auto-posts kept for later (`tracker-share-pending-<did>`), held space ops by reason with `syncStore#heldWords`, closed groups (D-26), cut scopes and `unreachable` marks (D-28). Connections: a read the 40-page cap cut never rewrites or deletes a day it didn't reach (`partialReadFloor`), `uncounted` and `undated` write nothing and say so, deleting a connected tracker mid-sync no longer brings it back. Leveling's local count follows `sql/025`'s rules exactly, and `useLeveling` shows the higher of the AppView's total and this device's. The feeds read `trackerapp_feed_entries`, page on `(indexed_at, uri)`, give every AppView read one 15 s attempt, and read Following in parts of 100. The backend: one session-restore helper (a session that couldn't be read just now answers 503, never a sign-out); deadlines in the proxy, `/spaces/read`, `/groups/host`, the upload, Stripe and the push run; one paying subscription per account, Stripe calls cut at 8 s and an answer within 25 s; reminders skip an account its PDS reports inactive. The consumer purges deleted, taken-down, suspended and deactivated accounts, reads back one that returns (and every 6 h asks the PDS of each deactivated account it remembers whether it is back), and removes a notification with its record. `sql/025` holds the SQL. **Security guards**: the proxy forwards only a table of methods (it walked the Agent by the header's segments, so a caller could have the backend send the DPoP token to any URL); checkout takes the account from the session and the webhook refuses an unsigned body; every outbound call from the backend and the consumer keeps to host rules (https on the default port, a public name whose addresses are all public, no redirects, a timeout and a size cap), and the hosted MCP server's PDS address does too; the consumer stores a handle only once it verifies; photos lose their metadata (EXIF, location) before upload; the CSV export neutralises formulas; anon reads only `did` and `status` of active supporters. **The last rounds**: a member may log to a tracker in a group its admins opened to anyone, but nothing new is made there (D-29: Duplicate held by `spacesView#copyLockOf`, Join offering no new tracker, and the store refusing one, `trackerStore#createTracker`); a challenge in a group closed to you offers no Join or Invite and says so once; Groups and Private spaces say when your own groups' listing didn't come back, and Your challenges waits for it; every line that called a group a space now says where a tracker is (`utils/groups.js#spacePlace`, `#placesWords`); `utils/groups.js#CLOSED_CODES` matches `CLOSED_SPACE_CODES`, so every closed code offers Delete what I wrote. A final sweep gave the store's refusal of a new tracker in a group host's group its real reason (`utils/groups.js#newTrackerGroupCode` over `spaceStore#groupOfferWhy`), shared by the join sheet and Duplicate in one family of lines, made Your challenges wait while a load folds in a new set of spaces, and say they didn't load when a group in it couldn't be read just now (`trackerStore`'s `spacesBehind`, `useOwnRecords({ spaces: true })`), named an Open Social group "a group" on Home and in `remoteSpaceWhy`, and gave a challenge's Counted with the tracker's own Who can see it word. **iOS** (P7.7, D-25): pass 1 (9fecf6f) brought the specs up to the web app outside spaces (the sign-in nonce, public pages, failed reads never read as none, fail-closed blocks), pass 2 the spaces and groups sections. **Checks** (on the final sweep's tree, by its verifier, `TZ=UTC`): every `check-*.mjs` passes (check-shell 694, check-tracker-models 927, check-social-models 445, check-checkin 501, check-welcome 455, check-trackers 394, check-store 278, check-spaces 160, check-groups 111, check-preview-social 90 with 1 known gap), check-tokens 520, lexicons 27, the backend's `npm run check` (check-spaces 637, check-session 118, check-stripe 129, check-push 38,641), the consumer's 46 tests, the production build; `--all` made 316 shots, each on its screen key, and axe found no WCAG A or AA violation in 20 phone shots in both themes (a group's page of each kind, two challenges, a tracker and its settings, Friends, Home, Settings and Private spaces). **Open**: "Next session: start here" and "Copy waiting for sign-off". |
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
