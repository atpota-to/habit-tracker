# atproto Spaces (private data)

Support for [atproto Spaces][blog], the permissioned-data extension specified
in [proposal 0016][spec]. The default is unchanged: trackers go to your public
repo and onto the firehose. A space is an opt-in second destination for people
who want their data off the public network, and for groups and challenges only
their members can see. [Atmosphere Groups](GROUPS.md) build on it.

**Spaces are in beta.** This file follows the proposal as of 2026-12-01, the
SDK snapshot on npm's `alpha` tag (`@atproto/api@0.0.0-spaces-alpha-20261124235736`)
and `@atproto/space` 0.1.0; the proposal still says details and terminology
are likely to change. The app moved from the alpha in December 2026 (the URI
form, space management, the credential flow and the writer set all changed:
"From the alpha", at the end). Treat anything you put in a space as testable,
not durable. Everything in this app degrades to the public network when
spaces aren't available.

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

Both are declared as `"type": "space"` lexicons in `lexicons/` (with the beta's
`key`, `title` and `collections`), which is also why
`scripts/validate-lexicons.js` validates two shapes.

| Type | Key | What's in it |
| --- | --- | --- |
| `to.atpota.tracker.personal` | `self` | One private space per account (`com.atproto.personalspace.policy`): your trackers, entries and folders, off the firehose. |
| `to.atpota.tracker.group` | TID | A space several people share: a friends group under a person's DID (`com.atproto.memberspace.policy`), or an Atmosphere Group's tracker space under the group's DID (`org.atgrp.policy`, GROUPS.md). Trackers, entries, folders, comments, and a challenge plus its participants. |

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
  collection. A dashboard widget charting a private tracker stays a public
  personal report record, because `dashboard.widget` isn't in the space's
  collections and the grant wouldn't cover it.

A tracker's destination is fixed at create. Moving one would rewrite its own
at:// URI and every URI pointing at it, so the app doesn't offer it.

### Reading your own repo vs. reading the space

Reading **your own** repo in a space needs only the OAuth grant, so it goes
through the ordinary BFF agent (`spaceService.listSpaceRecords`, folded into
`load()` by `trackerStore.mergeSpaceData`).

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
surface that rather than present a short list as the whole group.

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
on the backend. It is off by default on purpose: `transition:generic` does not
cover permissioned data, and an authorization server that doesn't understand the
`space:` scope syntax can reject the whole authorize request, which would take
sign-in down for every user, to buy nothing on a PDS that doesn't serve spaces
anyway. The grants requested are:

```
space:to.atpota.tracker.personal?manage=create&manage=update&manage=delete
space:to.atpota.tracker.group?authority=*&manage=create&manage=update&manage=delete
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

**2. The account's PDS must serve Spaces.** `spaceService.probeSupport` calls
`listSpaces` once and caches the answer in `localStorage` (a "no" expires after
a day). Many PDSes don't serve the beta yet. Settings → Private spaces
(`/settings/spaces`) says which gate failed and offers Check again, except for
gate 1, where only signing out and back in once the backend has it on will
help.

## What's deferred

- **Charts of private trackers.** A chart on a board is a `dashboard.widget`,
  a public record storing the charted tracker's URI, so charting a space
  tracker would publish the space. The fix is boards and charts that live in
  the space; until then the chart sheet (`screens/boards/ChartSheet.jsx`)
  lists a space tracker but says it can't go on the board, and `createWidget`
  refuses.
- **Photos on private entries.** The beta has space blobs: a blob a space
  record references is fetched with `com.atproto.space.getBlob` and the space
  credential (a group's picture is shown that way, GROUPS.md). The journal
  still shows photos through the unauthenticated public
  `com.atproto.sync.getBlob` URL, and the proposal doesn't say whether a PDS
  also serves a blob only a space record references there. So, part of the
  leak rule, the log sheet still offers no photos on a journal entry or a
  dataset row whose tracker is in a space and says so in one line
  (`utils/journal.js#SPACE_PHOTOS`) beside the not-encrypted sentence.
  Lifting it means showing those photos through the backend, as the group
  picture is.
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

What changed when the app moved to the beta (December 2026), for anyone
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
