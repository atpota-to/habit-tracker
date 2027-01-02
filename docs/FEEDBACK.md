# Feedback

The app has a public feedback board (D-61, plan Phase 35, spec §6 "Feedback"
and §10.71): people send a bug, a suggestion or a question, vote for what
others sent and reply, and the board's owner and moderators say what became
of each. This page says how it is made of records, how to set it up, how to
moderate it, and what to change when something about it changes.

## What it is made of

Every record is one of [userinput.app](https://userinput.app)'s, unchanged,
the same ones Anisota's board uses. Nothing of ours stores feedback: no
table, no lexicon of ours, no server in between.

| What | Record | Whose repo |
|---|---|---|
| The board | `app.userinput.space` at the key `FEEDBACK_SPACE_RKEY` (`3n63bh3nzgg2q`) | the owner's, `ethogram.app` (`FEEDBACK_OWNER_DID`) |
| A piece of feedback | `app.userinput.discussion` (its kind is a tag: `bug`, `suggestion`, `question`) | whoever sent it |
| A reply | `app.userinput.reply` | whoever wrote it |
| A vote | `app.userinput.upvote`, at the feedback's own key, so one a person | whoever voted |
| A status | `app.userinput.status` (nine states; the newest from a moderator stands) | the moderator's |
| Pinned, hidden, replies closed | `app.userinput.pin`, `.hide`, `.lock` | the moderator's |
| Who moderates | `app.userinput.member` | the owner's only |

The constants are `src/constants/feedback.js`. A copy of each lexicon is in
`scripts/fixtures/userinput/`, which `check-feedback` holds every record the
app builds to; the source is userinput.app's own (Anisota vendors the same
files in `lexicons/`).

All of it is public, under the sender's own name, and shows in any other app
that reads these records (userinput.app itself, for one). The board, the
form and the Allow sheet each say so.

## Where it is read from

- **The board's record**: the owner's host.
- **Who moderates and what they decided**: the owner's member records, then
  each moderator's own repo. Never an index: a status from anyone else is a
  record too, and must count for nothing.
- **What you sent, voted for and replied**: your own host, which knows what
  you did a second ago.
- **Everyone else's**: [Microcosm](https://microcosm.blue)'s Constellation
  (which records link to the board, and to each piece of feedback) and
  Slingshot (each record). Both are public services that aren't ours; while
  they can't be reached the board says it didn't load. The privacy policy
  names them, since they see the address of whoever opens the board. Questions to
Constellation go through `services/linkIndex.js`, which a tracker counting
records that name you asks too (D-69).

A link to the board, or to one piece of feedback, shows a card of its own
where it is pasted (`docs/OG.md`, D-44): the top four, or what the feedback
says with its status and votes. `og/read.js` reads the same records by the
same rules, on the server, so what a moderator hid is on neither; a card
already drawn is kept up to an hour, and a service that showed one keeps its
own copy.

Nothing is kept on the device. A count you just moved is shown as moved for
two minutes while the index catches up.

## Setting it up (done, 2027-01-01)

The board is
`at://did:plc:t6nrcpfchakxdkz7zzeahgkd/app.userinput.space/3n63bh3nzgg2q`,
named Ethogram. The owner made it at userinput.app
(<https://userinput.app/s/did:plc:t6nrcpfchakxdkz7zzeahgkd/3n63bh3nzgg2q>),
not with the app's own button, and named one moderator there, so
`FEEDBACK_SPACE_RKEY` is that record's key. Three things follow from that:

- **The record has no tags.** The app then offers its own three kinds (Bug,
  Suggestion, Question: `FEEDBACK_SPACE_DEFAULTS`, through `kindsOf`) and
  writes the kind as a tag on each piece of feedback, so userinput.app shows
  the tags on the feedback but has none to filter the board by. Adding the
  tags `bug`, `suggestion` and `question` to the board at userinput.app
  gives it the same three.
- **Moderators can be named in either place**: at userinput.app, or as
  `ethogram.app` from this app's board, More → **Moderators**. Both write an
  `app.userinput.member` record in the owner's repo, which is the only
  place the app reads them from.
- **The app's own button is the fallback.** If the board's record is ever
  gone, everyone sees "Feedback isn’t open yet" with a link to Contact, and
  `ethogram.app` sees **Set up feedback**, which writes a new record at the
  same key (its name, and the three kinds as its tags).

What it took, for another deployment or another owner:

1. **The backend deployed** with `backend/lib/scopes.js`'s
   `INTEGRATIONS.userinput`. Its client metadata then declares the nine
   `repo:app.userinput.*` scopes, which the step-up needs. A host keeps the
   metadata for about ten minutes, so the first Allow right after a deploy
   can be refused once.
2. **The board made**, here (Settings → Feedback → **Set up feedback**, as
   the owner) or at userinput.app, and its key in `FEEDBACK_SPACE_RKEY`.
3. **The moderators named.**

Whatever this app writes asks the account's host for permission the first
time (the Allow sheet), since sign-in doesn't ask for it.

## Moderating

Signed in as the owner or a moderator:

- **On the board**, each row has a select with its status. Picking one sets
  it at once; the toast has Undo.
- **On a piece of feedback**, More has Set status (with a note shown under
  the status), Pin to the top, Hide, and Close replies. Each is taken back
  from the same menu by whoever set it. A reply's own More has Hide.
- **Hidden** means hidden in this app, from everyone but its author and the
  moderators. The record stays public in its author's repo; only they can
  delete it.
- **A report** (More → Report, on anything someone else wrote) is the app's
  private report, not a record: it arrives where every report does
  (`docs/MODERATION.md`). The app's own moderators (D-66) have it
  in their queue, where it can be dismissed and its account acted on; it
  is hidden here, by the board's moderators, since the app's index holds
  none of these records (`docs/MODERATION.md`, "Feedback").

The statuses, in the words the app uses: Open, Under review, Backlog,
Planned, In progress, Done, Declined, Duplicate, Closed. The last four are
resolved: the board opens on Active, which leaves them out.

## Permission

Writing another app's records needs the account's say. The nine collections
are an integration (`backend/lib/scopes.js`), declared always and asked for
by step-up the first time someone sends, votes or replies
(`FEEDBACK_WRITES`: everyone's three, a moderator's four more, the owner's
two more), never at sign-in. `check-oauth-scopes` holds the app's list and
the backend's together.

## Another account as the owner

`VITE_FEEDBACK_OWNER_DID` at build time names another account as the
board's owner (a staging deployment, or the preview harness's `owner` and
`setup` modes). Unset, it is `ethogram.app`'s DID. The board's key is the
same for any owner.

## Changing it

- **A record's shape** is userinput.app's to change. Copy the new lexicon
  into `scripts/fixtures/userinput/`, then `utils/feedback.js`.
- **Records are built only in `utils/feedback.js`** and written only through
  `services/feedbackService.js`, over the network, never the outbox
  (architecture rule 25).
- **What is sent where** is in the privacy policy (`src/constants/legal.js`:
  Feedback, and Microcosm under the services relied on). Change them
  together.
- **Delete my Ethogram data leaves feedback where it is**, as it leaves
  Bluesky posts: the page that lists what stays says so
  (`utils/accountDeletion.js#staysLines`).

## Checking it

- `node scripts/check-feedback.mjs`: the model, every record against the
  lexicons, and the store over fake hosts (who may do what, a failed read
  never an empty board, a vote put back when it didn't save).
- `node scripts/preview/shoot.mjs /feedback --feedback [mode]`: the screens
  over the same fakes. Modes: `open` (the bare flag), `moderator`, `owner`,
  `setup`, `closed`, `empty`, `ask`, `partial`, `error`. `feedback:clock`
  is one piece of feedback.

Only the reads have met the real services (plan P35.5): the app's
`readBoardPage`, `readCounts` and `readReplies` were run against the real
Constellation and Slingshot over Anisota's public board, and both allow a
browser at `https://ethogram.app`. The real board's record and its moderator
record were read from the owner's host, and through the app's own
`readSpace` and `readModerators` (2027-01-01). This app has written no real
record yet: the board and its moderator record are userinput.app's writes.
