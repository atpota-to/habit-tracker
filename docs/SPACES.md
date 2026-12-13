# atproto Spaces (private data)

Initial support for [atproto Spaces][blog] — the permissioned-data extension
specified in [proposal 0016][spec]. The default is unchanged: trackers go to
your public repo and onto the firehose. A space is an opt-in second destination
for people who want their data off the public network, and for groups and
challenges only their members can see.

**Spaces are alpha.** The SDK snapshot is published under npm's `alpha` tag
(`@atproto/api@0.0.0-spaces-alpha-*`), the spec says details and terminology are
still expected to change, the reference implementation has had no security
review, and the sandbox PDS offers no backups. Treat anything you put in a space
as testable, not durable. Everything in this app is built to degrade to the
public network when spaces aren't available, which is the common case today.

[blog]: https://atproto.com/blog/atproto-spaces-alpha
[spec]: https://github.com/bluesky-social/proposals/tree/main/0016-permissioned-data

## What a space is, and what it isn't

A space is an **authorization and sync boundary**, identified by a triple:
a **space authority** (a DID), a **space type** (an NSID), and a **space key**
(an rkey-shaped string). Each member keeps their own *permissioned repo* for the
space on their own PDS; an app assembles the space by pulling each member's repo
from its host. Records are addressed with a literal `space` segment:

```
space:  at://{authority}/space/{spaceType}/{skey}
record: at://{authority}/space/{spaceType}/{skey}/{authorDid}/{collection}/{rkey}
```

A public collection NSID always contains at least two dots and `space` contains
none, so the two URI forms are never ambiguous. `src/utils/spaceUri.js` is the
only implementation of that rule — parse with it rather than splitting by hand.

**A space provides access control, not confidentiality.** It is not end-to-end
encrypted. The PDS storing the data reads it, and so does every application any
member signs in to — that is a deliberate design decision in the spec, because
server-side search, indexing, notification and moderation all need it. Removing
someone from a space closes the door going forward; it cannot retract what their
app already synced.

This matters for copy. The app never calls a space "encrypted" or "private from
your host". The user-facing sentence lives in one place,
`SPACE_COPY.notEncrypted` in `src/constants/spaces.js`, and every surface that
offers a space shows it.

## The two space types

Both are declared as `"type": "space"` lexicons in `lexicons/`, which is also why
`scripts/validate-lexicons.js` now validates two shapes.

| Type | Key | What's in it |
| --- | --- | --- |
| `to.atpota.tracker.personal` | `self` | One private space per account: your trackers, entries and folders, off the firehose. |
| `to.atpota.tracker.group` | TID | A space several people share. Trackers, entries, folders, comments, and a challenge plus its participants. |

`SPACE_COLLECTIONS` in `src/constants/spaces.js` mirrors each declaration's
`collections`. That list is load-bearing: the OAuth `space:` grant defaults to
it, so a collection missing there is a collection the app cannot write into that
space.

A simplespace space has no name field. A group's name is therefore a **descriptor
record** written into the space — a `folder`, which already means "a named
collection of trackers". For a challenge space the challenge record's own name
wins. `spaceService.loadSpaceLabel` reads whichever exists.

## How it's wired

### Writes ride the existing outbox

Threading a `space` argument through every write site would have been about
fifty call sites and fifty chances to get it wrong. Instead a record's
destination is **read off the parent it already names**: a tracker in a space has
a space-form `uri`, and an entry carries `tracker`, a participant carries
`challenge`, a comment carries `subject`. `trackerStore.inferSpace` resolves it,
`enqueuePut` applies it, and the outbox op gained a `space` field that the drain
switches on (`com.atproto.space.*` instead of `com.atproto.repo.*`). Offline
queueing, coalescing, retry and the permanent-failure drop are all unchanged.

Two guards fall out of that design:

- `space` is part of the outbox coalescing key, so the same `collection/rkey` in
  the public and permissioned repos can't clobber each other's queued op.
- A record only follows its parent into a space whose type **declares** that
  collection. A dashboard widget charting a private tracker stays a public
  personal report record, because `dashboard.widget` isn't in the space's
  collections and the grant wouldn't cover it.

A tracker's destination is fixed at create. Moving one would rewrite its own
at:// URI and every URI pointing at it, so the app doesn't offer it.

### Reading your own repo vs. reading the space

Reading **your own** repo in a space needs only the OAuth grant, so it goes
through the ordinary BFF agent (`spaceService.listSpaceRecords`, folded into
`load()` by `trackerStore.mergeSpaceData`).

Reading **another member's** repo needs a *space credential*: the authority mints
one in exchange for a delegation token from your PDS, and binds it to a key you
hold (DPoP `cnf.jkt`). That key belongs in the confidential client, not the
browser, so the whole dance runs in the backend:

```
getDelegationToken (your PDS, OAuth)
  → getSpaceCredential (space host, Bearer + DPoP, + client attestation if gated)
  → listRepos (space host)
  → listRecords per member repo host (same credential, fresh proof each request)
```

`backend/lib/spaces.js` implements it; `backend/api/spaces/read.js` exposes it at
`POST /spaces/read` and returns `{ records, members, partial, failures }`.
`partial` is true when a member's host didn't answer, and callers must surface
that rather than present a short list as the whole group.

Both reads need a session, so nothing in a space is read signed out. The
public pages a visitor can open (P6.19, `app/nav.js#publicPageOf`) leave out
the `/space/…` form, which shows the sign-in; behind that,
`hooks/useSpaceRecord` answers `'signedout'` at once, `hooks/useChallengeRecord`
says `members` without reading, and a group's notes aren't read.

**There is no relay and no firehose for permissioned data** — the repos are
deliberately non-rebroadcastable. So the Jetstream consumer and the Supabase
AppView cannot index any of this, ever. That is why `/spaces/read` exists, and
also why the private group leaderboard works *today* while the public one still
waits on the consumer.

### The SDK, and why the backend doesn't upgrade

The backend pins `@atproto/api@^0.18.0`, which predates Spaces, so
`agent.com.atproto.space.*` doesn't exist. Rather than move the production auth
path onto an alpha snapshot built off a PR branch, `proxy.js` routes
`com.atproto.space.*` and `com.atproto.simplespace.*` through the OAuth session's
own `fetchHandler`, which already applies the DPoP-bound access token and
resolves the PDS. Adding a method means adding it to the agent shim in
`oauth-client-backend.js`; the backend needs no change.

## Turning it on

Two gates, both of which must pass before any space UI appears.

**1. The backend must request the `space:` OAuth grant.** Set `ENABLE_SPACES=true`
on the backend. It is off by default on purpose: the base scope
(`backend/lib/scopes.js`) does not cover permissioned data, and an authorization server that doesn't understand the
`space:` scope syntax can reject the whole authorize request — which would take
sign-in down for every user, to buy nothing on a PDS that doesn't serve spaces
anyway. The grants requested are:

```
space:to.atpota.tracker.personal?manage=create&manage=update&manage=delete
space:to.atpota.tracker.group?authority=*&manage=create&manage=update&manage=delete
```

`authority=*` on the group scope is what lets you into a group anchored on
someone else's DID; `manage=*` is what lets the app create and administer spaces
through `com.atproto.simplespace`. Existing sessions keep the scope they were
granted, so flipping the flag requires signing out and back in.

**2. The account's PDS must serve Spaces.** `spaceService.probeSupport` calls
`listSpaces` once and caches the answer in `localStorage`. Today this means the
alpha sandbox PDS; sign-up needs an invite code and the data is wiped after the
alpha. Settings → Private spaces (`/settings/spaces`) says which gate failed and
offers Check again, except for gate 1, where only signing out and back in once
the backend has it on will help.

## What's deferred

- **Charts of private trackers.** A chart on a board is a `dashboard.widget`,
  a public record storing the charted tracker's URI, so charting a space
  tracker would publish the space. The fix is boards and charts that live in
  the space; until then the chart sheet (`screens/boards/ChartSheet.jsx`)
  lists a space tracker but says it can't go on the board, and `createWidget`
  refuses.
- **Photos on private entries.** A photo is a blob uploaded to the *public*
  repo (`com.atproto.repo.uploadBlob` through `/oauth/upload-blob`, which has
  no space path) and shown through the unauthenticated
  `com.atproto.sync.getBlob` URL, so a photo on a space entry would be
  fetchable by anyone with its CID, or dropped by the PDS as unreferenced.
  Part of the leak rule: until space blobs exist, the log sheet offers no
  photos on a journal entry or a dataset row whose tracker is in a space and
  says so in one line (`utils/journal.js#SPACE_PHOTOS`) beside the
  not-encrypted sentence.
- **Cross-space search, feeds and notifications.** All of them are AppView
  features, and the AppView cannot see permissioned data.
- **Leveling/XP from space activity.** `trackerapp_levels` sums indexed
  records, so private activity earns no XP. Scoring it locally would break the
  documented SQL⇄JS parity contract and let a private tracker inflate a public
  number.
- **Moving a tracker between repos**, per the URI-rewrite problem above.
- **Incremental sync** (`listRepoOps` and the LtHash commit digest). Reads are
  currently a full `listRecords` per member per collection, which is fine at
  group scale and wrong at community scale.
- **Client attestation is implemented but untested** against a real allow-list
  space; the app creates `appAccess: open` spaces, which need none.
