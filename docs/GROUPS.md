# Atmosphere Groups

Support for [Atmosphere Groups](https://www.atmospheregroups.org/), the open
spec for groups on atproto: a group is an **account of its own** (a DID) on a
**group host**, with permissioned spaces under it, so it keeps its name,
members and roles in every app that supports the spec. The app speaks the
spec's `org.atgrp.*` lexicons as the site published them on 2026-12-01 (spec
commit `0885261`), and was checked against
[group-host](https://github.com/bluesky-social/group-host) at `654f347`.

**The spec is in beta**; the [spaces](SPACES.md) it builds on launched in
December 2026. Parts of both may still change; this file says where the app
leans on something that isn't settled. Read SPACES.md first: everything here
sits on it. The scopes, records and methods below were compared with what
`atgrp.org` had published on 2026-12-27, and matched.

The app has two kinds of group, side by side (owner decision D-34). On screen only
the first is called a group; the second is a **circle** (D-84, `utils/groupKind.js`).
The code, the records and these docs also call a circle a private group.

| | A group (this file) | A circle, on your account (SPACES.md) |
| --- | --- | --- |
| Whose DID | the group's | yours |
| Where it lives | a group host | your PDS |
| Members | memberships and roles (`org.atgrp.*`) | a member list (`com.atproto.memberspace`) |
| Other apps | any app that supports the spec shows it | only apps that read this app's records |
| Joining | its join policy: open, ask, or invite only | the owner adds you |
| Leaving | `leaveGroup` | no call for it (design spec §10, note 23) |

Both keep the app's own records (trackers, entries, challenges) in a space of
the same type, `app.ethogram.group`. For a group of its own that space
sits under the group's DID with an `org.atgrp.policy` granting the `member`
role read and write, so every member's trackers and challenges sync to the
others.

## Turning it on

Three things, all needed:

1. **`ENABLE_SPACES=true`** on the backend, and a PDS that serves spaces
   (SPACES.md "Turning it on").
2. **`ENABLE_GROUPS=true`** on the backend. It adds the member-side scopes to
   sign-in (below), declares the group-session scopes in the client metadata,
   and turns on `/groups/*`. People signed in before it was on keep their old
   grant: the Groups section says to sign out and in again
   (`/oauth/session`'s `capabilities.groupGrant`).
3. **`GROUP_HOST_URL`** (optional): the group host New group starts groups
   on, for instance your own deploy of group-host. Without it people can
   still join and run groups on any host; the app just starts none. The host
   must let your users start groups (group-host's own settings decide who may).
   `group-host/README.md` is how to run one of our own, at
   `groups.ethogram.app` with groups at `<name>.ethogram.app`. That host is
   installed (2026-12-31) and is the one production names, so New group
   starts groups there; its first group is `community.ethogram.app`. What a
   group there may not be called is ours to say ("Names under our domain",
   below), and so is who may start one: that needs `sql/041_group_starts.sql`,
   without which the backend refuses every new group ("Who may start a
   group").

Two more pieces are optional and light up on their own once their parts are
there:

- **Invites by push** (see Notifications): the reminder push keys
  (`docs/design/reminders.md`), Supabase with `sql/029_group_notify.sql`, and
  a `BASE_URL` on `https://` that people's PDSes can reach.
- **Find a group** (see Finding groups): the AppView with
  `sql/030_group_declarations.sql` and the Jetstream consumer indexing
  `org.atgrp.declaration`.

`sql/031_groups_account_deletion.sql` goes in after both, and after 028.
Account deletion then knows the two tables, and the daily sweep knows that a
group's session belongs to the person who made it. **Don't schedule
`trackerapp_sweep_sessions` with groups on until 031 is in**: 028's takes every
group session for a leftover. Running 028 again undoes 031, so run 031 again
after it, and then `sql/032_bluesky_graph.sql` once that is in: 031 undoes it.
Until 029 is in, invites by push stay off (`no_table`) and everything else
works.

Group sessions redirect to `/groups/callback` beside the main callback
(`OAUTH_GROUP_REDIRECT_URI` overrides it); it is in the client metadata's
`redirect_uris` while groups are on. From there the browser goes on to where
the sign-in was asked for: a page of the frontend, or one of the iOS app's own
addresses, listed exactly (`NATIVE_HTTPS_REDIRECTS`, `NATIVE_REDIRECT_URIS`;
`backend/README.md`, "Native app sign-in"). Nothing else needs setting for the
app.

## The two sessions

Everything the app does in a group is one of two things, never mixed.

**As the person**, with their ordinary sign-in at their own PDS. Sign-in asks
for the spec's published permission set, which a consent page shows as one
line, and two grants the set doesn't hold: listing the groups you're in (a host
answers `listSpaces` only to a grant that covers any key), and the group host's
own methods (`org.atgrp.internal.*`, "Host-specific" below):

```
include:org.atgrp.authParticipate
space:org.atgrp.members?authority=*&action=read_self
rpc?lxm=org.atgrp.internal.createGroup&lxm=…&aud=*
```

A PDS that can't look the set up refuses the whole request, so the sign-in is
asked again with the set spelled out (`backend/lib/config.js`,
`PARTICIPATE_SCOPES`; `api/oauth/login.js`):

```
space:org.atgrp.meta?authority=*&skey=self&action=read
space:org.atgrp.members?authority=*&skey=self&collection=org.atgrp.confirmation
space:org.atgrp.inbox?skey=self&action=read&manage=create
rpc?lxm=org.atgrp.requestJoin&lxm=org.atgrp.cancelJoinRequest&lxm=org.atgrp.leaveGroup&aud=*
```

With these the app reads a group's profile and roster (through the backend's
credentialed `/spaces/read`, as SPACES.md describes), makes the person's
inbox, writes and deletes their `org.atgrp.confirmation`, and calls the
group's host as them. Those calls go through the person's own PDS with an
`atproto-proxy: <host's DID>#atgrp` header, so their PDS signs them (service
auth); the host's DID is what its `describeServer` says.

**As the group**, with a per-person OAuth session for the group account. The
group's DID document names its host as its PDS, and the host is the group's
OAuth server: the app runs ordinary atproto OAuth against it, the host sends
the browser to its console, the person signs in there as themselves and
approves, and the app gets a session for the group narrowed to what that
person's roles allow (spec §6; group-host `docs/design/signing-in.md`). The
app asks for:

```
atproto
include:org.atgrp.authManageAdmin
space:app.ethogram.group?action=read&manage=create&manage=update&manage=delete
repo:org.atgrp.declaration
blob:image/*
```

(`repo:org.atgrp.declaration` is for Who can find it, the one write to the
group's public repo; see Finding groups.)

The admin set is an upper bound: the host keeps the parts the person's roles
grant, so a pace setter who approves gets a pace setter's session. This is
the "per-person sessions" model (owner decision D-34): the host, not this
app, decides what each person may do as the group, at every write.

`backend/lib/group-oauth.js` keeps these sessions apart from sign-in. The
OAuth client keys a session by the account it's for, and every person who
runs a group would get a session whose account is the same group DID, so one
client would overwrite one person's session with another's (and its in-flight
dedup could hand one person's session to another). Each person gets a client
of their own whose store keys are `group:<person DID>::<group DID>`, in the
same table as sign-in sessions; the callback learns whose flow it is from a
note written beside the library's state (`group-owner:<state>`).

The callback also checks **who approved**. The host names the approving
member beside the tokens (`member`), which the OAuth client doesn't keep, so
a fetch wrapper reads it. Without the check, someone could start a group
sign-in, send you the host's approval link, and hold a session your roles
granted. A session approved by anyone but the person who started the flow is
given back at once and the page says so. So is one from a host that doesn't
name the member: it can't be told from someone else's, so an app can't be
signed in as a group there.

**The way back** says only how it went: `group-signin=done` and `group`, or
`group-signin=failed` and `error`, never a session. The address it goes to is
checked when the sign-in starts and again when it ends, and one that isn't
listed is the frontend. A denial goes back to the page or the app that asked. A
sign-in whose state is gone (expired, or already used) can't say where it came
from and lands on the frontend's root, and so does one of the web's that fails
in any other way. Any page or app can forge a return, so the iOS app believes
only `/groups/session`. The same return asked for twice (a reload, a navigation
the phone sends again) ends as the first did: for five minutes the way back and
the group are kept beside the spent state (`group-return:<state>`), and no
session. Nothing it brings lets anyone in, so the app's custom
scheme forces no consent page here, as it does at the main sign-in.

## What a person can do

| | How |
| --- | --- |
| See their groups | `com.atproto.space.listSpaces` with `spaceType=org.atgrp.members`: a group whose members space holds their repo (their confirmation) |
| See invites | their inbox, `at:space/<them>/org.atgrp.inbox/self`, a memberspace with `publicWrite` (any group may write, only they read), made once at sign-in; the invites are records in each group's repo there, read with a credential for their own space |
| Open a group | by handle or DID (Join a group, or a link): its `about` and `config` from the meta space, its roster from the members space (what the group wrote, and each member's confirmation from their own host) |
| Join | `org.atgrp.requestJoin`, with an invite's URI when there is one. Admitted: the app writes the confirmation at once. Waiting: noted on this device, and checked again with group-host's `getJoinRequest` when the page opens |
| Withdraw a request | `org.atgrp.cancelJoinRequest` |
| Confirm | a membership the group wrote without a confirmation (let in by an admin) shows Confirm |
| Leave | `org.atgrp.leaveGroup` (the host deletes the membership), then the confirmation goes |
| Challenges | the group's tracker space, found through its space index (`org.atgrp.space` records); a challenge there is made, joined and scored exactly as in a friends group, from members' repos |

And as the group, where their roles allow (`utils/atgroups.js#abilitiesOf`
reads the roles the way the host does, to offer what is likely to work; the
host has the last word, and a refusal says "Your roles in the group don't
allow that"):

| | Record or method |
| --- | --- |
| Edit name, about, website, picture | `org.atgrp.about` in meta (the picture uploaded as the group) |
| Who can join | `org.atgrp.config` in meta (`open`, `approval`, `invite`) |
| Requests | `org.atgrp.listJoinRequests`; let in = write the requester's `org.atgrp.membership`; turn down = `org.atgrp.denyJoinRequest` |
| Invite | an `org.atgrp.invite` in the invitee's inbox, written as the group |
| Give and take roles | rewrite a member's membership; only roles in the person's `canAssign` union, and `member` always stays (group-host refuses a membership without it) |
| Remove | delete the membership (only for a member whose every role the person may assign) |
| Make, change and remove roles | `org.atgrp.role` in members, keyed by the role id (`roleIdFrom`: "Pace setter" is `pace-setter`). The editor names the spec's four permission sets and four narrow grants (`ROLE_CAPABILITIES`); any other permission a role holds is kept as it is. What the person may offer comes from group-host's `getGroup` (`viewer.grantable`) where it answers, else from their own roles; the host refuses anything more (nobody gives more than they hold). A role still held, and `member`, can't go |
| Rules | `org.atgrp.rule` in members (TID keys, an `order`); add, edit, remove, and change the order (moved on the device, then one save that reads before each write and rewrites only the orders that change) |
| Who can see it | the meta space's policy: `publicRead` on or off (`com.atproto.space.getSpace`, `updateSpace`) |
| Who takes part in tracking | the tracker space's policy: which roles read and write; only the roles put in or taken out change, and every other grant is kept as it is |
| Who can find it | the group's `org.atgrp.declaration` in its **public** repo (spec §8), put or deleted (see Finding groups) |
| Set up tracking | `com.atproto.space.createSpace` of type `app.ethogram.group` with an `org.atgrp.policy`; the host lists it in the index |
| Invites waiting, Take back | group-host's `org.atgrp.internal.listInvites`; taking one back deletes the invite in the person's inbox |
| Delete the group | group-host's `org.atgrp.internal.deleteGroup`, admins only |

**Several people may run a group**, and its records are written whole. So each
write reads the record again first, from the group's own repo alone (a member's
slow host never holds it up; a picture goes up before the read), and puts only
what was changed since it was shown over it. Something that has gone is not
made again: nothing is sent, and the app says so. So is what can't be meant any
more: a role name taken since, a role someone has by now, a request that went,
a policy that leaves nobody taking part. Fields the app doesn't know go back as
they were. One more save landing between the read and the write would still win.

A person turns down an invite with Turn down: group-host's
`org.atgrp.internal.declineInvite` where the host has it, and this device
remembers either way, so the invite stays gone.

At launch the app reads each group's own repo and the person's own
confirmation, two hosts for each group whatever its size. The other members'
confirmations are on as many hosts as the group has members on, so they are
read when Groups or the group's page shows them, and until then the app says
of nobody that they haven't confirmed.

## Host-specific, not the spec

- **Starting a group.** The spec (§7) says an app starts one with OAuth and
  `prompt=create` at the host. group-host doesn't take that: it uses
  `prompt=create` only when signing a person up at a PDS. It starts groups
  through its own `org.atgrp.internal.createGroup` (service auth from the
  founder's PDS, the way its `atgrp` command does) or `provisionGroup` (only
  for apps it allow-lists). The app calls `createGroup`, then signs the
  founder in as the group when they set up tracking. Another host may answer
  differently; the error says so in words.
- **A waiting request.** The spec has no "get my request"; the app asks
  group-host's `org.atgrp.internal.getJoinRequest` and reads any failure as
  "not known", never as "no request".
- **The rest of group-host's own methods** the app uses: `getGroup` (what the
  caller may give, `viewer.grantable`), `listInvites`, `declineInvite`,
  `deleteGroup` and `getActorInvites` (invites waiting at this app's own
  host, for an invite sent before your inbox existed). Each is optional:
  elsewhere the app falls back to the person's own roles, or leaves the
  control out.
- **Names.** The reference host at opensocial.fyi publishes its own versions
  under `fyi.opensocial.*`, which differ in places. The app speaks only
  `org.atgrp.*`; a group on such a host won't read here.

## Names under our domain

A group started on our own host gets an address under `ethogram.app`, so an
offensive one, or one that passes for a bank or for us, would be ours (D-48).
`group-host/names.cjs` holds the rules for the address and for the group's
name; `group-host/README.md`, "Names nobody may take", says what they refuse
and how to change them. They are read twice:

- **On the droplet**, by a gate in front of the host (`group-host/gate.cjs`),
  for every app that calls it, with a limit of five new groups a day for one
  person.
- **In our backend**, from a copy (`backend/lib/group-names.js`):
  `/groups/rpc` before it starts a group, and `/groups/act` before it writes a
  group's `org.atgrp.about`, when the group is on `GROUP_HOST_URL`'s host. A
  group on another host is named by that host's rules, not ours.

A refusal is `InvalidHandle` for the address and `NameNotAllowed` for the
name, and New group says so at that field and goes to it
(`utils/atgroups.js#groupErrorWords`, `addressAnswerOf`). The gate answers other apps with
`InvalidHandle` and `InvalidRequest`, which the host's console shows as they
are, and says an address it would refuse isn't free (`checkAddress`).

**Asked as it is typed** (D-83). `GET /groups/address?handle=` answers a signed-in
person `{ state }`: `free`, `taken` or `refused`. What the rules refuse is answered
here, without the host. The rest is the host's `checkAddress`. Anything else, a host
that is down included, is an error and never a no.

**Names kept for us, for an admin of ours** (D-83). Someone who may change People with
full access (D-55) may start a group with an address or a name that is refused only as
`official`: one that passes for us or for an official page. `lib/group-names.js` takes
`{ ours: true }` for it; what is offensive, in another alphabet, or one of `IN_USE`'s
(an address that leads somewhere of ours) stays refused. `lib/access.js#isAdminNow` is
asked only when such a name comes up, and a read that failed starts nothing (503
`GROUP_ROOM_READ_FAILED`). Three things to know:

- **The gate goes by its own list**, the operators in `GROUP_HOST_ADMINS` on the
  droplet. An admin who isn't one is refused there, which comes back as 403
  `NotOperator` with words that say which settings decide it.
- **The gate calls every kept address unavailable**, whoever asks, so whether one of
  those is really taken is asked by `com.atproto.identity.resolveHandle` instead. The
  answer carries `kept: true`, and only an admin ever sees it.
- **Only a start.** `/groups/act` holds a group's `org.atgrp.about` to the rules
  whoever asks, as the gate does. A group of ours with an official name needs its DID
  in `OWN_GROUPS` (`names.cjs`, both copies, and the gate restarted) before its
  details can be saved.

## Who may start a group

On our own host (D-73). It keeps somebody from making groups there at will,
and it is something support gives.

| | How many at a time | When |
| --- | --- | --- |
| Without support | 1 | once they have logged on 7 different days |
| Supporting, Anisota's members and full access given by hand (D-55) included | 5 | at once |

Joining a group is never asked about, nor is a private group on one's own
account, which isn't on the host. The numbers are the backend's: `GROUP_DAYS`,
`FREE_GROUPS`, `SUPPORTER_GROUPS`.

**What a day is.** A day on which a log of theirs first reached our index
(`first_seen_at`, sql/041), by our clock, in UTC. Never the date in the record
and never XP, which are whatever their writer says: a made-up year of logs can
be written in a minute and is one day here. Logs in a private space never
reach the index, so they don't count, and New group says so to someone who
keeps trackers in one. Nothing reached the index before 2026-12-29 but by the
consumer's backfill, which counts as the one day it ran.

**What counts as having one.** A group they started that is still on the host:
switched off and taken down count, deleted doesn't. When someone is at their
most, the host is asked (`com.atproto.sync.getRepoStatus`) which are still
there, and the ones that are gone are forgotten. So:

- Handing a group to someone else doesn't free the place. Nor does moving one
  to another host, which leaves it here switched off, until it is deleted
  here.
- When support ends, every group goes on as it was. They can't start another
  until they have none left.
- Deleting your data forgets which groups you started. A group you run stays,
  as D-32 has it.

**Where it is asked.** `backend/lib/group-room.js` is the one place that
decides. Three ask it:

- **The gate** in front of the host (`group-host/gate.cjs`), for the host's
  console and every other app, and for ours too, since all five ways a group
  can get onto the host go through it: a new one, one an app starts as the
  person, an account imported, a move, and a group received from another host.
  It asks `POST /groups/gate` with a secret the two share
  (`GROUP_GATE_SECRET`). Before that it has the host itself say who is
  calling, so nobody can spend someone else's place or learn from the answer
  whether they support the app. Afterwards it tells us which group was made.
  Without an answer no group is started.
- **`POST /groups/rpc`**, before it starts a group from our app
  (`NoGroupRoom`, 403).
- **`GET /groups/room`**, which New group asks each time it opens, to show how
  far along someone is in place of the form (`utils/groupRoom.js`).

`trackerapp_group_starts` keeps who started each group, and when. Only the
backend reads it.

**What it leaves open.** Seven days on several accounts is still several
groups: it makes them slow, not impossible. What is made anyway is taken down
("Running it" in `group-host/README.md`), and an account a moderator stopped
(D-66) can't start another. The gate holds a group it couldn't tell us about in
memory and tries each minute, so one made just before the gate is restarted,
while our server is down, isn't counted.

**Why not the host's invite codes.** `GROUP_HOST_INVITE_REQUIRED` only says who
is a founder: for good, with as many groups as they like, and by a code our app
has no field for. It can't count, and it can't tell a supporter.

## The picture

A group's `about.avatar` is a blob in its meta space, not in a public repo,
so there's no public URL to link to. `GET /groups/blob` reads it with the
person's space credential (`com.atproto.space.getBlob`) and hands back the
bytes, which the page shows as an object URL.

## Notifications

A group's records are in spaces, which never reach the firehose, so the
AppView can't notify anyone about them. Two routes instead:

**In the app.** The Notifications page lists three kinds of row beside the
AppView's (`utils/atgroups.js#groupNotifications`, merged in
`state/notificationStore.js`): a group invited you (from your inbox and the
host's list), a group let you in (noticed when a request you sent from this
device turns into a membership), and people waiting to join a group you let
people in to (read for up to five such groups while you're signed in as
them). They count toward the unread badge, need no AppView, and are read each
time the groups refresh (sign-in, opening Groups).

**By push, for invites** (`backend/lib/space-notify.js`, `sql/029`). An
app can register an endpoint for a space's updates:
`authorizeSpaceSync` with `notify: { endpoint, token }`. At sign-in the app
asks the backend (`POST /groups/notify`) to register for your inbox. Your PDS
checks the endpoint first (`/xrpc/com.atproto.space.confirmRegistration`,
which echoes the challenge only for a token we issued for that space), and
then calls `/xrpc/com.atproto.space.notifySpaceUpdate` when a group writes an
invite there. The backend sends a push to your browsers that have one
("A group invited you to join", with the group's handle), opening Groups.

What to know about it:

- **Untested against a real PDS.** The notify methods are new.
  The code follows the lexicons (and `backend/scripts/check-groups.mjs` plays
  the PDS's side), but no PDS has called it yet.
- **It reaches only browsers with a push subscription**, which today means a
  device with a check-in reminder on (sql/024). A separate switch for group
  invites is left for later.
- A registration lasts as long as the credential it came with. After that
  the PDS sends `registrationExpired` in place of the next update, which
  still means something was written: the backend pushes and registers again
  with your stored session. Sign-out deletes the registration.
- The push can't say what the invite says: the update names the writer, not
  the record. The app reads the inbox when you open it.

Waiting requests and being let in have no push: the first is kept privately
by the host (no space to register for), the second lands in the group's
members space, where an app would need a registration per group.

## Finding groups

A group that wants to be found publishes an empty `org.atgrp.declaration`
record at `self` in its **public** repo (spec §8). It is on the firehose, so
the Jetstream consumer indexes every one it sees, from any host, into
`trackerapp_group_declarations` (`sql/030`). Groups and challenges shows Find
a group under your groups: the newest declarations, each group's name and
about read from its meta space, less the groups you're in, the ones that
invited you and accounts you blocked. A group whose meta space only members
read never gets a profile, so it stays out. The list shows only once it came
back with groups in it: it is a way in, never a claim there are none (and it
is dark until the consumer deploys).

An admin lists or unlists their group with Run the group's Who can find it.
That writes to the group's public repo, which the app otherwise never does:
`/groups/act` allows `com.atproto.repo.getRecord`, `putRecord` and
`deleteRecord` only for `org.atgrp.declaration/self` in the group's own repo,
and the group session asks for `repo:org.atgrp.declaration`. Whether a host
grants that to a person's group session isn't settled anywhere: group-host
narrows a session to the person's roles, and its roles are written in `space:`
and `include:` terms. A host that refuses says so in words. A group session
made before this scope was asked for doesn't hold it: signing out as the group
and in again asks afresh.

## Left out (owner decision D-34, or not settled)

- **Moderation in the app.** No report to a group: Report the group, on its
  page, goes to this app's moderators, about the group's account. No moderator
  queue, no labels written. The app does respect a group's `!takedown` labels: the
  backend's space reads drop a record, or an author, the authority took down
  in that space (SPACES.md). A role can still be given the spec's
  `authModerate` set, for the host's own tools.
- **Reporting a group** from its page. The reports the app keeps
  (`docs/MODERATION.md`) take any account's DID, a group's too, but no screen
  offers it yet.
- **Labelers**: a group's `org.atgrp.labeler` record isn't read or written.
- **Searching groups** by name: Find a group lists the newest declarations;
  there's no search over them yet.
- **Pushes for requests and admissions** (see Notifications).
- **Private-meta groups' names before you join**: a group whose meta space
  only its members read shows its handle, and says only members see the rest.

## Looking after our own host

Settings → Admin has Groups we host (`/settings/groups`, D-70) for a moderator or an
admin: which groups are on the host we run and how many people are in each. It
never says who: the host counts for itself and sends our server the figures
alone (`group-host/README.md`, "Counting the groups"), and a group's name is read
from the group, as anyone may, only where it lets anyone. It acts on nothing.

`capabilities.hostsGroups` in `/oauth/session` says the host is ours
(`backend/lib/group-census.js#isOurHost`: under the app's own domain, or one whose
key we hold). With `GROUP_HOST_URL` naming somebody else's host there is no row
and the endpoint answers `NO_HOST`.

## Where it lives

- Backend: `lib/config.js` (the flags and scopes), `lib/group-oauth.js` (the
  per-person group sessions), `api/groups/[action].js` (`/groups/*`),
  `lib/spaces.js` (the credentialed reads, the takedown filter),
  `lib/space-notify.js` and `api/space-notify.js` (served at `/xrpc/*`: invites by push),
  `lib/group-names.js` (a copy of `group-host/names.cjs`),
  `lib/group-room.js` (who may start a group); `lib/group-census.js` and
  `api/admin/groups.js` (Groups we host); `scripts/check-groups.mjs`,
  `scripts/check-group-room.mjs`, and `scripts/check-group-names.mjs` and
  `check-group-census.mjs` at the root.
- SQL: `029_group_notify.sql` (private: the inbox registrations),
  `030_group_declarations.sql` (public: the declarations the consumer
  indexes), `031_groups_account_deletion.sql` (account deletion and the sweep
  know both, and the group sessions), `041_group_starts.sql` (private: who
  started which group here, and the day each log first came). The consumer's registry entry is in
  `jetstream-consumer/src/collections.js`.
- Frontend: `constants/groups.js`, `utils/atgroups.js` (pure, asserted by
  `scripts/check-atgroups.mjs`), `services/groupService.js`,
  `state/groupStore.js`, `hooks/useAtGroups.js`; the screens
  `screens/groups/AtGroupPage.jsx`, `AtGroupsSection.jsx` and
  `NewAtGroupForm.jsx`, and `GroupAdminSheets.jsx` (roles, rules, who can
  see and find it, who takes part, invites waiting, delete), with
  `GroupMembers.jsx` (everyone in a group of either kind, searched; a group's
  page shows five: `utils/groupMembers.js`, `members.jsx`),
  `GroupRequests.jsx` (everyone waiting to join, for whoever lets people in;
  its page shows three: `requests.jsx`) and New group
  (`NewGroup.jsx`) asking which kind and Start something together offering a
  group's tracker space. Notifications draws the group rows
  (`screens/notifications/Notifications.jsx`).
- The harness: `--groups` (a fake group host with two groups and an invite, two
  more that only declared themselves, and Tuesday Track Club, which asks people
  in and is opened by its handle, `track.groups.test`:
  `scripts/preview/groups.mjs`), `--group-session`, `--group-members <n>` (a
  long list of people in Long Run), `--group-requests <n>` (n people waiting
  to join it, signed in as the group), `--hosted-groups <mode>` (the groups on
  our own host, for an admin or a moderator), and the shortcuts
  `group:longrun` and `group:walkers`.
  With `--social` too, the fake AppView indexes the declarations, so Find a
  group shows Lido Early Swimmers (Members Only Rowing keeps its profile to
  members and stays out).
