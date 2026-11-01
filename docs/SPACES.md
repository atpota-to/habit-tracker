# atproto Spaces: private data and groups

A tracker can live in a **space** instead of your public repo. A space is the
permissioned-data extension of the AT Protocol ([proposal 0016][spec]): its
records never reach the firehose, so no relay, AppView or crawling app sees
them. The app uses spaces for three things: your own private trackers, groups
made in the app, and the app's space inside an [Open Social][os] group. The
default is unchanged: a tracker goes to your public repo unless you pick a
space for it when you make it.

This page explains what a space is in this app, how the frontend and the
backend read and write one, the rules that keep private data from leaking into
public records, what the outbox does with a write it can't send, and how to
turn spaces on. The deploy steps are in [SETUP.md](SETUP.md) §9; the words the
screens use are in `src/constants/spaces.js#SPACE_COPY` and
`src/utils/spacesView.js`.

[spec]: https://github.com/bluesky-social/proposals/tree/main/0016-permissioned-data
[os]: https://opensocial.fyi

## Status

The app speaks the **October 29 2026 spaces alpha**
(`0.0.0-spaces-alpha-20261029171913`): Bluesky's spaces-alpha PDS and Open
Social group hosts such as opensocial.fyi. On this alpha a space is governed by
one `policy` object, lifecycle methods are `com.atproto.space.*`, member lists
are `com.atproto.memberspace.*`, and `com.atproto.simplespace.*` is gone; the
app never calls it.

Spaces are alpha on the protocol side. Expect the shapes to change again, and
treat what you put in a space as testable, not durable (`SPACE_COPY.alpha`,
shown on Settings → Private spaces). Whether Bluesky's production PDSes run
the alpha isn't documented, so the app never assumes a host serves spaces: it
asks (see [The two gates](#the-two-gates)) and falls back to the public
network. Everything here is off until the backend's `ENABLE_SPACES` is set.

## What a space is, and what it is not

A space is an authorization and sync boundary named by three parts: an
**authority** (a DID), a **space type** (an NSID) and a **space key** (`skey`,
record-key shaped). Each person who writes into a space keeps their own
permissioned repo for it on their own PDS, and an app assembles the space by
reading each writer's repo from that writer's host. Records are addressed with
a literal `space` segment:

```
space:  at://{authority}/space/{spaceType}/{skey}
record: at://{authority}/space/{spaceType}/{skey}/{authorDid}/{collection}/{rkey}
```

A public collection NSID has at least two dots and `space` has none, so the two
forms never collide. `src/utils/spaceUri.js` is the one implementation
(`parseSpaceUri`, `buildSpaceUri`, `spaceOfUri`, `rkeyOfUri`, `groupKindOf`,
`hostedSpaceUri`); the backend has a stricter copy in
`backend/lib/spaces.js#parseSpaceUri`. Parse with them, never by splitting.

**A space is access control, not encryption.** The PDS that stores a record
reads it in the clear, and so does every app a reader signs in to. In a group,
every member can read everything in it, including what was written before they
were added, and removing someone stops future reads without taking back what
their app already fetched. In an Open Social group the group's host also keeps
a copy, and the group's admins decide who reads it; they can open it to anyone.

That sets the copy rules. The app never calls a space encrypted or private from
your host. Every surface that offers a space shows `SPACE_COPY.notEncrypted`,
the one sentence for it (decision D-8):

> A space limits who can ask for the data. It isn’t encrypted: the server that
> hosts your account, and any app you sign in to, can still read it.

In the UI your own space is "A private space" (or "your private space"), a
group is "A private group", and a group whose admins opened it reads "Open to
anyone". In a sentence that says where something is kept, a group this app
made is "a private group" and an Open Social group "a group", since its admins
decide who reads it (`utils/groups.js#spacePlace` and `#placesWords`). A group
is never called a space on screen. A group page, and anywhere
a group is picked as a place for data, leads its one privacy note with the
lead for its kind (`SPACE_COPY.ownGroupLead` or `SPACE_COPY.hostedLead`, or
`SPACE_COPY.hostedOpen` once it is open to anyone), then `notEncrypted`.

**There is no firehose for permissioned data.** The Jetstream consumer and the
Supabase AppView can never index anything in a space. That is why reads of
other people's records in a space go through the backend
([POST /spaces/read](#another-members-records-post-spacesread)), and why a
private group's challenge board works today while the public boards wait on
the consumer.

## The three space types

Each is a `"type": "space"` lexicon in `lexicons/`, checked by
`scripts/validate-lexicons.js`.

| Type | skey | Policy (who reads) | Authority | Made by |
|---|---|---|---|---|
| `to.atpota.tracker.personal` | `self` | `com.atproto.personalspace.policy`: only you | you | the app (`com.atproto.space.createSpace`) the first time you put a tracker there, or from Private spaces |
| `to.atpota.tracker.group` | a TID | `com.atproto.memberspace.policy` with `publishMembers: true`: the people its owner adds | the person who made it | the app (New group, or Start something together's new group) |
| `to.atpota.tracker.hostedGroup` | `self` | decided by the group host (a managed space): whoever the group's admins choose, its members at first | the Open Social group's own DID | the group host, when a member holding the group's `space.create` action adds the app (`fyi.opensocial.createSpace`) |

What each type may hold is its declaration's `collections`:

- **personal**: the six tracker substrates (`number`, `time`, `list`,
  `dataset`, `game`, `project`), `entry` and `folder`.
- **group**: those, plus `challenge`, `challengeParticipant`, `comment` and
  `membership`.
- **hostedGroup**: the same as group, without `membership`.

That list is load-bearing. A typed `space:` grant names no collections: the
authorization server fills them in from the published declaration, so a
collection missing there is one the app can't write into that type. The list
has two literal copies, `SPACE_COLLECTIONS` in `src/constants/spaces.js` and in
`backend/lib/config.js`; `scripts/check-spaces.mjs` and
`backend/scripts/check-spaces.mjs` assert each against the lexicons.

A hosted group's address is fixed before the space exists
(`hostedSpaceUri(groupDid)` = `at://<group DID>/space/to.atpota.tracker.hostedGroup/self`),
so a group page link is always `?group=<space uri>`, for both kinds.

### The membership record

`to.atpota.tracker.membership` (rkey `self`, `{ createdAt }`) means "I joined
this group". An invitee writes it into their own repo in an app-made group
when they press Join (`spaceStore#joinGroup`). Its only job is to be a write:
on the alpha your PDS lists a space (`com.atproto.space.listSpaces`) once you
have written anything into it, and someone just added has nothing else to
write, so without it the group would never appear in their own list. Join
goes over the network, not through the outbox; offline it refuses. The app
never deletes the record.

There is no Leave. On the alpha your PDS keeps listing a space you wrote to,
and only the group's owner can take you off its member list.

### Who is in a group, and its name

**An app-made group.** Its owner adds and removes people with
`com.atproto.memberspace.putMember` and `removeMember` (read and write, the only
access the app gives). Adding someone tells them nothing: they find the group
from the link the owner sends (`SPACE_COPY.inviteSend` beside Copy invite
link). The owner is never on the member list; an authority reads and writes its
own space by being its authority. Everyone else reads the list the owner's PDS
publishes, the `com.atproto.memberspace.member` records in the owner's repo in
the space, keyed by each member's DID (`recordKeyToDid` turns
`did:web:host:port` back into `did:web:host%3Aport`).
`spaceService#loadGroupMembers` puts the owner first, then the members; a
member counts as joined when they are in the space's writer set. Only the
owner sees people added who haven't joined yet, and only when the whole writer
set was read: someone the writer set couldn't vouch for (it failed, or was cut
short before them) is listed with the people in the group, and the page says
"Not every member could be read, so someone may be missing."
(`spacesView#partialMembersWords`).

A group space has no name field, so an app-made group's name is a
**descriptor record**: a `folder` its owner writes into the space. Only the
authority's records count (a member's folder would otherwise rename the group
for everyone); a group with no named folder takes the name of one of its
owner's challenges (`spaceService#loadSpaceLabel`).

**An Open Social group.** The group host says who is in it (`getGroup`'s
roster) and what it is called (`displayName`, else its handle).

## Turning spaces on

All the switches are on the backend:

| Variable | What it does |
|---|---|
| `ENABLE_SPACES` | `true` turns spaces on. Unset (the default), sign-in asks for nothing new, the proxy answers every space method `501 MethodNotImplemented` (the outbox holds such a write rather than dropping it), `/spaces/read` and `/groups/host` answer `404 not_configured`, and the app offers no space. |
| `SPACE_SCOPES` | `typed` (the default, and the only production setting) or `wildcard` (development, or an authorization server that can't resolve lexicons). Anything else logs a warning and uses `typed`. |
| `GROUP_HOSTS` | Open Social group hosts, comma-separated `https://` origins. Unset means `https://opensocial.fyi` while spaces are on; empty, `off`, `none` or `false` turns Open Social groups off. An entry that isn't a plain https origin (a path, a query, a port, a local name) is skipped with a warning. |
| `SPACES_ALLOW_INSECURE_HOSTS` | `true` lets the backend call `http://`, ports, `localhost` and private addresses, for local development only. It also covers `PLC_URL` and the reminder reads. Ignored, with a warning, when `NODE_ENV=production`. |

`PLC_URL` (default `https://plc.directory`) resolves every `did:plc` for
spaces and reminders; one that fails the outbound host rules logs a warning and
no `did:plc` resolves. `APP_NAME` is the name a group host shows for the
space the app adds (default `[App name]`, decision D-14).

**The grants.** With `SPACE_SCOPES=typed`, sign-in asks for the base scope
(`atproto transition:generic`, which grants no space access) plus:

```
space:to.atpota.tracker.personal?manage=create&manage=update&manage=delete
space:to.atpota.tracker.group?authority=*&manage=create&manage=update&manage=delete
space:to.atpota.tracker.hostedGroup?authority=*        (only while GROUP_HOSTS names a host)
```

`authority=*` on the two group grants is what lets you into a group anchored on
someone else's DID. The authorization server resolves each type as a published
lexicon at consent, so the lexicons must be published at
`_lexicon.tracker.atpota.to` before spaces are turned on.

`wildcard` asks instead for one `space:*?authority=*` grant naming the union of
the collections, every action and every `manage` operation. It lets the app
read every space you can read and create, re-policy or delete every space you
own, in any app. The proxy and `/spaces/read` refuse every space type but the
three, so the app never uses that breadth, but the grant is that wide, and
Settings → Private spaces says so while it is on (`spacesView#wildcardWords`).

The group host calls use ordinary service auth, which `transition:generic`
already covers.

**The order.** Publish the lexicons (`scripts/publish-lexicons.mjs`), add the
`_lexicon` TXT record it prints and wait for it to resolve, set
`ENABLE_SPACES=true` and redeploy the backend, then deploy the frontend. People
signed in before that keep the scope they were granted: they sign out and back
in, and Private spaces tells them to. [SETUP.md](SETUP.md) §9 has each step.

### When the sign-in server refuses the grants

Sign-in never breaks because of spaces (`backend/api/oauth/login.js`,
`callback.js`):

- **PAR refuses the scope** (`invalid_scope`): login retries once with the base
  scope and marks the trip as a fallback.
- **Consent refuses it** (`error=invalid_scope` at the callback): the callback
  starts the sign-in again with `spaces=off&fallback=scope`, keeping the handle,
  the return address and its `?signin=` nonce. The account is remembered as one
  whose sign-in server refuses spaces for 400 days, or until a later sign-in
  asks for spaces and gets them.
- **A declaration couldn't be looked up** (`invalid_scope` "Unable to retrieve
  space declarations" at consent, or an `invalid_request` naming a lexicon when
  the token is issued): the sign-in runs again with `spaces=off` and nothing is
  remembered, so the session reads as "not granted".

A sign-in that already left spaces out is never retried, so this can't loop.

### What a session can do

`/oauth/session` reports `capabilities`, read from the scope the session was
actually granted (`backend/api/oauth/session.js#buildCapabilities`) and
normalized in the browser (`oauth-client-backend.js#normalizeCapabilities`):

- `spaces`: the granted scope holds a `space:` grant.
- `spaceTypes: { personal, group, hostedGroup }`: which types it covers.
- `spacesEnv`: `ENABLE_SPACES`.
- `spacesRefused`: the sign-in fell back because the sign-in server refused
  the grants.
- `groups`: `hostedGroup` is covered and `GROUP_HOSTS` names a host.
- `spacesWildcard`: the grant is the `space:*` form.
- `groupHosts`: the configured hosts' names, for the words that name them.
- `scopeUnknown`: the backend couldn't read the granted scope. That is no
  answer, never "not granted": the client keeps the capabilities it already
  confirmed for that account (this session's, else the cached profile's),
  never caches the unknown answer, and with nothing known treats every type as
  covered and lets the host say.

### The two gates

Both must pass before any space shows. `spaceService#probeSupport` runs them:

1. **The sign-in** (`capabilityReason`): `'refused'` (the sign-in server
   refused the grants: signing in again won't help), `'env-off'` (this app's
   server has spaces off), `'not-granted'` (it has them on, but this session's
   grant predates that: sign out and back in).
2. **The host**: one `com.atproto.space.listSpaces` for a type the grant covers
   (personal, with `did` = you), `limit: 1`. A 404, a 501 or
   `MethodNotImplemented` is `'pds'` (your host doesn't serve spaces), cached
   on the device for a day; `ScopeMissingError` or `InsufficientScope` is
   `'scope'` (sign out and back in), kept for this session only; a yes is
   kept until you sign out. Anything else (offline, a 5xx) is no answer and is never
   cached; while spaces were known to work, no answer keeps them working
   (`spaceStore#refreshSpaces`), so a blip never drops your space records.

Settings → Private spaces (`/settings/spaces`) says which gate failed
(`spacesView#spaceGate`) and offers Check again where checking again can help.

## How the app reads and writes

### Your own records: OAuth, through the proxy

Reading and writing your own repo in a space needs only the OAuth grant, so it
goes through the same BFF agent as public calls. The agent shim in
`oauth-client-backend.js` has `com.atproto.space.{putRecord, deleteRecord,
getRecord, listRecords, clearRecords, listSpaces, createSpace, updateSpace,
deleteSpace, getSpace}` and `com.atproto.memberspace.{putMember, removeMember,
listMembers}`. The backend pins `@atproto/api@^0.18.0`, which predates spaces,
so `backend/api/oauth/proxy.js` sends these raw through the OAuth session's
own fetch handler (`lib/spaces.js#rawXrpc`), which attaches the DPoP-bound
token and targets your PDS.

The proxy checks every space call against an allow-list
(`lib/spaces.js#checkSpaceCall`): the space must be one of the app's three
types, writes go only to your own repo and only in a collection the type
declares, the personal space is only ever at `self` with a personalspace
policy, a group's policy is a memberspace that is never `publicRead` or
`publicWrite`, a hosted group's space is never created or managed by the app,
and member calls are only for the group type (never `putMember` for the owner).
`getDelegationToken`, `getSpaceCredential`, `getServiceAuth`, the import and
export methods, `removeWriter` and the notify methods are never forwarded.

Time limits: the browser gives a proxy call 30 s and `clearRecords` 120 s. The
proxy gives a space call 20 s on your PDS and `clearRecords` 55 s, gives up on
every space call 58 s after the request came in so the answer still goes out,
and answers `503 VALIDATION_TRANSIENT_ERROR` (try again, never a sign-out)
instead of starting a call with under a second left.

**Listing your spaces.** `spaceStore#refreshSpaces` makes three listings, one
per type, each with its `spaceType` (personal also with `did` = you); an
unfiltered `listSpaces` is never sent, since typed grants refuse it. A listing
that fails keeps that type's last spaces, and a type this sign-in doesn't cover
isn't listed and keeps its last listing too. `allSpaceUris()` (your personal
space, your listed groups of both kinds) decides which spaces the tracker store
reads your records from, and it never depends on a group host: a host outage
can't drop your own records. The store caches what it knows per account in
`localStorage` (`tracker-spaces-<did>`: the listings, the host's word on each
group, names, refusals), so a cold launch paints before any call.

**Reading your records.** `spaceService#loadSpaceBundle` reads one space: the
six substrates, `entry` and `folder`, plus `challenge` and
`challengeParticipant` in a group. Each collection is listed 1000 records a
page until the host stops sending a cursor; a page too large for the backend to
pass back is asked for again at half the size, down to 100; a host repeating a
cursor, or 250 pages, stops the listing and marks it `truncated`, never whole.
Every failed collection is named with how sure the failure is (`failedWhy`:
`'definite'` for a refusal that closes the space or the alpha's
`SpaceNotFound`, else `'transient'`) and, when the answer named one, the
closing code (`failedCode`). `trackerStore#mergeSpaceData` folds the bundles
into the store beside the public repo; what it does with a failed or cut read
is under [The outbox's space lane](#the-outboxs-space-lane).

### Another member's records: POST /spaces/read

Reading someone else's repo in a space takes a **space credential**, bound to a
key its holder signs every request with. The key, the credential and the
delegation token behind it stay in the backend (`backend/lib/spaces.js`,
`backend/api/spaces/read.js`); the browser only asks for records:

```
getDelegationToken    your PDS, through the OAuth session (single use, 60 s)
  -> getSpaceCredential   the authority's #atproto_pds, no Authorization header,
                          body { space, credentialKid, delegationToken }
  -> listRepos            the authority's PDS: the writer set
  -> listRecords          each writer's own PDS, collection= each asked-for one
     (or getRecord        that writer's PDS, for one record)
```

`credentialKid` is the did:key of a fresh, non-extractable P-256 key
(`did:key:zDn…`). Every credentialed request carries
`Authorization: Atproto-Space-Credential <jwt>`, `Atproto-Space-Audience`
(the repo's DID for a repo read, the authority's for `listRepos`) and an RFC
9421 signature over those two headers (label `atproto-space-credential`, ECDSA
P-256). A credential lives 600 s by default and 3600 s at most, as its own
`exp` says; the backend caches one per person and space until a minute before
that `exp` (taking 600 s when it names none), at most 500 per instance
(`CREDENTIAL_MARGIN_MS`, `DEFAULT_CREDENTIAL_LIFE_S`). Only the authority's
401 re-mints it, once per read; a writer's PDS
answering 401 or 403 marks that writer `refused` and keeps the credential. An
`InvalidDelegationToken` gets one fresh token, then reads as `version`.
Credentials are dropped at sign-out (`api/oauth/logout.js`) and after any
refusal but `scope` and `unsupported`.

**The request.** `POST /spaces/read` with the frontend session (Bearer) and
`{ space, collections, dids? }`. Every collection must be one the space type
declares, plus `com.atproto.memberspace.member` in an app-made group. `dids`
(at most 500) narrows the writers read and never widens them. In an app-made
group the owner's repo is always read, for its published members. In an Open
Social group the backend first reads the group's roster from its host and
leaves out writers who aren't on it (the host keeps people who left in the
writer set); a roster it can't read fails the request (`502
roster-unavailable`), never reads as "everyone".

**One record.** `{ space, record: { did, collection, rkey }, dids? }` asks that
writer's PDS for one record with `com.atproto.space.getRecord`, after the same
credential, writer-set and roster checks. A credentialed `getRecord` must send
`Atproto-Space-Want-Mac: type="atproto-space-record", ver=1, key_share="<did:key>"`
with a fresh P-256 key each time, or the alpha answers `400 BadSpaceMac`; the
MAC that comes back isn't checked. `RecordNotFound` or `RepoNotFound` is an
empty answer, a definite no. The alpha's PDS source (not this repo) shows a
writer whose account has no `#atproto_kem` key yet (an account from before the
alpha added them) can't answer a credentialed `getRecord`; the host most likely
fails with a server error, which the backend reads as `unreachable`, while list
reads of the same writer still work. The Activity page reads a
member's check-in this way (`hooks/useActivityItem.js`).

**Limits, and fair shares.** One read has 20 s from the request's start;
writers not finished by then are named `timeout` and the rest comes back. Every
host call must be `https://` on the default port, at a DNS name whose addresses
are all public, with no redirects, 10 s and 5 MB per response. A read makes at
most 200 calls, 8 at a time, and returns at most 20,000 records and about
3.5 MB of them (a Vercel function answers 4.5 MB at most). It reads at most
1000 writers. The calls, records and bytes are split into equal shares between
the writers, taken in DID order, so a slow or heavy member never crowds out
the others and the same space reads the same way each time; up to three later
rounds hand what some writers left to those cut short. A read of up to three
collections lists each one by itself (`collection=`) when the budget
covers a page of each for every writer (one collection always does), so a heavy
member's entries never stand between the read and their tracker or participant
record; otherwise each writer's repo is listed once and filtered in the
backend. Each writer gets at most 10 pages per collection.

**The answer.** `{ success: true, data }`, where `data` is either the records:

```
{ space, records: [{ uri, did, collection, rkey, cid, value }], writers,
  partial, truncated, writersTruncated, failures: [{ did, code, collections }] }
```

or a refusal, `{ space, refused }`. `partial` is true whenever a failure is
named or a cap was hit, `truncated` when a cap was hit, `writersTruncated` when
the authority listed more writers than are read (those can't be named).
`failures[].collections` names the asked-for collections not read to the end
for that writer. The failure codes (`lib/spaces.js#READ_FAILURE_CODES`):

| Code | Why that writer's records are missing or short |
|---|---|
| `unresolved` | their DID led to no PDS the backend will call |
| `timeout` | their PDS didn't answer in 10 s, or the read's 20 s ran out first |
| `unreachable` | a network failure or a 5xx |
| `refused` | their PDS answered 401 or 403 to the credential |
| `error` | another 4xx, or something unexpected |
| `bad-response` | an answer that isn't a list of records |
| `too-large` | one record over the 5 MB per-response cap |
| `truncated` | read in part: their share, or the page cap, ran out |
| `budget` | not read at all: the call budget had no room for them |

The refusal codes (`lib/spaces.js#REFUSAL_CODES`) say the space can't be read
at all. The backend maps every host answer to one of them and never passes on a
host's own words:

| Code | From |
|---|---|
| `unsupported` | your PDS or the authority's doesn't serve spaces (404, 501, `MethodNotImplemented`) |
| `scope` | your grant doesn't cover the space (`ScopeMissingError`, `InsufficientScope`) |
| `not-member` | the authority won't issue you a credential. The alpha answers `SpaceNotFound` to a refused reader, so this also covers a space that isn't there; an Open Social host that doesn't list you as a member |
| `deleted` | `SpaceDeleted` |
| `app-refused` | `AppNotAuthorized` or `InvalidClientAttestation`: the space admits only certain apps |
| `version` | the hosts disagree on the alpha's shape (a token or credential they can't use) |
| `deactivated` | an Open Social group that is switched off |
| `unknown-host` | a hosted group whose authority isn't a group on a configured host (or no host is configured) |

Other answers: `400 bad-request`; `401` (no session: the OAuth session is
restored up to three times, 800 ms then 1600 ms apart, before it is called
missing); `404 not_configured`; `429 rate_limited` (more than 120 reads a
minute per person, per backend instance); `502` with `host-unreachable`,
`host-unresolved`, `host-error`, `bad-response`, `roster-unavailable` or
`pds-error`; `503 VALIDATION_TRANSIENT_ERROR` (the session couldn't be checked
just now, or a token rotated under the read with too little time left to run
it again).

**In the browser.** `oauthClient.readSpace` (45 s) throws on a refusal, an
Error with `code: 'SpaceRefused'` and `refused: <code>`, so no caller can take
a refusal for an empty space. `spaceService#readAcrossMembers` wraps it: an
answer that names failures, whatever their codes, is a partial read, never a
refusal, and every read tells `spaceStore` how it went (`noteSpaceRead`), which
keeps `refusedBySpace` and this session's `spaceReads`.
`spaceService#readCutShort` tells a read cut short for good (`truncated`) from
one that may pass next time.

### A group's challenge board

The members-only standings come from `spaceService#loadSpaceChallengeField` in
two reads. The first reads every member's `challengeParticipant` records
(the module's own `readParticipants`, not exported); the boards of every
substrate on one group page that ask within 400 ms share it. The second reads
`entry` and that substrate's tracker collection, only from the participants
who count with a tracker of their own of that substrate in this space (as
`dids`; with more than 500, from every member), and isn't made when nobody
does. An entry scores only for a tracker in its own writer's repo, as the
public board's SQL has it, so a member can't log onto someone else's tracker.
Either read partial makes the board partial, and a refusal of either is the
board's refusal. A partial board draws no rank, lead or total
(`utils/groups.js#rankedBoard` gives it no rows), since a rank over the members
heard from would read as everyone. A group's page and the challenge list the
members heard from and their figures instead, yours first and then by name
(`screens/groups/HeardFrom.jsx`, `spacesView#heardFromRows`), under "Not every
member could be read, so someone may be missing. Places show once they can
be." (`spacesView#partialBoardWords`).

### Open Social groups: POST /groups/host

An Open Social group is an atproto account of its own whose PDS is a group
host; the host is the authority of the group's spaces and decides who reads
them. The app keeps its records in the group's `hostedGroup` space the usual
way (your PDS, the outbox, `/spaces/read`). What only the host can answer goes
through `POST /groups/host` (`backend/api/groups/host.js`,
`backend/lib/groupHost.js`), with three methods and only these params:

- `getActorGroups { cursor? }`: the groups you're in, on every configured host
  (the actor is always you), 100 a page and up to 3 pages per host; past that
  the answer says `truncated` with a cursor. A host that fails is named in
  `failures` and makes the answer `partial`; all of them failing is an error.
- `getGroup { group }`: one group as you may see it (your roles and actions,
  the roster for members, the app's space if it is there). Each configured host
  is asked in turn; `GroupNotFound` means "not on this host", and none having it
  answers `{ refused: 'unknown-host' }`. Kept 60 s per person and group.
- `createSpace { group }`: adds the app's space. The body is fixed:
  `{ group, type: 'to.atpota.tracker.hostedGroup', skey: 'self', name: APP_NAME,
  readableBy: ['member'] }`. A space already listed is success. The host can
  answer `forbidden` (you may not add it), `deactivated`, or
  `SpaceAlreadyExists` for a space the group doesn't list: the backend reads
  the group again at once and 3 s later, then answers `{ refused: 'stuck' }`
  (half made, or an admin removed it on the group's site; neither can be fixed
  from the app).

Each call is standard service auth: your PDS mints a token
(`com.atproto.server.getServiceAuth`) for `aud = <host DID>#opensocial` and
`lxm = fyi.opensocial.<method>`, fresh for every call, sent as a Bearer token
to the host. The host's DID comes from its `/.well-known/did.json` (kept an
hour) and must be the `did:web` of the host's own name, so no token is minted
for another audience. Only configured hosts are called; a group DID is never
resolved to find one. Hosts pass the same outbound rules as `/spaces/read`
(10 s and 5 MB per request), answers are cut down to the fields the app shows,
a person may make 60 calls a minute, and errors come back as codes, never a
host's text.

Calling a host tells it who you are and that you use this app, so the app asks
only after you turn the lookup on (Look them up on Groups and challenges, or the
switch on Private spaces, per account and per device,
`spaceStore#setHostedLookup`; `SPACE_COPY.hostedLookUp` says what it tells the
host), or when your own PDS already lists one of the group's spaces, or when
you opened a group's link. With the lookup off, the app asks only about the
groups you hold data in. Off until you turn it on is decision D-30, the default
the code ships with, pending the owner.

From the host's answer a group row knows `canAdd` (`viewer.actions` includes
`space.create`), `added` (the exact `hostedSpaceUri` is in `spaces[]`; never
matched by type, since an admin could make another space of the same type),
`private` or `open` (from the space's `readableBy`), `deactivated`, and
`vouched` (`viewer.member`). Joining or leaving an Open Social group, inviting,
and writing as the group are the group's own site's business, not the app's.

### Your groups

`state/spaceStore.js` keeps one list of group rows for both kinds (`groups`):
your app-made groups from your PDS's group listing, Open Social groups from
the hosted listing merged with the host's word, and groups the host lists for
you where you hold nothing yet. `ownListing` is `'ready'` once both group
listings came back whole this session, and an empty list is said only then
("No private groups yet" on Groups and challenges, "No groups yet." on Private
spaces). A listing that failed says "Couldn’t load your groups." with Try
again, and when other rows still show (a group host's, or the last listing),
"Couldn’t load all your groups, so some may be missing."
(`spacesView#groupsListShort`, on both pages; `listingShown` keeps the failure
up while it is read again). Your challenges waits while the first listing is
out, or while it isn't known whether spaces work here
(`spacesView#challengesGroupsWait`), and after a failed listing says "A
challenge in one of your groups may be missing." (`challengesGroupsShort`),
never "No challenges yet". It waits too while the tracker store is behind the
spaces store: after a whole load, a new set of spaces (your groups' first
listing, a group joined) sets the store's `spacesBehind` to `'wait'` until a
load that merged that set lands with every group's challenge and participant
listings read or refused for good (one whose read failed for now holds none
of yours yet), and to `'failed'` once no load is left to merge it (Try again
loads). Only the lists that hold records kept in spaces ask
(`useOwnRecords({ spaces: true })`, `utils/ownRecords.js#ownRecordsState`):
Your challenges and discovery on Groups and challenges, a challenge's page and
the Friends strip.

`writableGroups()` (`state/spaceStore.js`) is the list New tracker's place
picker (`settings/WhoFields.jsx#VisibilityChoice`), Start something together
and Settings offer as a place for data: an app-made group you made or joined,
or an Open Social group that has added the app and keeps it private, isn't
switched off and hasn't dropped you; never a group closed to you or of a type this sign-in doesn't
cover. A group whose admins opened it to anyone is never offered for a new
tracker or challenge. The store holds to that too: `trackerStore#createTracker`
(and so `copyTracker` and `joinChallengeByClone`) refuses a new tracker in a
group host's group `writableGroups` doesn't offer, writing nothing, with a
toast. The toast names the first reason that holds
(`utils/groups.js#newTrackerGroupCode`, worded by `#newTrackerGroupWords` over
the group's row and `spaceStore#groupOfferWhy`, which gives the spaces gate and
whether the sign-in covers the group's type):

| Code | Why | The toast |
|---|---|---|
| `open` | its admins opened it to anyone | "This group is open to anyone, so a new tracker can’t go in it." |
| `not-added` | it hasn't added the app | "This group hasn’t added [App name] yet, so a new tracker can’t go in it." |
| `spaces-off` | private spaces don't work here (`spaceGate` off) | "Your sign-in doesn’t cover groups yet, so a new tracker can’t go in this one. Sign out and back in to use them." for a sign-in that doesn't cover them yet (`not-granted`, `scope`); "Couldn’t check whether groups work here, so a new tracker can’t go in this one." when the check had no answer; else "Groups aren’t available here yet, so a new tracker can’t go in this one." |
| `not-covered` | the sign-in doesn't cover `hostedGroup` | "Your sign-in doesn’t cover groups on other servers, so a new tracker can’t go in this one." |
| `unknown` | the host's word on it hasn't come in | "This group hasn’t loaded, so a new tracker can’t go in it." |

The screens ask first, so the toast is a backstop. A challenge's join sheet
leaves out A new tracker for this and prints the same line under the choices
(`spacesView#joinCopyLockOf`), adding "None of your trackers in the group can
count for it." and offering only Close when none of yours can count either.
More's Duplicate makes no copy there, since a copy stays where its tracker is
(`settings/MoreSection.jsx#duplicateLockOf` over `spacesView#copyLockOf`, which
asks `writableGroups` and `groupOfferWhy` as the store does): the button stays
in reach and says the same reason in a copy's words, "Its group is open to
anyone, so a copy can’t go in it." (`OPEN_GROUP_COPY`), "Its group hasn’t added
[App name] yet, so a copy can’t go in it.", "Groups aren’t available here yet,
so a copy can’t go in its group." and so on. How you log it's lock note then
leaves out "Duplicate the tracker to start fresh." A tracker of yours already
in such a group reads "Open to anyone", and Log, edits and deletes still go:
the host lets a member write whoever may read, and the log sheet says anyone
can read the entry (decision D-29, the default the code ships with, pending
the owner).

`useGroup(uri)` (`hooks/useGroups.js`) gives a group's page its state:
`confirm` (a link that isn't one of yours: see
[The record-link confirm](#the-record-link-confirm)), `ready`, `invitee` (an
app-made group you can read but haven't joined: Join), `refused` with its code
(`closed-to-members` is the client's own, for an Open Social group that lists
you but refused the read), or `error`.

## The leak rule

A public record that stores a private record's `at://` URI publishes the space,
its type, its key and the fact that the record exists, which is what putting it
in a space was meant to prevent. So a record may name another record only when
both live in the same repo: both public, or both in the same space.
`utils/spaceUri.js#sameRepo(a, b)` is the rule for screens (it takes the
records or `{ space }` objects, never URIs), and
`trackerStore#canReference(dest, uri)` is the store's check before every write
that stores a URI.

Every cross-reference the app writes goes through it:

- **Folders.** A public folder never lists a space tracker or challenge
  (`reachableMembers`), and New tracker offers a folder only to a tracker in
  the same repo (`utils/trackerForm.js`). A group's descriptor folder lives in
  its space, and an edit to a folder is written back where the folder is.
- **Board charts.** A chart is a public `dashboard.widget` naming its tracker,
  so `createWidget` and a chart edit refuse a space tracker. The chart sheet
  lists such a tracker and says why it can't go on the board.
- **Linked milestones.** A project may link only to a tracker it can name
  (`refuseLink`); a link that couldn't be named (written before the check)
  becomes a plain step (`keepReachableLinks`).
- **A copy's `source`.** Duplicate makes the copy where the original is, and
  Track this too on a member's tracker in a group makes it in that group. A
  copy whose repo can't name its `source` is written without it.
- **Challenges.** A participant record goes where its challenge is, and the
  tracker it binds must live there too (`joinChallenge`); joining by clone
  makes the new tracker in the challenge's space.
- **Likes and replies.** A like is a public record, and no space type declares
  likes, so a like on anything in a space is refused. A reply follows its
  subject into a space whose type declares `comment` (a group's notes on a
  challenge are comments in the group) and is refused in the personal space.
  The feed thread offers neither on an entry in a space.
- **Check-ins.** Setups and occurrences are public records, so a check-in never
  asks about a space tracker (`utils/checkin.js#queueFor`), and the store
  leaves one out of a setup and says so.
- **The running clock.** A clock on a space tracker never writes the public
  `to.atpota.tracker.timer` singleton; it stays on this device
  (`trackerStore#isLocalClock`), and the snapshot is written at once when it
  starts, changes or stops, since it lives nowhere else.

The same reasoning gives the other hard stops. Auto-share to Bluesky never
posts for a tracker in a space, whatever its `share` config. Photos go to your
public repo as blobs, readable by CID, so the log sheet offers none on an entry
in a space (`utils/journal.js#spacePhotosWords`). Friends' All feed never
carries a space tracker, Agent access never names one, and records in a space
earn no XP and no badges (`utils/leveling.js`), which also keeps the SQL and JS
totals identical. A tracker in a space is always written `visibility:
'unlisted'`, and so is a reply in one, since no broadcast surface can see
inside it.

**Where a write goes.** A record's destination is read off the parent it already
names (`trackerStore#inferSpace`): an entry carries `tracker`, a participant
`challenge`, a comment `subject`. A record follows its parent into a space only
when that space's type declares the record's collection. A record that is
itself the thing in the space (a tracker, a project's milestone edit, a folder,
a challenge) names no parent, so its writer passes `spaceOf(record)`. A
tracker's place is fixed when it is made: moving one would change its own URI
and every URI pointing at it, so the app doesn't offer it.

**The backstop.** The drain drops, never strips, a public put whose record names
a space URI anywhere inside it (an op queued before a writer learned the rule,
or a writer that forgot), with a toast that the change wasn't saved, and reloads.

## The outbox's space lane

A write into a space rides the same offline-first outbox as a public one. The
op carries a `space` field, the drain sends it with `com.atproto.space.*`
instead of `com.atproto.repo.*`, and the space is part of the coalescing key
(`did::space::collection::rkey`), so the same rkey in your public repo and in a
space never overwrite each other's queued op. Coalescing, retry and the drop on
a permanent 4xx are the same as a public op's.

Space ops drain in a lane of their own, with their own retry wait (5 s,
doubling to 5 min): a space op that fails for now stops only the space ops
behind it, and a public failure never holds up a space write, or the other way
round. Offline, or a lapsed session, stops both.

### Held ops

A space op the session can't send is **held**: kept in the outbox, not dropped,
not counted as pending and not sent again until what held it changes.

| Held as | When | Released by |
|---|---|---|
| `caps` | the op's space type isn't covered by this sign-in; or the host answered `ScopeMissingError`, `InsufficientScope`, `MethodNotImplemented`, `XRPCNotSupported`, `NotImplemented`, a 501, or a 403 "missing required scope" | a change in what the sign-in covers (`spaceTypes`), or a new session |
| `read` | this session's read of the space was refused `scope` or `unsupported` | a new sign-in, or a later read of the space that comes back otherwise |
| `closed` | a put into a group closed to you (deletes still go: they tidy your own copy) | the group no longer reads as closed |

Holds live in memory: a new session starts with none and tries each op
again, and a held op replaced under its key by a newer edit is tried once more.
The sync words say why changes wait (`state/syncStore.js#heldWords`, counted by
reason in `heldWhy`): only a hold a new sign-in can release (`not-granted`, `scope`)
says to sign in again; a closed group says its group isn't open to you; the
others (`env-off`, `refused`, `pds`, `unsupported`) say the changes are waiting
and why.

### Groups not read yet: the unread wait

A cold device never writes into a group someone else runs before it knows the
group still takes it. An op into such a group (not your personal space, not an
app-made group you own) that nothing has read this session waits: unsent,
still counted as pending. After the pass, `spaceStore#confirmSpace` reads the
group once (one small `/spaces/read` of your own `folder` records there,
single-flight per space). `'open'` or a refusal code drains again; no answer, or
a refusal code this build doesn't know, leaves the op waiting on the space
lane's growing wait, so it is never asked in a loop. After every listing the
store also reads each such group you hold records in, two at a time
(`confirmListedGroups`), so a closed one is known before anything is written.

### Closed groups

A group is **closed to you** when its code is one of `not-member`,
`closed-to-members`, `deleted`, `deactivated`, `unknown-host`, `app-refused` or
`version` (`constants/spaces.js#CLOSED_SPACE_CODES`; `spaceStore#isSpaceClosed`).
`scope` and `unsupported` are about this sign-in or a host, not the group, so
writes there wait instead. The code comes from:

- a read's refusal this session, or the refusal this device cached from an
  earlier one (`refusedBySpace`, so a cold launch knows at once);
- your own-records read: the alpha's `SpaceDeleted` (`deleted`),
  `AppNotAuthorized` or `InvalidClientAttestation` (`app-refused`) are noted
  straight away; a `SpaceNotFound`, which doesn't say which, makes the store ask
  the backend through `confirmSpace`, once per run of such loads;
- for an Open Social group, the host's word: it doesn't know the group
  (`unknown-host`), no longer lists you (`not-member`), lists you but the read
  was refused (`closed-to-members`), or switched the group off (`deactivated`).

A read this session that comes back open clears a cached refusal and outweighs
the host's cached word.

A new write into a closed group is refused before anything changes: the action
resolves `CLOSED_REFUSAL` (`{ ok: false, refused: 'closed' }`, or `null` for
actions whose answer is the new record) and toasts why, since your PDS would
take the write but nobody else would ever read it. Deletions still go, and
Stop on a clock already running keeps its session, held in the outbox. The
tracker's page says why in one line and keeps its controls in reach but
switched off; History, the journal and the board's inspector hide an entry's
Edit and Delete there; a challenge in the group offers no Join and no Invite,
and when you count it with a tracker there, its foot offers nothing but Stop on
a clock already running. The page says the group is closed once: in the
standings when their read was refused, else beside the foot, never again in
the notes (`Challenge.jsx`, `Notes.jsx`).
Your personal space is never closed. This is decision D-26, the default the
code ships with, pending the owner (open there: whether deletions should still
go, and whether History should offer an entry's Delete).

What you wrote in a closed group stays in the store for as long as the group is
in your list, marked with its code, so its tracker pages show it locked and
Delete what I wrote can count it. A space that leaves your list takes your
records with it.

### Unreachable marks and cut listings

A space read that fails for now (a 5xx, a timeout, the network) never drops
your private records. The store keeps what it held for each collection that
didn't read whole, marks those records held `unreachable` (shown "May be out of
date"; what you change still goes), and the load stays partial, so the app
doesn't treat the account as loaded. A refusal for good with no closed code (as
in your personal space) is marked the same way; the load stays partial for
the first two such loads in a row and takes the refusal as its answer from the
third (`SPACE_FAIL_LIMIT`), and the records still stay. Keeping them is
decision D-28, the default the code ships with, pending the owner. Under a
definite no from the gates, every space record keeps what this device had and
carries the reason (`env-off`, `not-granted`, `refused`, `pds`, `scope`). A
space whose type this sign-in doesn't cover is never read at all (no refused
calls): its records stay, held `not-granted`, and the load isn't partial.

A listing that stopped at its cap is a read in part. Its records are merged with
what the store held, and that space's entries count as **cut**: a write that
builds on a day the store holds no entry for there is refused (`not-loaded`)
until a load lists the space's entries whole. The snapshot keeps the cut spaces
(`cutScopes`), so a launch from it knows too.

### Delete what I wrote

On a group closed to you (any of the closed codes) whose records the store
still holds, and whose type this sign-in covers (without the grant the clear
would be refused for `scope`), the group page offers **Delete what I wrote**
and says how many records go (`GroupPage.jsx`, `utils/groups.js#isClosedCode`
over `CLOSED_CODES`, a checked copy of `CLOSED_SPACE_CODES`). It works for
every closed code, since it asks nothing of the group's authority or host. It calls
`spaceStore#deleteMyData`: `com.atproto.space.clearRecords` on your repo in that
space, over the network (offline it says it needs a connection).

- While the clear is out, `clearing[space]` is set and the drain sends nothing
  into that space.
- When it comes back, `cleared[space]` is set and the tracker store forgets the
  space (`trackerStore#forgetSpaceRecords`): every op queued into it before the
  clear goes (`outbox.discardSpace`), and so do your records there in the store
  and the snapshot.
- A put into the space that the PDS answered while the clear was out, or whose
  answer was lost, may have landed after the clear's own delete, so the store
  deletes what it wrote again. A load that began before the clear drops that
  space from what it merges.

Your PDS still lists the group afterwards; it lists a space you've written to
for good.

## The record-link confirm

Reading a group tells whoever runs it who you are. So a link into a group that
isn't one of yours (a member's tracker, a check-in, a challenge, the group's
own page) reads nothing until you say to. `spaceStore#spaceLinkState(uri)` is
`'open'` for your personal space, a group you made, one your PDS lists or the
host lists you in, or one you opened this session; `'confirm'` for any other
group; `'wait'` until the store knows your groups (`whenSpacesKnown`, up to
10 s).

On `'confirm'` the screen shows the group's address and
`SPACE_COPY.openUnknown` ("Opening it tells whoever runs the group who you
are.") with Back and Open it (`screens/shared/SpaceLinkConfirm.jsx`, used by
the group page, `RemoteTracker`, Activity and the challenge page). Open it
confirms the group for this session (`confirmSpaceLink`) and reads; focus goes
to the new page's `<main>`. Asking first is decision D-27, the default the code
ships with, pending the owner.

Where spaces don't work on the account, a link into a group never asks: it says
the record can't be opened here. When the spaces check itself got no answer, it
says so and offers Try again or Check again. Signed out, nothing in a space is
read: the `/space/…` permalink isn't a public page
(`app/nav.js#publicPageOf`), so it shows the sign-in.

## What's deferred

- **Photos on space entries.** A photo is a blob in your public repo, shown
  through the unauthenticated `com.atproto.sync.getBlob`. The alpha's
  `com.atproto.space.getBlob` would allow private ones, but the app needs an
  authenticated binary proxy and object URLs first.
- **Charts of space trackers.** A chart is a public record naming its tracker;
  it needs boards that live in the space.
- **XP and badges from space activity.** The levels view sums indexed records,
  and scoring private activity locally would break the SQL and JS parity and
  let a private tracker raise a public level.
- **Incremental sync** (`listRepoOps` and its MACs). Reads list whole
  collections each time.
- **Moving a tracker between repos**, for the URI reason above.
- **Leave**, for the alpha reason above.
- **Joining, leaving or inviting to an Open Social group from the app**, and
  writing as the group (`getGroupAuth`): the group's own site does those.
- **The group host's index methods** (`listSpaceRecords`, `subscribeSpaces`).
- **Client attestation** (`allowedApps`). The app sends none; a space that
  admits only certain apps reads as `app-refused`.
- **Search, feeds and notifications across spaces.** They are AppView
  features, and the AppView can't see permissioned data.

## Checks and the preview harness

- `node scripts/check-spaces.mjs`: the policies and NSIDs, the declarations
  against `SPACE_COLLECTIONS`, `groupKindOf` and `hostedSpaceUri`, the probe's
  answers, `readSpace` throwing on a refusal, the refusal words,
  `writableGroups`, group creation's order and the member list.
- `cd backend && npm run check` runs `backend/scripts/check-spaces.mjs`: the
  did:key and the RFC 9421 signature (verified as the PDS verifies it), the
  audience per method, the credential cache and its single retry, the refusal
  and failure codes, paging, the caps and fair shares, the one-record read,
  the backend's copy of the declarations, the outbound host rules, the proxy's
  allow-list, the group host calls, the scope strings and the sign-in fallback,
  all against fakes.
- `node scripts/preview/shoot.mjs … --spaces [words]` fakes the alpha PDS,
  `/spaces/read`, `/groups/host` and an Open Social host from a fixture, and
  fails a run on a call the real backend would refuse, a `simplespace` call, an
  unfiltered `listSpaces`, or a public record naming a space. Its words and
  shortcuts are in [scripts/preview/README.md](../scripts/preview/README.md).
