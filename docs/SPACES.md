# atproto Spaces (private data)

Support for [atproto Spaces][blog], the permissioned-data extension specified
in [proposal 0016][spec]. The default is unchanged: trackers go to your public
repo and onto the firehose. A space is an opt-in second destination for people
who want their data off the public network, and for groups and challenges only
their members can see. [Atmosphere Groups](GROUPS.md) build on it.

**Spaces launched on the live network in December 2026**, and pds.atpota.to
and bsky.social both answer their methods (asked on 2026-12-27). This file was
written against the proposal as of 2026-12-01 and checked on 2026-12-27
against the reference server (`@atproto/pds` 0.7.3, `@atproto/space` 0.1.3)
and the documentation. They are new, and details may still change. The app
moved from the alpha the same month (the URI form, space management, the
credential flow and the writer set all changed: "From the alpha", at the end).
Everything in this app degrades to the public network when spaces aren't
available.

[blog]: https://atproto.com/blog/atproto-spaces-alpha
[spec]: https://github.com/bluesky-social/proposals/tree/main/0016-permissioned-data

## What a space is, and what it isn't

A space is an **authorization and sync boundary**, identified by a triple:
a **space authority** (a DID), a **space type** (an NSID), and a **space key**
(an rkey-shaped string). Each writer keeps their own *space repo* for the space
on their own PDS; an app assembles the space by pulling each writer's repo from
its host. Records are addressed with a fixed `at:space/` prefix in place of a
public URI's `at://`:

```
space:  at:space/{authority}/{spaceType}/{skey}
record: at:space/{authority}/{spaceType}/{skey}/{authorDid}/{collection}/{rkey}
```

No other lengths are valid, both DIDs must be DIDs (never handles), and there
is no `at://` form of a space URI, so the prefix alone tells the two apart.
`src/utils/spaceUri.js` is the only implementation of that rule (and
`backend/lib/spaces.js#parseSpaceUri` its backend twin): parse with it rather
than splitting by hand. `isAtUri` is true for either form, for code that takes
any record's URI.

**A space provides access control, not confidentiality.** It is not end-to-end
encrypted. The PDS storing the data reads it, and so does every application any
member signs in to: that is a deliberate design decision in the spec, because
server-side search, indexing, notification and moderation all need it. Removing
someone from a space closes the door going forward; it cannot retract what their
app already synced.

This matters for copy. The app never calls a space "encrypted" or "private from
your host". The user-facing sentence lives in one place,
`SPACE_COPY.notEncrypted` in `src/constants/spaces.js`, and every surface that
offers a space shows it.

## The two space types

Both are declared as `"type": "space"` lexicons in `lexicons/` (with
`key`, `title` and `collections`), which is also why
`scripts/validate-lexicons.js` validates two shapes.

| Type | Key | What's in it |
| --- | --- | --- |
| `app.ethogram.personal` | `self` | One private space per account (`com.atproto.personalspace.policy`): your trackers, entries and folders, off the firehose, the private parts of your public form rows, and the private parts of your areas (both below) |
| `app.ethogram.group` | TID | A space several people share: a circle (D-84; "private group" in the code, "friends group" in parts of this file) under a person's DID (`com.atproto.memberspace.policy`), or an Atmosphere Group's tracker space under the group's DID (`org.atgrp.policy`, GROUPS.md). Trackers, entries, folders, comments, and a challenge plus its participants. |

`SPACE_COLLECTIONS` in `src/constants/spaces.js` mirrors each declaration's
`collections`. That list is load-bearing: the OAuth `space:` grant defaults to
it, so a collection missing there is a collection the app cannot write into that
space.

## Policies

A space's policy decides who may read it and whose writes it tracks. Every PDS
supports three baseline policies, set through `com.atproto.space.createSpace`
and replaced through `updateSpace` (`constants/spaces.js#POLICY`):

- **`personalspace`** for the personal space: only you, through the apps you
  authorize.
- **`memberspace`** for a friends group: a member list, kept with
  `com.atproto.memberspace.putMembers` / `removeMembers` / `listMembers`
  (authority only). The app makes one with `publishPolicy` and
  `publishMembers` on, so the PDS publishes the policy and one
  `com.atproto.memberspace.member` record per member into the authority's
  repo in the space. That is how a member who isn't the authority sees who is
  in the group (`spaceService.readPublishedMembers`); only the authority's
  copy counts. No `allowedApps`, so any app may read it without a client
  attestation.
- `managedspace` (access decided by an outside app) isn't used.

The authority is always a reader and writer of its own space under every
policy, so it needn't be on its own member list. A person's inbox for group
invites is a memberspace too, with `publicWrite` (GROUPS.md).

A space has no name field. A friends group's name is therefore a **descriptor
record** written into the space: a `folder`, which already means "a named
collection of trackers". For a challenge space the challenge record's own name
wins. `spaceService.loadSpaceLabel` reads whichever exists. (An Atmosphere
Group has a real name, its `org.atgrp.about`.)

## How it's wired

### Writes ride the existing outbox

Threading a `space` argument through every write site would have been about
fifty call sites and fifty chances to get it wrong. Instead a record's
destination is **read off the parent it already names**: a tracker in a space has
a space-form `uri`, and an entry carries `tracker`, a participant carries
`challenge`, a comment carries `subject`. `trackerStore.inferSpace` resolves it,
`enqueuePut` applies it, and the outbox op gained a `space` field that the drain
switches on (`com.atproto.space.*` instead of `com.atproto.repo.*`, with the
same `{ space, repo, collection, rkey, record }`). Offline queueing,
coalescing, retry and the permanent-failure drop are all unchanged.

Two guards fall out of that design:

- `space` is part of the outbox coalescing key, so the same `collection/rkey` in
  the public and permissioned repos can't clobber each other's queued op.
- A record only follows its parent into a space whose type **declares** that
  collection. A chart is kept where its board is, so one on a public board stays
  public, and a private tracker goes only on a board in the space (D-50).

A tracker's destination is fixed at create. Moving one would rewrite its own
at:// URI and every URI pointing at it, so the app doesn't offer it.

Where a person makes a tracker they choose it, only where spaces work and
always beside the not-encrypted sentence: in New tracker's Who can see it
and, on the web since 2027-01-01, in each pick's menu on first run's last
step (your own space only, never Books or Films;
`utils/firstRun.js#whoChoices`). The personal space is made the
first time one is used, over the network (`spaceStore.ensurePersonalSpace`):
New tracker's Create and first run's Finish call it before anything is
written, say so offline, and never write the tracker to the public repo
instead. A pick first run keeps in the space makes its check-in private where that
can be kept (D-50), and joins none where it can't (a public one never asks about a
space tracker, `utils/checkin.js#queueFor`); its past days from another app are written into
the space with it, and its area lists it in the area's private part (Areas).

### Reading your own repo vs. reading the space

Reading **your own** repo in a space needs only the OAuth grant, so it goes
through the ordinary BFF agent (`spaceService.listSpaceRecords`, folded into
`load()` by `trackerStore.mergeSpaceData`). `listRecords` takes the collection
as optional, so a space is read in one listing of everything the account keeps
there, 400 records a page, sorted by the collection each row names; only
collections the space's type declares are taken. Where a page of that fails
(or a row doesn't say its collection) the space is read a collection at a time,
for the rest of the session (the next load asks for everything again when the
backend was never reached), so `failed` still names just what didn't read. A
collection the store holds records of and the listing had none of is asked
about by itself before it is believed.

Reading **another writer's** repo needs a *space credential*: the space host
(the authority's PDS, its `#atproto_pds`) mints one in exchange for a
delegation token from your PDS, bound to a fresh P-256 key the caller holds
(`cnf.kid`, a `did:key`). Every request then carries an HTTP Message Signature
(RFC 9421, `ecdsa-p256-sha256`) over the credential and its audience: the
writer's DID for a repo method, the authority's for `listWriters`. That key
belongs in the confidential client, not the browser, so the whole flow runs in
the backend:

```
getDelegationToken (your PDS, OAuth)
  → authorizeSpaceSync (space host; { space, credentialKey, delegationToken,
                        clientAttestation? } in the body, no auth header)
  → listWriters (space host; Atproto-Space-Credential + signature, audience = authority)
  → listRecords per writer's PDS (same credential, audience = that writer)
```

A space open to all (`publicRead`) gives a credential with no delegation
token, which is how a stranger reads a group's public profile. A space that
lists the apps it lets in asks for a client attestation; the backend learns
that from the error and asks again with one signed by its client key
(audience `<authority>#atproto_pds`).

`backend/lib/spaces.js` implements it, signing with Node's `crypto` (no new
runtime dependency); `backend/scripts/check-spaces.mjs` checks every request
it makes against `@atproto/space`'s own verifier, against fake hosts.
`backend/api/spaces/read.js` exposes it at `POST /spaces/read`
(`{ space, collections[], dids? }`) and returns `{ records, members, partial,
failures }`: one credential and one writer list for every collection asked
for, `dids` naming the repos to read instead (just the authority's, for a
group's profile). The writer set's removals are dropped, the authority is
always read (it is implicitly a writer), and an empty or missing repo is no
failure. `partial` is true when a writer's host didn't answer, and callers must
surface that rather than present a short list as the whole group; `failures`
names whose, for each collection.

It asks at most 28 things at once and 6 of any one host, the DID directory
among them, in pages of 1,000 rows (100 where a host gives no more), and keeps
which host a DID names for ten minutes, never that it couldn't be looked up. A
host has 8 seconds for a collection and the whole read 25, of the 30 the
function has, and one host holds nobody else up. One that leaves all it was sent
unanswered for those 8 seconds isn't asked for the rest of its writers, or only
once more when it had answered before. One that says it is asked too often (429)
is left alone as long as it says and a second at least, then asked by fewer at
once, for 8 seconds at most; after that its writers are unread like any other's.
A `did:web` names its own domain, and one not known yet is asked after the reads
of everybody already found.

A writer's host is whatever their DID document says, so the backend asks only
`https` hosts at public addresses, at the usual port, and follows no redirect
(`backend/lib/hosts.js`); a writer at any other counts as one whose host didn't
answer. Your own host may be at a port of its own.

The read also honours **takedowns**: a live `!takedown` label
(`com.atproto.label.record`) in the authority's own repo in the space hides
the record it names, or every record of the author it names. Labels elsewhere,
or naming something in another space, don't count (proposal: "Label
Records").

Reads use `listRecords`, which carries no MAC. A verified copy would use
`getRepo` or `listRepoOps` with the commit MAC (an HPKE shared secret with the
writer's `#atproto_kem` key), which the app doesn't do yet.

Both reads need a session, so nothing in a space is read signed out. The
public pages a visitor can open (P6.19, `app/nav.js#publicPageOf`) leave out
the `/space/…` form, which shows the sign-in; behind that,
`hooks/useSpaceRecord` answers `'signedout'` at once, `hooks/useChallengeRecord`
says `members` without reading, and a group's notes aren't read.

**There is no relay and no firehose for permissioned data**: the repos are
deliberately non-rebroadcastable. So the Jetstream consumer and the Supabase
AppView cannot index any of this, ever. That is why `/spaces/read` exists, and
also why the private group leaderboard works *today* while the public one still
waits on the consumer.

### The SDK, and why the backend doesn't upgrade

The backend pins `@atproto/api@^0.18.0`, which predates Spaces, so
`agent.com.atproto.space.*` doesn't exist. Rather than move the production auth
path onto the spaces snapshot (still only on npm's `alpha` tag), `proxy.js`
routes `com.atproto.space.*` and `com.atproto.memberspace.*` (and the other
two policy namespaces) through the OAuth session's own `fetchHandler`, which
already applies the DPoP-bound access token and resolves the PDS. Adding a
method means adding it to the agent shim in `oauth-client-backend.js`; the
backend needs no change. `@atproto/space` is a dev dependency of the backend's
checks only.

## Turning it on

Two gates, both of which must pass before any space UI appears.

**1. The backend must request the `space:` OAuth grant.** Set `ENABLE_SPACES=true`
on the backend. It is off by default on purpose: the base scope
(`backend/lib/scopes.js`) does not cover permissioned data, and an
authorization server that doesn't understand the
`space:` scope syntax can reject the whole authorize request, which would take
sign-in down for every user, to buy nothing on a PDS that doesn't serve spaces
anyway. The grants requested are:

```
space:app.ethogram.personal?manage=create&manage=update&manage=delete
space:app.ethogram.group?authority=*&manage=create&manage=update&manage=delete
```

`authority` defaults to `self` (your own DID), so the personal grant covers
only your own space; `authority=*` on the group scope is what lets you into a
group anchored on someone else's DID, a person's or an Atmosphere Group's.
Leaving out `action` grants read, create, update and delete on the collections
each declaration lists, and `read` is what lets the app ask your PDS for a
delegation token. `manage=` is what lets the app create, update and delete
spaces (`com.atproto.space.createSpace` and the rest; `manage=update` also
covers a memberspace's member list). Existing sessions keep the scope they
were granted, so flipping the flag requires signing out and back in.
`ENABLE_GROUPS` adds the group scopes (GROUPS.md).

Hosts now look the two space declarations up when a sign-in asks for them, and
refuse it whole when they can't ("invalid_scope: Unable to retrieve space
declarations"; pds.atpota.to and bsky.social both did on 2026-12-27, for the
old names too). So before the flag goes on, both must be published where a host
finds them: a `_lexicon.ethogram.app` TXT record (`did=<the publishing
account's DID>`, there since 2026-12-27, with `_lexicon.dashboard.ethogram.app`
for the chart lexicon) and, in that account's repo, a
`com.atproto.lexicon.schema` record for each of `app.ethogram.personal` and
`app.ethogram.group`, with the NSID as its key. `scripts/publish-lexicons.mjs`
writes those and every other lexicon: run it with no flag to see what would
change, and with `--publish` and the account's app password in
`ETHO_GRAM_PASSWORD` to write. They were published on 2026-12-27, to
`did:plc:t6nrcpfchakxdkz7zzeahgkd`. A change to `lexicons/` is published from
`main` by `.github/workflows/lexicons.yml` (`docs/SETUP.md` §7).

After turning the flag on, start a sign-in at a real host (pds.atpota.to and
bsky.social) before telling anyone: a host that refuses the words says so at
once, with `invalid_scope`.

**2. The account's PDS must serve Spaces.** `spaceService.probeSupport` calls
`listSpaces` once and caches the answer in `localStorage` for that account. Only an answer that
says the method is unknown is a no: an XRPC `MethodNotImplemented` (501) or
`XRPCNotSupported` (404: the reference PDS passes on what it doesn't serve to
its AppView), or words to that effect. Anything else (a bare 404, a page, a
5xx, a refusal) says nothing: what was known stays, and it is asked again next
time. Many hosts
don't serve spaces yet. Settings → Private spaces (`/settings/spaces`) says which gate failed and
offers Check again, except for gate 1, where only signing out and back in once
the backend has it on will help.

## Private fields (P8.3, D-26)

A tracker in a space is private as a whole. A public form can also keep some
of its columns private: a ride's heart rate beside its public distance. The
rules are `src/utils/fieldPrivacy.js` (pure, frozen with `units.js`,
`figures.js` and `trackerMetrics.js`, asserted by
`scripts/check-private-fields.mjs`); the store only routes.

### A column's visibility

A form (dataset) column's `#field` may carry `visibility`: `public`,
`unlisted` or `private` (knownValues, no default). Absent means public, the
opposite of a stored tracker, whose absent visibility reads off your profile. Only
form columns take it: a number or time tracker has one figure, which the
tracker's own visibility covers, and the challenge's and game's copies of
`#field` never carry it. A workout (D-28, P8.5: a form with `entryMode:
workout`) is a form here too: each of its columns takes it the same way,
and starts public like any column, but for heart rate, which has no default
and is picked where the workout is made (D-35). The words are the
tracker's (`FIELD_VISIBILITY_WORDS`): Public, Off your profile, A private
space.

- **Never more visible than its tracker** (`fieldVisibility`, the only copy of
  the rule). On an unlisted tracker a public column reads off your profile; on
  a tracker in a space every column is private already, so the control isn't
  offered (`visibilityChoicesFor` returns `[]`).
- **Off your profile** keeps the value in the public entry and out of this
  app's broadcast surfaces: the Friends feeds and their cards, public profiles
  and their tiles, Bluesky posts and OG cards. It hides nothing from anyone
  who reads the record, and the settings say so (`FIELD_PRIVACY_NOTES.unlisted`).
- **A private space** keeps the value out of every public record. It is
  offered only where spaces work (the space store's `supported`, as New
  tracker's Who can see it decides), and its card ends with
  `SPACE_COPY.notEncrypted`. The column's name, unit, goal and metrics stay in
  the public tracker record (`FIELD_PRIVACY_NOTES.private`); private
  definitions could come later.
- **The backstop.** `cleanFieldPrivacy(substrate, record, { inSpace })` runs
  on every create and update and only ever deletes keys: a `public` or unknown
  value (absent means public), any visibility on a tracker in a space, and any
  on another substrate's columns.

### The part

A row with private values is two records with the same rkey:

```
at://{did}/app.ethogram.entry/{rkey}
    the public entry: the public and off-your-profile values
at:space/{did}/app.ethogram.personal/self/{did}/app.ethogram.entryPart/{rkey}
    its private part: the private values
```

The part (`lexicons/app.ethogram.entryPart.json`, `PART_COLLECTION`,
`TRACKER_COLLECTIONS.entryPart`) is `{ entry, tracker, fields, createdAt,
updatedAt? }`: `entry` is the public entry's at:// URI, `tracker` the public
tracker's, and `fields` the private values as the entry's `#fieldValue`
items (at most 32). It lives only in the owner's personal space
(`app.ethogram.personal`, skey `self`). `SPACE_COLLECTIONS[personal]`
and the personal declaration's `collections` end with it; the group
declaration doesn't name it, so a part can't follow anything into a group
space (`scripts/validate-lexicons.js` asserts both lists item for item).

**The leak rule holds one way.** A private record may name a public one,
never the reverse: the part names its entry and its tracker, and the entry
never names its part (no URI, no flag, no count of private values).
`partFor` refuses to build a part that would name a space record, and
`isPartRow` ignores one that does, one kept outside a personal space, or one
whose rkey isn't its entry's.

**A workout's private route** (D-28, P8.6) is in the part too.
A workout whose routes go to A private space (the dataset's `routes: {
visibility: 'private' }`) keeps each imported row's route only in its
part, as `route` (`app.ethogram.entry#route`: `{ polyline }`, the
simplified line, whole and untrimmed; never the full track), after
`fields`. A part holding only a route writes `fields: []` (`fields` stays
required). The entry carries no route at all, and nothing in it says the
part has one. The key order is `{ $type, entry, tracker, fields, route?,
createdAt, updatedAt? }` (`partFor(…, { route, prior })`: leaving `route`
out keeps the prior part's, `route: null` drops it). A public route is the
other way: in the entry, trimmed, and never in a part.

### Writes

`addRow`, `editRow` and `deleteRow` write every form row (the log sheet,
History's edit, the check-in's workout card, Log the same again), and each
splits the row by its columns' visibility at write time (`splitRow`): the
entry gets the public and off-your-profile values, the part the private ones.
A row with no private value writes no part, and a form with no private column
writes exactly what it always did.

- **Both ride the outbox, each keyed to its own repo, in one transaction.**
  The entry's op is `did::app.ethogram.entry::rkey`; the part's is
  `did::<personal space>::app.ethogram.entryPart::rkey`, so the two
  coalesce apart and the drain sends the part through `com.atproto.space.*`.
  Every writer of a row queues the entry's op and its part's op together
  (`trackerStore#enqueueBatch`: one IndexedDB transaction): `addRow`,
  `editRow`, `deleteRow`, an Undo or revert (`restoreEntry`),
  `importWorkouts`, and `deleteTracker` for its entries and their parts. A
  pass reads all of one write or none of it. An enqueue's read of what is
  queued, the write it stamps from that read, a pass's snapshot of the
  outbox and a refusal's decision (below) each run whole under one lock per
  tab (`underOutboxLock`), so no pass takes an op between the read and the
  write.
  `privatePartSpace()` (exported from `trackerStore.js`) is where a part
  goes: this account's personal space, or null where spaces don't work on
  this device or the space hasn't been made. The store never makes it: a
  Save in a tracker's settings or New tracker that makes a column private
  calls `ensurePersonalSpace` first (NET; offline it says so and writes
  nothing).
- **Backstops at enqueue.** A part bound anywhere but the personal space is
  refused, and so is a public entry carrying a private column's value its
  stored entry didn't already hold ("A change that would have made private
  space data public wasn’t saved."). The flush drops a queued part bound
  anywhere else without sending it. A host that answers a space write with
  a 501 (or `MethodNotImplemented`, or a 404 named `XRPCNotSupported`) is
  permanent too: no retry changes it, so the op is dropped like a refused
  write rather than sent for ever. An answer that isn't the host's word (a
  404, 403, 401 or any other 4xx with no error name of its own that isn't
  about the request itself, `trackerStore.js#isUnclear`) refuses nothing: the op waits, the parts that
  follow it with it, and the rest goes on.
  The form-row writers (`addRow`, `editRow`, `setEntryVisibility`,
  `restoreEntry`) ask the backstop before they change anything on the
  device: a refused write leaves the store's row and the snapshot as they
  were, so a retry is measured against what is actually stored, and a
  refused Undo or revert puts back the row as last stored instead.
- **The part is sent after its entry, always.** It is queued after it (its
  op's `ts` is later), and the drain enforces the order itself whatever
  queued the ops (`trackerStore#drainOrder`): a part op (put or delete)
  goes after every queued op on its public entry (the same rkey) and, for a
  put, on the tracker it names, however old the part's op is (an edit or a
  visibility flip that re-queues the entry leaves the part's op as it was).
  The drain stops at a retried failure, so a part is never sent while its
  entry's write is unsent.
- **Which writes an entry op stands for: `since`.** Each entry (and
  folder) op carries the stamp of the oldest write it stands for that no
  pass has sent: its own, or, when it replaces a queued op under its key
  that no pass in this tab has taken, the one that op carried (the outbox
  coalesces, last write wins). A new stamp is later than every one found
  waiting, whatever the device's clock says. It is stored with the op. An op replacing
  one that may have been sent starts its own: one in a pass's snapshot
  (`_sent`: the pass sends what it read, even when an edit replaces it
  meanwhile), one whose request has left (`_tried`, kept when the pass
  stops at a retried failure, since a 5xx, a timeout or a lost answer may
  have landed; the ops after it, never sent, are taken off `_sent`), or one
  this page didn't queue (`_queuedHere`: an op from before a relaunch or a
  sign-out, or another tab's, whose sending this page can't know).
- **A part op's versions.** Each part op carries `versions`, oldest
  first, each `{ tag, type, record }`: what the part was to be beside each
  write it rode with, its own type and record the newest. A version's tag
  is the `since` of the entry op queued with it in the same transaction,
  never one inherited from the part op it replaces, whose versions it
  keeps. Tag 0 rides with nothing that can be refused: a part written
  alone, or the part the host had when the op was first queued (the
  writer's `base`, the part the store held; none for a new row). The list
  keeps only what a refusal can still need: from the newest version tagged
  0 or riding with a write this tab saw land, then the newest per write,
  none of a write this tab saw refused (`pruneVersions`).
- **A refused write never takes a private value with it.** When the
  server turns an entry's put or delete down for good (a 4xx in the host's
  own words) and the
  drain drops it, the host keeps the entry as it was, unless an earlier
  attempt of that op landed (one that may have landed, below: an attempt
  whose answer never came, or a send from before this page queued it). Its live part op is
  read from the outbox (not the pass's snapshot) and decided
  (`trackerStore#partDecision`):
  - the versions tagged at or after the refused op's `since` rode with
    refused writes and go, and so do those of a write this tab saw refused
    while a newer one was queued (`_refusedSince`);
  - unless the refused op may have landed (`mayHaveLanded`): one this
    page didn't queue (`_queuedHere`, above), or one whose request got no
    answer (`_ambiguous`: a retried failure, sent again and now refused).
    An earlier attempt of it may be on the host, so the versions tagged
    with its own `since` stay, counted as unsure (merged, below), only
    later ones go, and its write is never counted as one seen refused;
  - of what is left, the newest version tagged 0 or riding with a write
    this tab saw land is what the part should be beside the host's entry.
    A version after it rode with a write whose answer never came (a
    retried failure, or any write from before a relaunch or a sign-out:
    this tab knows nothing of it): it may have landed or not, so the part
    sent keeps every value either way, the known version's fields with
    each later put's over them (`mergePart`; an area's members the same),
    a later delete skipped. That can leave a stale value in the part,
    never lose one;
  - the op is put back as that one version (tagged 0), deleted when
    nothing is left to send or what is left is the part the host already
    has, and left as it is when nothing changed; a rewritten op is sent in
    the same pass when the pass holds it, else on the next;
  - while a newer write of that entry is queued (an edit made while the
    refused put was in flight), the pass neither sends nor changes its
    part ops: the next pass sends them after that write, whose landing or
    refusal decides them;
  - the decision is written before the refused op is deleted, with
    nothing returning between: a sign-out or a closed tab part-way leaves
    the refused op queued, so it is sent again, refused again and decided
    again, which changes nothing already decided;
  - until a whole read, nothing is written from parts that may no longer
    be the host's: the refusal clears `partsAt` (`folderPartsAt` for a
    folder), so a row that doesn't carry its part can't move a private
    value and an area whose part isn't held can't write one (Why an edit
    can wait, below; the gate under Areas). A decision that rewrites the
    part op to a put holds that record as the store's part (a row's
    joined into the row: `holdSentPart`), so an Undo or a later edit
    starts from what was sent; one that drops or rewrites the op marks the rkey
    (`_partsDecidedAway`), so an edit that leaves the part as the store
    holds it still queues it, until a load reads the parts. One that drops
    a row's part op takes the part this device held for it (the refused
    write's, which may lack a value that write moved into its entry) out of
    the parts list (`unholdDroppedPart`): the row painted until the reload
    keeps it joined, so an edit made before the reload sends the two
    together, but the reload joins the host's entry with the parts it
    reads, or, while they can't be read, with none, so nothing puts the
    dropped part over the host's. A load whose reads came back before the
    decision leaves it out too (`_partsDropped`, until a part op of that
    rkey is queued or the parts are read whole). An area's part stays held:
    its page reads only that copy.

  The reload then shows the row as the host has it. A refused edit's new
  private value is not put beside the old entry when this page queued
  that edit and its first answer was the refusal; when it may have landed
  (`mayHaveLanded`), the value is merged into the part sent (the merged
  part below, an accepted cost). A refused delete never takes the part
  from the entry still there. The accepted costs: a stale
  part (a value moved public or cleared by a write whose answer never
  came, kept in the part too); a merged one, column by column (a value
  from a write that may not have landed can stand in the part beside the
  host's entry); an orphan (a part whose entry never landed); and no hard
  cap on a part op's `versions` (one more for each round whose answer
  never came: a write sent with no answer, then an edit over it; and one
  more for each relaunch or sign-in followed by an edit while the part op
  is still queued, since the op that edit replaces wasn't queued by this
  page). Three things can still lose a value: a second tab on the same
  outbox whose pass took an op this page queued, whenever that pass ran
  (its sends aren't in this page's `_sent`, `_tried` or `_ambiguous`, nor
  under this page's lock, so this page reads that op as never sent: an
  edit here over it carries its `since`, and its refusal here takes the
  versions that rode with it); the part's own write refused for good (a
  4xx on the space write, dropped as any 4xx is, and a put said by the
  dropped-write toast); and an outbox the browser evicts (IndexedDB
  cleared, storage pressure), which loses every write not yet sent,
  private or not.
- **Imports split the same way** (`trackerStore#importWorkouts`, P8.6):
  each workout read from a GPX or FIT file is a form row with its own
  deterministic rkey, split by `splitRow(tracker, fields, { route,
  partWritable })`, which places a route in exactly one place: the entry
  (`entryRoute`, Public and trimmed), the part (`partRoute`, private and
  the part writable) or nowhere (`routeDropped`). Re-importing a workout
  rewrites the same part, and a route already saved stays where it is
  whatever the setting says now (in the entry, or in the part, put again
  with it; never deleted); a held row whose part hasn't been read this
  session gets no route and no part write. An import deletes only a part
  the store holds (one its rewrite no longer needs), never one blind: a
  part that may be on the host unread (a row not held here, the parts not
  read this session) is left where it is, an orphan kept and ignored,
  which joins the row again once it is read. An edit by hand never adds,
  moves or re-trims a route.
- **Edits re-split by the current visibility** (`resplitRow`): the part is
  put when its values change and deleted when the edit leaves none (a part
  holding a route is never deleted by an edit: when its last value goes
  public, the part is put with `fields: []`, its route kept). A column
  whose visibility changes applies to rows written from then on; a row
  already written keeps its values where they are until it is edited.
- **Why an edit can wait.** `state.partsAt` is when this session last read
  the personal space's parts whole (ms), or null. It is never restored from
  the snapshot, and a public entry write refused for good clears it until
  the next whole read. An edit moves a private value only when the part is
  writable: the personal space is known here, and either the row carries its
  part or the parts were read whole this session. Otherwise (a cold start
  before that read, or spaces off) `resplitRow(…, { writable: false })` keeps
  every private value, and every key the part holds, exactly where it was,
  and the private inputs are locked with their reason
  (`privateInputLocks`). Without the wait, an edit made from the snapshot
  could write a part over one it hadn't read, or leave one it didn't know of.

### Reads and the owner's join

The owner's `load()` reads the parts with the rest of the space data:
`spaceService.loadSpaceBundle` reads `entryPart` only from a space whose type
declares it (the personal space), and `trackerStore.mergeSpaceData` gathers
them into `state.entryParts` (rows `{ uri, cid, rkey, space, value }`), as a
list of their own and never through `loadSpaceEntriesByTracker` (a part's
`tracker` names a public tracker, so grouping parts by it would replace that
tracker's public rows). After
the outbox overlay, which rebuilds a queued row from its public record alone,
`joinEntryParts` joins each part to its entry by tracker and rkey, so the
owner's screens, metrics, goals, exports and History read whole rows. A
joined row keeps the merged values in `value.fields` and carries `part` (the
part's row plus `entryFields`, the entry's own fields as stored); a row
without one has no `part` key. Every write that re-puts a row, and every
broadcast surface, starts from `publicValueOf(row)` or `unjoinRow(row)`,
never from `row.value`.

- A part whose entry is gone joins nothing, and is never deleted for it:
  it stays in the personal space and in `state.entryParts`, read by
  nothing (the owner's rule is never to lose a private value; an orphaned
  part is private and harmless, and its entry may still come: another
  device's Undo, or an entry write on its way). Deleting its tracker
  removes it. A failed part read keeps the parts
  the store held, never marks the load partial and never stamps `partsAt`.
- A part read never counts toward a space's fail streak (`SPACE_FAIL_LIMIT`):
  a part read that keeps failing (a declaration not yet republished, a grant
  from before the collection) can't turn a one-off failure of the space's
  trackers into an accepted absence, so that tracker is held and `loadedAt`
  doesn't move.
- A whole load (every tracker read, and the parts read this session) leaves
  the parts whose tracker is gone (one deleted on a device where the
  personal space couldn't be reached) out of the store, and deletes those that
  a whole load begun and ended before it found so too: the parts are read
  after the trackers, and another device may make a tracker and a row in
  between (`trackerStore#stillGone`). A
  tracker the host still lists counts as present, even while its delete is
  queued here (that delete may yet be refused). A
  partial load, or one whose part read failed, deletes none: a tracker not
  read is never a tracker gone.
- What the owner's goals may assume is `getPartsState()` (`{ read,
  reachable }`, a stable frozen object, and `usePartsState()`): a goal over a
  private column, a project step linked to one, and a tracker's Export and
  Your data wait while the parts may still be read, and say what they leave
  out where they can't be (`utils/project.js#goalPartsHold`).
- `entryParts` and the joined rows are in the snapshot on the owner's device
  only; `partsAt` is not.

### Deletes

Deleting a row deletes its part only when the store holds it (joined into
the row, or in `state.entryParts`), and remembers it with the row, so Undo
puts both back as they were stored. A part the store doesn't hold is never
deleted blind, since Undo could put back only a part this device has seen:
where spaces don't work here, before the parts are read whole this
session, or for a part made on another device since, the part stays where
it is, so an Undo (or a check-in's revert) finds it joined again. With no
Undo it is an orphan (above), kept and read by nothing. Deleting a tracker
deletes every part naming it, orphans included, and while the parts aren't
read whole this session, a blind delete for each of its other rows.

### Where spaces stop working

On another device, a host without spaces, or with `ENABLE_SPACES` off,
`privatePartSpace()` is null. A private column's input in the log sheet,
History's edit and the workout card is then read only and still focusable,
with "Kept in your private space, which isn’t available here." under it
(`PRIVATE_LOCK_WORDS.unavailable`; an edit before the parts are read reads
`.loading`, "…, which hasn’t loaded yet."), and the required check skips it.
Its value is never written to the public entry: a new row logs the other
columns, and a private value that reaches `addRow` anyway is left out with a
toast naming the column ("Heart rate wasn’t saved: it’s kept in your private
space, which isn’t available here."). In settings the column keeps A private
space, marked unavailable here, so it never quietly reads public. A metric
reading a private column says so on the tracker's page, with no figure, in
the same words, and its line under the row in Trackers is left out
(`privatePartsHold`: never a "nothing this week" over values it can't read,
and never a wait that can't end).

A workout's private routes follow the same rule (P8.6): where the part
can't be written, an import saves **no route anywhere**, never a public one
(`splitRow`'s `routeDropped: 'unavailable'`, `trackerStore#routeWriteState`
`'unavailable'`), and says so where the route would have been saved: the
import sheet, and settings' Routes, which keeps A private space marked
unavailable with "Private spaces aren’t available here, so no route is
saved on this device." Before the space has answered, the import waits
("Waiting for your private space.") and writes nothing. The page draws no
route it can't read (`routeHold`; a skeleton while the parts load, only for
a tracker with an imported row).

### What others and the AppView see

Only the entry. Someone else opening the tracker reads its public and
off-your-profile columns (`viewerRows`, which also drops a private column's
old value from a row written before the column went private), and sees a
metric's tile only when it reads no private input (`metricShownToOthers`). A
broadcast surface prints only the columns whose own visibility is public,
from the public value (`broadcastFields`, `broadcastValue`, `broadcastRows`;
`fieldOnBroadcast`, `metricOnBroadcast`, `goalOnBroadcast`). A metric or a
total is as private as its most private input (`metricVisibility`,
`rollupVisibility`): it can't be hidden on its own while its inputs are
public, since anyone can work it out. A challenge can't count a private
column or a total over one (`challengeCountProblem`): such a tracker isn't
offered to count, and one already counting stops, saying why. The consumer,
SQL and AppView are unchanged: a part is never on the firehose. A private
route is never drawn for anyone but the owner (`broadcastRoute` and
`viewerRoute` read only the public entry), so it never reaches a feed card,
Activity, a post, an OG card's URL or the AppView's `route` column
(`sql/026_routes.sql`, a public route's polyline only).

### Exports and MCP

- **Exports.** Your data's JSON holds each entry as its public record and the
  parts beside them in `entryParts`; a tracker's JSON lists its parts in
  `parts` by rkey; a tracker's CSV has every column (the joined rows). A
  workout's public routes are in its entries and its private ones in their
  parts; a CSV carries no route. A workout with private routes and imported
  rows holds Export JSON until the parts are read ("Export JSON waits for its
  routes: …"), and where they can't be read here the note says the file is
  without them; the CSV never waits on a route.
- **MCP** (`mcp/`) reads and writes only the public repo. `list_trackers`
  marks a private column (`visibility: private`, `loggable: false`; an
  off-your-profile one `visibility: unlisted`, logged as usual), `log_row`
  refuses a value for a private column with an error and writes nothing, and
  `get_entries` returns only what the public entry holds, naming a dataset's
  private columns in `privateFields`; a workout row's public route is its
  `route` (the stored polyline), and a route kept in the part never is. Settings' Agent access instructions say
  the same: leave a private column out.

### Access control, not encryption

A private column is exactly as private as a space and no more: the PDS and
every app the owner signs in to read the part in the clear. Every surface
offering A private space for a column shows `SPACE_COPY.notEncrypted`.

### Deploy

- Publish the personal declaration with `app.ethogram.entryPart` in its
  `collections` before any part is written.
- A session whose authorization snapshotted the old collection list may need
  a fresh sign-in (sign out and back in).
- `backend/lib/config.js` needs no change: its `space:` grants name the space
  types, not collections.

What P8.3 leaves for later is under "What's deferred": photos on private
entries. A workout's private route (P8.6) is the part's `route`, above.

## Areas (P8.4, D-27)

An area is a public `app.ethogram.folder` with a page of its own: the
UI says Area, the record and the code keep `folder`, and its `members` are
its trackers and challenges in order. A public folder can never name a
record kept in a space (the leak rule), so an area that holds trackers from
your personal space keeps them in its **private part** there. A tracker in a
group's space is never in an area, since neither record may name it, and a
group's descriptor folder (its name, written into its space) is never an
area.

### The part

```
at:space/{did}/app.ethogram.personal/self/{did}/app.ethogram.folderPart/{rkey}
```

The part (`lexicons/app.ethogram.folderPart.json`,
`TRACKER_COLLECTIONS.folderPart`) is `{ folder, members, createdAt,
updatedAt? }`: `folder` the public folder's at:// URI, and `members` the
area's **whole** ordered member list (at most 1000, as the folder's), public
and personal-space URIs together, since a private record may name a public
one. Its rkey is the folder's (key `any`, as `entryPart`'s, though a
folder's key is `tid`: an owner question, plan.md's Known gaps). It lives only
in the owner's personal space: `SPACE_COLLECTIONS[personal]` and the
personal declaration's `collections` end with it, after `entryPart`, and the
group declaration doesn't list it (`validate-lexicons.js` checks the shape,
both declarations, and that the folder lexicon has no field naming a part).
**The folder never names its part.** `utils/areas.js#isFolderPartRow`
ignores a part kept outside its folder owner's personal space, under another
rkey, or naming anything but a public folder. The folder lexicon's schema is
unchanged; its description gained two sentences (the app calls a folder an
area; a public folder never lists a record kept in a space, and an area's
private part names its folder, never the reverse), also an owner question.

### The join

`utils/areas.js#joinedOrder` and `areaMembers`: the part's order comes
first, a public URI in it counting only while the folder still lists it (so
a public member removed on a device that couldn't read the part stays
removed) and a personal-space URI while it is listed at all; then the
folder's other members, in the folder's order. With no part, the folder's
order. Never a URI in any other space. A tracker that is gone leaves the
order; a personal-space tracker the store doesn't hold keeps its slot,
unseen, until this session has read the personal space's trackers whole (a
failed read is never read as gone). A personal-space URI that an old public
folder lists (one written before the leak rule) is read as the part's: where
the part can be written (the gate's `'ready'`), a rename or any other edit
of that area moves it into the part and writes the folder without it.
Elsewhere an edit that would drop it is refused whole and said
(`areas.js#privateUnsavedWords`: "Resting pulse wasn’t saved in the area:
it’s kept in your private space, which hasn’t loaded yet."), so nothing is
lost.

**A reorder made where the part couldn't be read is lost where it can be.**
There, an edit writes only the folder (below), so only the public members'
order changes on the host; the copy this device holds follows it, but where
the part is read, its own order wins.

### Writes

- **One split.** Every write of an area's members goes through
  `trackerStore#setAreaMembers`' split (`createFolder`, `createArea`,
  `seedArea`, `updateFolder` with `members`, `toggleFolderMember`, a
  tracker's settings and New tracker choosing its areas, `deleteTracker`,
  and first run). `utils/areas.js#splitMembers` cuts the order by
  `privatePartSpace()`, the store's `canReference` for this record: the
  folder gets the public subsequence; when any member is kept in the
  personal space, the part gets the whole order, its own outbox op keyed
  `did::<personal space>::app.ethogram.folderPart::rkey`. A folder with
  no private member is written exactly as a folder always was, and no part
  is made.
- **The part is deleted when no private member is left**, and only a part
  the store holds: an edit never deletes a part this session didn't read.
- **The gate** (`areaGateFor`, `areas.js#areaPartGate`). A part may be
  written once it is held, or this device deleted it this session with its
  last private member (so an Undo then isn't refused), or the personal
  space's parts were read whole this session (`'ready'`). Before that, while the personal space exists
  (`'loading'`: a part written from what this device knows could clobber
  another device's), and where there is no part space (`'unavailable'`), an
  edit writes only the folder and leaves the part as it is, and a private
  tracker added then is left out with a toast ("Resting pulse wasn’t saved
  in the area: it’s kept in your private space, which hasn’t loaded yet.").
  The page's Add offers personal-space trackers only while the gate is
  `'ready'`. A new area (`createFolder`, `createArea`) never waits: a new
  rkey has no part anywhere.
- **Backstops at enqueue.** A public folder naming a space URI, and a part
  that isn't its own folder's, in the personal space, naming nothing kept
  anywhere else, are refused before anything changes ("A change that would
  have made private space data public wasn’t saved."), and the drain drops
  either if one is ever queued.
- **The folder and its part in one transaction.** `createFolder`,
  `writeArea` (every members write: `setAreaMembers`, `updateFolder`,
  `toggleFolderMember`, `createArea`, `seedArea`), `deleteFolder` and
  `restoreArea` queue the folder's op and the part's together
  (`enqueueBatch`), the part's versions tagged with the folder op's `since`
  as a row's are with its entry's (under Private fields). A part written
  with no folder write (the public members unchanged: a private one added,
  moved or removed) rides alone, tagged 0.
- **The part is sent after its folder, always** (`trackerStore#drainOrder`):
  a part op goes after every queued op on its folder (the same rkey),
  whatever their stamps, and never while the folder's write keeps failing.
  A folder write refused for good (a 4xx) decides its live part op as an
  entry's does (`partDecision`, under Private fields): the versions riding
  with refused writes go (never those riding with a folder op that may
  have landed, one this page didn't queue or whose request got no answer:
  those count as unsure), the newest one tagged 0 (the host's part, or one
  written alone) or riding with a write this tab saw land is sent, with
  the members of any later put whose write's answer never came added
  after its own (never one dropped), nothing is decided while a newer
  write of the folder is queued, and the decision is written before the
  refused op leaves the outbox. The refusal clears `folderPartsAt`, so
  until a whole read an area whose part isn't held is back at the gate's
  `'loading'`. The reload shows the area as the host has
  it, at worst with a stale member in its part; what can still lose a
  member is the same as for a row (a second tab whose pass took a folder
  op this page queued, the part's own write refused for good, an evicted
  outbox).

### Reads

`spaceService.loadSpaceBundle` reads `folderPart` only from a space whose
type declares it (the personal space), beside `entryPart` and never through
the folder reader (a part is not a folder), and `trackerStore.mergeSpaceData`
gathers the rows into `state.folderParts` (`{ uri, cid, rkey, space, value }`)
and stamps `state.folderPartsAt` on a whole read. A failed part read keeps
the parts held, never read as none. Where spaces work and there is no
personal space, no part can exist, so the parts read whole as none.
`folderParts` is in the snapshot on the owner's device only;
`folderPartsAt` is not. The parts are never joined into `folders`:
`areaMembersOf(folder)` joins an area's two records when a screen asks.

**Before the parts are read**, a private tracker an area holds isn't drawn
yet. The words go by what the personal space's trackers are, not by the
gate: while the personal space can be reached and its trackers weren't read
whole this session (`getAreaPartsState`: `reachable && !privateRead`), the
area page says, under its members, how many it set aside ("1 private
tracker hasn’t loaded yet."), and Trackers grouped by area says the same
under an area that holds nothing else (where "Nothing in it yet." would
go). The line is counted (`areas.js#areaPrivateWords`), so the head's count
and the line add up to what the area holds. An edit before the parts are
read (the gate's `'loading'`) leaves the part alone.

### Deletes and the sweep

Deleting an area deletes its part only where the gate is `'ready'`: the
part held, else, once the parts were read whole this session, a blind
delete (a part that isn't there is no failure). Before the parts are read
(`'loading'`) no part delete is queued, since Undo couldn't put back a part
this device hasn't seen; this session's sweep keeps that part (the area
was deleted here, `_areasDeletedHere`), so the area its Undo brings back
joins it again, and a whole load in a later session, or on another device,
sweeps it (below) once its folder is gone. Where spaces don't work (`'unavailable'`) only the
copy this device holds is dropped, and Undo puts it back here, never
queued. Undo (`restoreArea`) puts the folder back under the key its delete
was queued with, and re-puts a held part, under its delete's key, where the
personal space can be written. Deleting a tracker kept in the personal
space takes it out of every area whose part lists it (`areasContaining`),
and deleting a challenge, or leaving someone else's, takes it out of every
area that holds it (`trackerStore#dropFromAreas`). A part whose folder is
gone (a folder deleted on another device: `areas.js#partsOfGoneFolders`) is
left out of the store by a whole load, and deleted by the next one that finds
it so, as a row's part is (Private fields, "Reads and the owner's join"),
once a session. A folder the
host still lists counts as present, even while its delete is queued here
(that delete may yet be refused), and the part of an area deleted in this
session with no part delete queued is left out of this session's sweep. A known gap: an
area deleted where its part isn't read yet keeps the part, and another
device's whole load meanwhile may sweep it, so an Undo after that brings
the area back with its public members only (its private trackers would
need adding again; the trackers themselves are untouched).

### Where spaces stop working

On another device, a host without spaces, or with `ENABLE_SPACES` off,
`privatePartSpace()` is null and no space tracker is loaded, so none is
offered to an area, and a personal-space tracker's settings say "Your
private space isn’t available here, so this tracker can’t join an area."
The store **keeps the parts it already held**, so an area there shows its
public members and one counted line, "1 private tracker isn’t available
here." (`areas.js#areaPrivateWords`; on Trackers grouped by area, under an
area that holds nothing else). Edits there write only the folder and never
the part on the host, but the part copy this device holds follows the
edit's order (never queued, its stamps kept), so a move shows here. A load
that reads the part replaces the copy, and there the part's order wins; the
part's next writer, where it can be read, reconciles by the join rule.

### What others and the AppView see

Only the folder. Someone else's folder permalink opens their profile (no
page for others' areas yet), and signed out a folder's address is the
sign-in (D-22). The consumer, SQL, AppView and MCP server are unchanged: a
part is never on the firehose. XP counts folders, never a part. Your data's
JSON holds the folders as their public records and the parts beside them in
`folderParts`.

### Access control, not encryption

An area's private trackers are exactly as private as a space and no more:
the PDS and every app the owner signs in to read the part in the clear. The
area page names them once under its members ("Resting pulse is kept in your
private space. The area’s name is in the public record.") and follows the
line with `SPACE_COPY.notEncrypted`. The area's name and description stay
in the public record.

### Deploy

- Republish the personal declaration with `app.ethogram.folderPart` in
  its `collections` before an area can hold private trackers. Until then a
  part write is refused (the store drops it, says a change wasn't saved and
  reloads) and its read fails (the parts held stay, never read as none).
- `backend/lib/config.js` needs no change: its `space:` grants name the
  space types, not collections.

## Check-ins, boards, the clock and settings (D-50)

Six more collections are declared in the personal space, and only there:
`checkins`, `checkin`, `timer`, `dashboard`, `dashboard.widget` (the same record
types the public repo holds) and `privateSettings`, which exists nowhere else.

| What | Where it goes | The public record |
| --- | --- | --- |
| A private check-in and its occurrences | `checkins/self` and `checkin/<id>-<day>-<n>` | none; a check-in made private leaves the public `checkins`, and its days already done stay public |
| The times set for every check-in | `privateSettings/self#checkinTimes` | never had them (D-1) |
| Theme, the time format, haptics, the Bluesky app things open in (D-72), what new trackers start as, who can like and reply, Post to Bluesky as you log | `privateSettings/self` | the fields go, and `inPrivateSpace: true` stands in their place |
| The clock of a tracker in the personal space | `timer/self` | none |
| A board, with its charts | `dashboard/<tid>`, `dashboard.widget/<tid>` | none; a public board moves whole when a private tracker is put on it |

**When.** Every write asks `spaceStore.personalKeeps(…collections)`
(`trackerStore#privateHome`): spaces work, and this sign-in's scope names the
collection (`/oauth/session`'s `grants.scope`, `privateSettings.js#spaceGrantCovers`).
A host writes a type's declared collections into the grant when it issues a token
and at every refresh, reading the published declaration, which it may hold for a
day. So after the lexicons are published each account gains this by itself, and
until then a check-in, a board and the settings stay as they were. The screens ask
the same through `hooks/usePersonalKeeps.js`. The personal space is made, without a
word, when there are settings or times to keep.

**One record read as one.** The store holds both and joins them:
`utils/privateSettings.js#joinSettings` (`state.settings`),
`utils/privateCheckins.js#joinCheckins` (`state.checkins`, from `checkinSetup` and
`privateCheckins`; a private one is marked `private: true`, never stored). The private record wins; a public one written later
is a build or a sign-in that can't write there, and is moved again. A pause is
written to both setups. Times go by `reconcileTimes`: for each check-in the later
`updatedAt` wins, between this device and the record.

**Moving.** After a load `tidyPrivate` writes the private copy, sends it, reads it
back, and only then takes the public one out. A board's public records and a
check-in's go the same way (`_leftBehind`, `settleMoves`), and a load that finds a
record in both repos carries on a move that was cut short. A refused write leaves
the public copy where it is.

**When the private settings can't be read** (spaces off, a sign-in without the
grant, a failed read, the iOS app), `inPrivateSpace` says that their absence isn't a
choice: `trackerStore.settingsSettled()` is false, nothing is posted by itself, and a
new tracker starts off your profile.

**The leak rule** is as it was: the public `checkins` never names a space, so a
public check-in can't ask about a private tracker (`privateCheckins.js#mayAskAbout`);
a chart is kept where its board is (`inferSpace` goes by `dashboard`, never by
`tracker`), and `createWidget` refuses a private tracker on a board that can't move.
Nothing in the personal space names a group's. A private check-in is left out of
what others see: the summary's share, Friends, your profile's Check-ins, your public
streak.

**Photos.** A blob only a space's record names isn't served by the public
`com.atproto.sync.getBlob`. `GET /spaces/blob` (`backend/api/spaces/blob.js` over
`lib/space-blob.js`, which a group's picture goes through too) reads it with
`com.atproto.space.getBlob`: your own through your session, another member's with a
space credential. Images only, 5 MB at most. The app holds up to 60 as object URLs
in memory (`services/privatePhotos.js`), none offline and none after a sign-out.

**Reminders.** The server reads a private check-in and whether it was done as the
person, with their own session (`backend/lib/push.js#readPrivateRecord`). One the
public setup doesn't list and the private one can't say isn't reminded about that
time, and its schedule stays.

**Deploy.** Done on 2027-01-01: the lexicons are published (`docs/SETUP.md`), the
`app.ethogram.personal` declaration, `app.ethogram.privateSettings`, and the
changed `preferences` and `checkins`. Nothing in Supabase, and the consumer sees
none of it.

**Not met yet.** No real host: everything above was checked against fakes.

## Deleting an account (D-32)

What Delete account does to each space (`docs/design/account-deletion.md` §6):

- **the personal space** goes whole, and with it every private part;
- **a circle they made** is deleted for everyone in it. The page and the
  confirmation name each one, with how many people are in it, so
  `spaceStore.membersRead` tells a list that failed to load from an empty one;
- **someone else's circle**: the records they added go, and they stay on the
  member list until its owner takes them off;
- **an Atmosphere Group** they started or joined stays as it is, and the page says
  so (GROUPS.md): they can leave or delete it on its own page first.

**Once `ENABLE_SPACES` has been on, leave it on.** With it off the backend
doesn't ask for the `space:` grants, so nobody's spaces can be found, and the
done page can only say that it didn't look.

A new space type needs a rule in `utils/accountDeletion.js#SPACE_RULES`: a
space without one is left alone, and nobody is told (`check-account-deletion`
fails until it has one).

## What's deferred

- **Check-ins, boards and a synced clock for a group's trackers.** What D-50
  keeps is kept in the personal space only, where nobody else reads.
- **Routes on a tracker in a space** (P8.6, D-28). A workout's private
  route is in its row's part (Private fields, above); a workout kept in a
  space offers no routes yet (`workout.js#cleanRoutes` drops them), though
  a space entry is off the firehose already.
- **Cross-space search, feeds and notifications.** All of them are AppView
  features, and the AppView cannot see permissioned data.
- **Leveling/XP from space activity.** `trackerapp_levels` sums indexed
  records, so private activity earns no XP. Scoring it locally would break the
  documented SQL⇄JS parity contract and let a private tracker inflate a public
  number.
- **Moving a tracker between repos**, per the URI-rewrite problem above.
- **Incremental sync and verification** (`listRepoOps`, the LtHash commit
  digest, the MACs). Reads are a full `listRecords` per writer per collection,
  unverified, which is fine at group scale and wrong at community scale. Write
  notifications (`notify` on `authorizeSpaceSync`) aren't registered: the app
  reads when a page opens.
- **Client attestation is implemented but untested** against a real allow-list
  space; the app makes spaces without `allowedApps`, which need none.
- **Leaving a friends group.** A memberspace's list is the authority's to
  change; a member can clear their own repo (`clearRecords`) but not take
  themselves off the list, so the app still offers no Leave there (design spec
  §10, note 23). An Atmosphere Group has `leaveGroup` (GROUPS.md).

## From the alpha

What changed when the app moved off the alpha (December 2026), for anyone
reading old code or notes:

| | Alpha | Beta |
| --- | --- | --- |
| URI | `at://{authority}/space/{type}/{skey}/…` | `at:space/{authority}/{type}/{skey}/…` |
| Declaration | `name` | `title` (with `key`, `collections`) |
| Spaces | `com.atproto.simplespace.{createSpace,…}` with `readPolicy`, `writePolicy`, `appAccess` | `com.atproto.space.{createSpace,updateSpace,deleteSpace,getSpace}` with one `policy` (`personalspace`, `memberspace`, `managedspace`) |
| Members | `simplespace.putMember` / `removeMember` / `listMembers` | `memberspace.putMembers` / `removeMembers` / `listMembers`, optionally published into the space |
| Credential | `getSpaceCredential`, Bearer + DPoP, `cnf.jkt` | `authorizeSpaceSync`, token and `did:key` in the body, `cnf.kid`; requests signed with RFC 9421 |
| Space host | `#atproto_space_host`, else `#atproto_pds` | the authority's `#atproto_pds` |
| Who's in it | `listRepos` | `listWriters` (`repoWrite` / `repoRemoved`) |

Nothing reads the alpha forms any more: alpha data went with the alpha
sandbox, and the app had no users then (D-7).
