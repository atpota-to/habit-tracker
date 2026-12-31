# The group host

Everything needed to run our own [group-host](https://github.com/bluesky-social/group-host)
on a droplet, so New group in the app starts an Atmosphere Group that lives with us and has
an address under our domain: `runclub.ethogram.app`. `docs/GROUPS.md` says how the app uses
a group host; this file is how to run one.

**Status (2026-12-31): live.** The host runs on a droplet of its own (`ethogram-groups`,
162.243.106.183, DigitalOcean NYC2) and answers at `https://groups.ethogram.app`; the
`groups` and `*` records of `ethogram.app` point at it. Its first group,
`community.ethogram.app`, was started in the console that day, and the app's New group
starts groups here since then (`GROUP_HOST_URL` on the backend). "What was checked" at the
end says what has and hasn't been run.

group-host is Bluesky's server for the Atmosphere Groups spec, in beta, pinned here at
release 0.16.0. Nothing of it is copied into this repository: the droplet pulls its published
image and fetches its compose file at the pinned release. What is here is ours.

| File | What it is |
| --- | --- |
| `env.example` | the settings, copied to `.env` on the droplet and filled in |
| `docker-compose.override.yml` | adds the proxy to group-host's own compose file |
| `Caddyfile` | the proxy's routes and certificates |
| `setup.sh` | installs everything on a fresh droplet; safe to run again |
| `upgrade.sh` | moves to another release |
| `backup.sh`, `group-host-backup.*` | the daily snapshot and its timer |
| `common.sh` | what the three scripts share |

## The names

Two names, both hard to change once a group exists.

- **`groups.ethogram.app`** is the host. Its console is there (where people run a group and
  approve an app signing in as one), it is each group's PDS and OAuth server, and its own DID
  is `did:web:groups.ethogram.app`. Every group's DID document names it. Moving it later
  means stopping the host and running `group-host move-host`, which rewrites every group's
  document in the PLC directory.
- **`.ethogram.app`** is the handle domain. A group's first handle is one label under it, and
  the host keeps that as the group's address for as long as the group is here.

### Groups under the app's own domain

A group's address is a sibling of `ethogram.app` and `api.ethogram.app`, on the same
registrable domain. Bluesky keeps people's handles on `bsky.social` and its app on `bsky.app`
partly to avoid this. What makes it acceptable here:

- At a group's address the host answers only `/.well-known/` and `/xrpc/`, sends `/` to the
  group's page in the console, and gives a 404 for anything else. No page a member wrote is
  served there.
- Files are served with `nosniff` and `Content-Security-Policy: default-src 'none'; sandbox`
  (group-host `blobs.rs`), so a browser runs nothing in them.
- The app keeps its session in `localStorage`, which belongs to one origin, and the backend
  takes a bearer token. Neither reads a cookie.

One rule follows, for as long as groups live under this domain: **nothing of ours sets a
cookie for `.ethogram.app`, or trusts an origin because it ends in `.ethogram.app`.** A group
admin can give their group a site of their own only if we add a block for it to the
Caddyfile, and that page could then read such a cookie.

The other cost is names. `GROUP_HOST_RESERVED_ADDRESSES` in `env.example` holds back about
125 labels: the ones in use (`www`, `api`, `groups`), one with a lexicon's record beneath it
(`dashboard`, below), and names that would pass for the app (`login`, `support`, `admin`).
Add to it before making a new subdomain. A group that already has an address keeps it.

## What runs where

One droplet, three containers, nothing else on its web ports.

```
                         ┌──────────────────── droplet ────────────────────┐
 groups.ethogram.app ───▶│ caddy :80 :443 ──▶ console 127.0.0.1:2601       │
 *.ethogram.app      ───▶│   (host network)──▶ host    127.0.0.1:2600      │
                         │                       └─ /var/lib/group-host    │
                         └─────────────────────────────────────────────────┘
```

| On the droplet | What |
| --- | --- |
| `/opt/group-host/` | this folder, `.env`, and group-host's `docker-compose.yml` as fetched |
| `/var/lib/group-host/` | `host.sqlite` (accounts, repos, spaces, members, tokens), `blobs/`, `host-secrets.json` (the keys), and the host's logs and counts. Owned by uid 1000 |
| `/var/backups/group-host/` | the daily snapshots |
| docker volume `group-host_caddy_data` | the certificates |

A droplet of its own, not the consumers' one. `host-secrets.json` holds the key that signs
every group's identity, and the consumers' droplet takes a deploy from GitHub Actions on
each push to `main`. It is Ubuntu 24.04 with 1 CPU, 2 GB of memory and 30 GB of disk, which
is enough to start: idle, the three containers use about 60 MB between them. group-host's
compose file caps the host at 2 CPUs and 2 GB and the console at 512 MB. Docker refuses a
CPU cap above what the machine has, so `GROUP_HOST_CPUS` in `.env` says how many this
droplet gives the host: raise it when the droplet grows. The 2 GB cap is the whole
machine's memory, so it protects nothing here; if the host's memory climbs, move to 4 GB.
Turn on DigitalOcean's backups for it when creating it ("Backups", below).

## First install

1. **Create the droplet** (Ubuntu 24.04 LTS, backups on, your SSH key). Note its IPv4
   address. Leave IPv6 off, or don't publish an AAAA record: the steps below are IPv4 only.

   This one's key is `group-host droplet ssh` in 1Password. 1Password's agent offers every
   key it holds and the droplet hangs up after six ("Too many authentication failures"),
   so tell ssh which one, with the key's public half saved to a file:

   ```
   Host ethogram-groups
   	HostName 162.243.106.183
   	User root
   	IdentitiesOnly yes
   	IdentityFile ~/.ssh/group-host.pub
   ```
2. **DNS**, in Cloudflare, both **DNS only** (grey cloud):

   | Name | Type | Content |
   | --- | --- | --- |
   | `groups` | A | the droplet's address |
   | `*` | A | the droplet's address |

   Proxied (orange), Caddy can't get certificates: the certificate authority's check would
   reach Cloudflare, not the droplet. The records that exist (`ethogram.app`, `www`, `api`)
   win over the wildcard and stay on Vercel. `dashboard.ethogram.app` has no record of its
   own, only `_lexicon.dashboard.ethogram.app` beneath it, and Cloudflare answers the
   wildcard for it, so it reaches the droplet. `dashboard` is reserved so that no group
   takes the name the lexicon's record sits under.
3. **Copy this folder** to the droplet:

   ```sh
   rsync -rlpt --exclude README.md --exclude .env group-host/ root@<droplet>:/opt/group-host/
   ```

   Not `-a`, which would give the files your Mac's user id there. The same line sends a
   later change: this folder is the source, so change a file here and send it, never on
   the droplet. After a change to the `Caddyfile`, `docker compose restart caddy`; after
   one to a compose file or `.env`, `docker compose up -d`.
4. **Fill in `.env`** there:

   ```sh
   cd /opt/group-host && cp env.example .env && chmod 600 .env && nano .env
   ```

   `GROUP_HOST_ADMINS` (your own account's DID), `GROUP_HOST_CONTACT_EMAIL` and `ACME_EMAIL`
   are the three left empty. Read `GROUP_HOST_INVITE_REQUIRED` ("Who may start a group").
5. **Run `./setup.sh`.** It installs Docker, makes the folders, fetches group-host 0.16.0,
   checks the compose files and the Caddyfile, opens ports 22, 80 and 443, starts the three
   containers, waits for the host to answer and turns on the daily backup.
6. **Check it from outside:**

   ```sh
   curl https://groups.ethogram.app/xrpc/_health
   curl https://groups.ethogram.app/xrpc/com.atproto.server.describeServer
   ```

   The second names `did:web:groups.ethogram.app`, `.ethogram.app` under
   `availableUserDomains`, and `inviteCodeRequired`.
7. **Save the keys.** Put `/var/lib/group-host/host-secrets.json` in 1Password, now. The
   host wrote it on its first start and never writes it again. Without it, a group whose
   stewards hold no recovery key of their own can never change its identity again, and
   anyone who has it can change every group's.
8. **Start a group yourself** in the console at `https://groups.ethogram.app`, signed in as
   an operator, then `curl https://<its name>.ethogram.app/.well-known/atproto-did`. The
   first request for a new address takes a few seconds while Caddy fetches its certificate.

Then "Pointing the app at it".

## Routing

`Caddyfile` has two blocks. At `groups.ethogram.app`, the paths that are the host's
(`/xrpc/*`, `/oauth/*`, `/.well-known/*`, `/img/*`) go to the host and everything else to the
console. The split is needed because relays read the host's firehose over a websocket
(`com.atproto.sync.subscribeRepos`), which the console can't pass on. Every other name that
reaches the droplet goes to the host, which answers by the name asked for.

Caddy runs on the droplet's own network, not docker's, so the address it puts in
`X-Forwarded-For` is the caller's. The host counts its rate limits by that address.

### Certificates

`groups.ethogram.app` gets its certificate when Caddy starts. A group's address gets one the
first time someone asks for it: Caddy first asks the host (`/tls/ask`), which says yes only
for a group that is switched on. The same block serves a group's own domain (`riders.org`),
if a group takes one. It is how the PDS distribution serves handles, and it keeps DNS
credentials off the droplet.

Its limit: Let's Encrypt issues 50 new certificates a week for one registrable domain, so
the 51st new group in a week waits on ZeroSSL, which Caddy tries next (`ACME_EMAIL` has to
be set for that). If groups ever arrive faster than both can serve, the other route is one
wildcard certificate for `*.ethogram.app` by DNS challenge: a Caddy built with the
Cloudflare DNS module and a Cloudflare token that can edit this zone, kept on the droplet.
group-host's `docs/deploying.md` has that Caddyfile.

## Who may start a group

The app starts a group by calling the host's `createGroup` as the person, through their own
PDS. That call has no field for an invite code, so whether New group works for someone is
the host's setting alone.

- **`GROUP_HOST_INVITE_REQUIRED=false`** (what `env.example` has): anyone with an Atmosphere
  account may start a group here, from our app, from the console, or from any other app.
  What holds abuse back is the host's limits (100 new groups in 5 minutes from one address),
  the reserved names, and taking a group down as an operator.
- **`true`**: only founders. The operators are founders; anyone else becomes one by an
  invite code redeemed in the console (`atgrp admin invite-code create --uses 50`) or by
  being added (`atgrp admin founder add alice.example.com`). In the app, New group then
  fails for everyone else with the host's refusal.

There is a third way that fits "only people using our app", not built: the host can trust an
app to vouch for a person (`GROUP_HOST_FOUNDER_ISSUERS`). Our backend would need a `did:web`
document with a signing key, would sign a ten-minute admission for the person, and the app
would redeem it before `createGroup`, which adds a method to the sign-in's scopes. Since
anyone can sign in to the app, it mostly adds a place to put rules of our own.

Changing the setting is one line in `.env`, then `docker compose up -d host`.

## Running it

The image carries `atgrp`, group-host's command. Operator commands run as one of
`GROUP_HOST_ADMINS`, signed in with an app password from their own PDS:

```sh
cd /opt/group-host
docker compose exec \
  -e ATGRP_AS=you.example.com -e ATGRP_PASSWORD=<an app password> \
  -e PDS_URL=https://<your pds> -e ATGRP_HOST=https://groups.ethogram.app \
  host atgrp admin stats --days 30
```

| Command | What it does |
| --- | --- |
| `atgrp admin stats [--days <n>]` | how the host is used: groups, requests by day and route |
| `atgrp admin logs --level warn` | what the host logged; `--trace <id>` follows one request by its `x-trace-id` |
| `atgrp admin group takedown <handle>` | stops a group: nothing reads it or writes as it. `--undo` puts it back. Nothing is deleted |
| `atgrp admin invite-code create --uses <n>` | a code that lets n people start groups |
| `atgrp admin founder add <handle>` | lets one person start groups; `--undo` takes it away |

group-host's `docs/reference/cli.md` has the rest. The same lines are in the machine's
journal: `docker compose logs -f host`, or `journalctl CONTAINER_NAME=group-host-host-1`.

To take a group down (the terms say we may, for one that breaks them): `atgrp admin group
takedown <group>`, signed in as an account in `GROUP_HOST_ADMINS`; `--undo` lifts it.
Nothing reads the group or writes as it meanwhile, and its admins can't switch it back on.

The host keeps a line for 30 days at most, and `setup.sh` holds the journal to the same
(`/etc/systemd/journald.conf.d/group-host.conf`), since the privacy page says 30 days. A
request's line has its path, status and trace, some lines have an account's DID, and none
has a field for the caller's address. Caddy logs no requests.

Never run a second host over `/var/lib/group-host`, even for a moment: the host makes its
writes take turns inside its one process, and two would interleave commits to the same repos.

## Upgrading

```sh
cd /opt/group-host && ./upgrade.sh 0.17.0
```

Read group-host's `CHANGELOG.md` for the release first. The script backs up, pulls the
release and its compose file (printing what changed in it), stops the host, starts the new
one and waits for it. People see a pause of a second or two, which Caddy holds requests
through. If the new host doesn't come up, the script stops and prints how to go back; it
doesn't go back by itself, since a release may have changed the database.

The proxy is separate: `docker compose pull caddy && docker compose up -d caddy`.

## Backups

Three things matter in `/var/lib/group-host`, and they are kept differently.

- **`host-secrets.json`**, the keys: one copy in 1Password, made at install. It never changes.
- **`host.sqlite`**: `backup.sh` takes a consistent snapshot each day at about 04:20 UTC
  (`VACUUM INTO`; a plain copy of a running database can be broken), checks it, and keeps 14
  days of them in `/var/backups/group-host/`.
- **`blobs/`**: mirrored beside the snapshots by the same run.

Those snapshots are still on the droplet. What takes them off it is **DigitalOcean's
backups** of the whole droplet, which is why step 1 turns them on. They are on and daily
(the owner's word, 2026-12-31), and DigitalOcean keeps a daily backup for seven days. They
also hold `host-secrets.json`, inside your DigitalOcean account. For a copy outside
DigitalOcean too, send `/var/backups/group-host/` somewhere with `rclone` or `restic`;
that isn't set up.

A group that is deleted stays in the snapshots for up to 14 days, and each snapshot sits in
DigitalOcean's backups for up to seven more: three weeks at most, which is what the privacy
page says. Change `KEEP_DAYS` or the backup plan and that sentence of the policy changes
with it (`docs/design/account-deletion.md` §15.1).

### Restoring

On a new droplet: steps 1, 3 and 4 of "First install", then, before `setup.sh`:

```sh
install -d -o 1000 -g 1000 -m 700 /var/lib/group-host
gunzip -c host-<stamp>.sqlite.gz > /var/lib/group-host/host.sqlite
rsync -a blobs/ /var/lib/group-host/blobs/
cp host-secrets.json /var/lib/group-host/        # from 1Password
chown -R 1000:1000 /var/lib/group-host && chmod 600 /var/lib/group-host/host-secrets.json
```

Then `./setup.sh`, and point the two DNS records at the new address. Members' own records
were never here: they are on each member's PDS. Try a restore onto a spare droplet once
before relying on it; this one has never been run.

## Pointing the app at it

Done on 2026-12-31, the two together:

1. **The policy.** The privacy page and the terms say what the host keeps
   (`src/constants/legal.js`, `POLICY_DATE` December 31, 2026): the group's account, its
   members and their roles, invites and requests to join, reports to its moderators,
   sign-ins, logs for 30 days and backups for three weeks. `docs/design/account-deletion.md`
   §15.1 says what each of those periods rests on.
2. **The setting.** `GROUP_HOST_URL=https://groups.ethogram.app` on the backend's Vercel
   project (Production), and a redeploy. No sign-in scope changed: the grant for the host's
   methods is for any host (`aud=*`), so nobody signs in again.

Deleting your Ethogram data still leaves a person's groups and their place in them, on this
host as on any other (`account-deletion.md` §6), and the policy says to leave or delete a
group first. Whether a deletion should do that for them on a host of ours is the owner's
to decide.

Still to try with a real account: New group → an Atmosphere Group in the app (the form
shows `.ethogram.app`, which it reads from `availableUserDomains`), set up tracking, open
it from a second account.

Groups started at `canopy.site` before the switch stay there and keep working; the setting
only decides where new ones start.

## What was checked

Written from group-host 0.16.0's `docs/deploying.md`, `docs/reference/config.md` and source
(`df9a0ee`), and installed on the droplet on 2026-12-31 by `setup.sh`.

Its first run stopped before anything started: group-host's compose file caps the host at 2
CPUs and the droplet has one, which Docker refuses and compose's own check doesn't catch.
`GROUP_HOST_CPUS` and `check_cpus` came from that. The second run went through.

Seen that day, from outside the droplet:

- `/xrpc/_health` answers with 0.16.0 and commit `df9a0ee1`, over a Let's Encrypt
  certificate for `groups.ethogram.app` that Caddy fetched at its first start.
- `describeServer` names `did:web:groups.ethogram.app`, `.ethogram.app` and
  `inviteCodeRequired: false`; the console's page and the sign-in metadata load.
- A websocket to `com.atproto.sync.subscribeRepos` opens through the proxy.
- A made-up name under `.ethogram.app` gets no certificate: the host's `/tls/ask` said no.
- `ethogram.app`, `www` and `api` still answer as before.

And on it: `backup.sh` ran once by hand, its snapshot passed the integrity check, and the
host's files stayed its own. The timer is set for about 04:20 UTC.

The operator then started the first group in the console, `community.ethogram.app`. Its
address fetched a Let's Encrypt certificate of its own at the first request, serves the
group's DID at `/.well-known/atproto-did`, sends `/` to the group's page in the console and
gives a 404 for anything else. The group's DID document names the handle and this host, and
Bluesky's `resolveHandle` finds it.

**Not yet run or seen:** the app against this host, so no group started from New group and
nothing written in a group's space; `upgrade.sh`; a restore. Whether DigitalOcean's backups are on for the droplet was not checked
from here.
