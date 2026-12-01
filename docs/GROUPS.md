# Atmosphere Groups

Support for [Atmosphere Groups](https://www.atmospheregroups.org/), the open
spec for groups on atproto: a group is an **account of its own** (a DID) on a
**group host**, with permissioned spaces under it, so it keeps its name,
members and roles in every app that supports the spec. The app speaks the
spec's `org.atgrp.*` lexicons as the site published them on 2026-12-01 (spec
commit `0885261`), and was checked against
[group-host](https://github.com/bluesky-social/group-host) at `654f347`.

**The spec is in beta**, and so are the [spaces](SPACES.md) it builds on. Parts
of both may still change; this file says where the app leans on something
that isn't settled. Read SPACES.md first: everything here sits on it.

The app has two kinds of group, side by side (owner decision D-24):

| | A group of its own (this file) | A private group on your account (SPACES.md) |
| --- | --- | --- |
| Whose DID | the group's | yours |
| Where it lives | a group host | your PDS |
| Members | memberships and roles (`org.atgrp.*`) | a member list (`com.atproto.memberspace`) |
| Other apps | any app that supports the spec shows it | only apps that read this app's records |
| Joining | its join policy: open, ask, or invite only | the owner adds you |
| Leaving | `leaveGroup` | no call for it (design spec §10, note 23) |

Both keep the app's own records (trackers, entries, challenges) in a space of
the same type, `to.atpota.tracker.group`. For a group of its own that space
sits under the group's DID with an `org.atgrp.policy` granting the `member`
role read and write, so every member's trackers and challenges sync to the
others.

## Turning it on

Three things, all needed:

1. **`ENABLE_SPACES=true`** on the backend, and a PDS that serves the Spaces
   beta (SPACES.md "Turning it on").
2. **`ENABLE_GROUPS=true`** on the backend. It adds the member-side scopes to
   sign-in (below), declares the group-session scopes in the client metadata,
   and turns on `/groups/*`. People signed in before it was on keep their old
   grant: the Groups section says to sign out and in again
   (`/oauth/session`'s `capabilities.groupGrant`).
3. **`GROUP_HOST_URL`** (optional): the group host New group starts groups
   on, for instance your own deploy of group-host. Without it people can
   still join and run groups on any host; the app just starts none. The host
   must let your users start groups (group-host's own settings decide who may).

Group sessions redirect to `/groups/callback` beside the main callback
(`OAUTH_GROUP_REDIRECT_URI` overrides it); it is in the client metadata's
`redirect_uris` while groups are on.

## The two sessions

Everything the app does in a group is one of two things, never mixed.

**As the person**, with their ordinary sign-in at their own PDS. The scopes
are what the spec's `org.atgrp.authParticipate` permission set holds, spelled
out one by one rather than as `include:org.atgrp.authParticipate`, since a PDS
that can't read that set's lexicon would refuse the include (group-host's join
example says as much):

```
space:org.atgrp.meta?authority=*&skey=self&action=read
space:org.atgrp.members?authority=*&skey=self&collection=org.atgrp.confirmation
space:org.atgrp.inbox?skey=self&action=read&manage=create
rpc:org.atgrp.requestJoin?aud=*  rpc:org.atgrp.cancelJoinRequest?aud=*
rpc:org.atgrp.leaveGroup?aud=*   rpc:org.atgrp.internal.createGroup?aud=*
rpc:org.atgrp.internal.getJoinRequest?aud=*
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
space:to.atpota.tracker.group?action=read&manage=create&manage=update&manage=delete
blob:image/*
```

The admin set is an upper bound: the host keeps the parts the person's roles
grant, so a pace setter who approves gets a pace setter's session. This is
the "per-person sessions" model (owner decision D-24): the host, not this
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
given back at once and the page says so. A host that doesn't name the member
can't be checked this way.

## What a person can do

| | How |
| --- | --- |
| See their groups | `com.atproto.space.listSpaces` with `spaceType=org.atgrp.members`: a group whose members space holds their repo (their confirmation) |
| See invites | their inbox, `at:space/<them>/org.atgrp.inbox/self`, a memberspace with `publicWrite` (any group may write, only they read), made once at sign-in; the invites are records in each group's repo there, read with a credential for their own space |
| Open a group | by handle or DID (Join a group, or a link): its `about` and `config` from the meta space, its roster from the members space |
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
| Roles | rewrite a member's membership; only roles in the person's `canAssign` union, and `member` always stays (group-host refuses a membership without it) |
| Remove | delete the membership (only for a member whose every role the person may assign) |
| Set up tracking | `com.atproto.space.createSpace` of type `to.atpota.tracker.group` with an `org.atgrp.policy`; the host lists it in the index |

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
- **Names.** The reference host at opensocial.fyi publishes its own versions
  under `fyi.opensocial.*`, which differ in places. The app speaks only
  `org.atgrp.*`; a group on such a host won't read here.

## The picture

A group's `about.avatar` is a blob in its meta space, not in a public repo,
so there's no public URL to link to. `GET /groups/blob` reads it with the
person's space credential (`com.atproto.space.getBlob`) and hands back the
bytes, which the page shows as an object URL.

## Left out (owner decision D-24, or not settled)

- **Moderation in the app.** No report to a group, no moderator queue, no
  labels written. The app does respect a group's `!takedown` labels: the
  backend's space reads drop a record, or an author, the authority took down
  in that space (SPACES.md).
- **Editing roles themselves** (making one, changing its permissions or
  `canAssign`), rules, and space policies. The host's console does these.
- **A list of invites sent**, and revoking one later. The host keeps one
  (`org.atgrp.internal.listInvites`), outside the spec.
- **Discovery.** A group may publish an `org.atgrp.declaration` on the
  firehose; the Jetstream consumer doesn't index it, so there's no "find
  groups". People open a group by its handle or a link.
- **Notifications** for an invite or a request: none yet (the AppView can't
  see permissioned data). The inbox is read when Groups opens.
- **Private-meta groups' names before you join**: a group whose meta space
  only its members read shows its handle, and says only members see the rest.

## Where it lives

- Backend: `lib/config.js` (the flags and scopes), `lib/group-oauth.js` (the
  per-person group sessions), `api/groups/[action].js` (`/groups/*`),
  `lib/spaces.js` (the credentialed reads, the takedown filter);
  `scripts/check-groups.mjs`.
- Frontend: `constants/groups.js`, `utils/atgroups.js` (pure, asserted by
  `scripts/check-atgroups.mjs`), `services/groupService.js`,
  `state/groupStore.js`, `hooks/useAtGroups.js`; the screens
  `screens/groups/AtGroupPage.jsx`, `AtGroupsSection.jsx` and
  `NewAtGroupForm.jsx`, with New group (`NewGroup.jsx`) asking which kind and
  Start something together offering a group's tracker space.
- The harness: `--groups` (a fake group host with two groups and an invite,
  `scripts/preview/groups.mjs`), `--group-session`, and the shortcuts
  `group:longrun` and `group:walkers`.
