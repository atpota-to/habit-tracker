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
| `docker-compose.override.yml` | adds the gate and the proxy to group-host's own compose file |
| `names.cjs` | what a group here may not be called; `backend/lib/group-names.js` is a copy |
| `gate.cjs` | the gate: reads the calls that name a group, refuses what `names.cjs` says to, and asks our server who may start one |
| `Caddyfile` | the proxy's routes and certificates |
| `setup.sh` | installs everything on a fresh droplet; safe to run again |
| `upgrade.sh` | moves to another release |
| `backup.sh`, `group-host-backup.*` | the daily snapshot and its timer |
| `census.sh`, `census.sql`, `group-host-census.*` | the count of groups and the people in them, and its timer ("Counting the groups") |
| `common.sh` | what the scripts share |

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

The other cost is names: an address here is a place of ours to whoever reads it. The next
section is what is done about that.

### Names nobody may take

group-host has one rule of its own for names: an address that is, word for word, in
`GROUP_HOST_RESERVED_ADDRESSES` can't be taken. That stops `support` and lets by
`ethogram-support`, `paypal-login` and any slur, and nothing reads a group's name. So the
rules are ours (D-48), in `names.cjs`, kept in two places:

- **The gate** (`gate.cjs`), on the droplet. Any app and the host's own console can ask it for
  a group, so this is the one that holds.
- **Our backend** (`backend/api/groups/[action].js`), for groups started or renamed from our
  app. It says no sooner, and says which field is wrong.

| | In an address | In a group's name |
| --- | --- | --- |
| Slurs, sexual content, abuse of children, pro-eating-disorder words | refused | refused |
| Swearing | refused | allowed |
| `ethogram` | refused, anywhere in it | refused beside an official word ("Ethogram Support"); "Ethogram Runners" is fine |
| Official words alone (`support-team`, "Account Security") | refused | refused |
| A company's name alone or with one (`paypal-help`, "PayPal Support") | refused | refused with an official word; "PayPal" alone is fine |
| A company's name with anything else (`strava-runners`) | allowed | allowed |
| A sign-in page's words (`login`, `verify`, `password`, `admin`) | refused, beside anything | as official words |
| `xn--`, an address in another alphabet | refused | such letters are read as the ones they look like |

Words are read as a person would: through hyphens and spaces, digits for letters
(`p4ypal`), `rn` for `m`, letters spelled out or held. Words that are only part of an
ordinary one (Scunthorpe, raccoon, pedometer) are let by, and so are groups for getting
through something ("Quit Porn", "Rape Crisis Volunteers"). To see what a name gets, or to
try a change to the lists:

```sh
node scripts/check-group-names.mjs run-club paypal-login "Support Team"
```

One person may start five groups in a day (`GROUP_HOST_NEW_PER_DAY`), which the gate counts
in memory, so a restart of the gate starts the count again. How many they may have at all is
"Who may start a group", below. The operators (`GROUP_HOST_ADMINS`) are held to neither rule
nor count, in the console as with `atgrp`, so `ethogram-news` is ours to start. Our app goes
by a list of its own, the admins of People with full access (D-83, `docs/GROUPS.md` "Names
under our domain"): an admin may ask for a name kept for us there, and gets it here only if
they are an operator too. So put an admin's DID in `GROUP_HOST_ADMINS` if they should have both.

A group started with an official name ("Ethogram Support") is ours, but nothing says so to
the gate, which holds its name to the rules whenever its details are saved. Add its DID to
`OWN_GROUPS` in `names.cjs`, as below.

**What it doesn't do.** It catches what is plain, in English and for about a hundred
companies. It reads no About text and no picture. An account brought here from elsewhere has
its address checked and not its name, which the call doesn't say. A group started before the
gate keeps the address and the name it has until it is renamed. For what gets through, take
the group down ("Running it").

To look over what was started and refused, without anyone's name or DID in it:

```sh
docker compose logs gate --since 168h --no-log-prefix | grep -v listening
```

**Changing the lists.** Edit `names.cjs`, copy it over the backend's
(`cp group-host/names.cjs backend/lib/group-names.js`), run
`node scripts/check-group-names.mjs`, send the folder to the droplet ("First install", step
3) and `docker compose restart gate`. Before making a new subdomain of `ethogram.app`, add
it to `RESERVED` and `IN_USE` there and to `GROUP_HOST_RESERVED_ADDRESSES`; the check holds
every word of the last to be in the first. `RESERVED` is kept from everyone but an admin, and
`IN_USE` from them too.

## What runs where

One droplet, four containers, nothing else on its web ports.

```
                         ┌──────────────────── droplet ────────────────────┐
 groups.ethogram.app ───▶│ caddy :80 :443 ──▶ console 127.0.0.1:2601 ─┐    │
 *.ethogram.app      ───▶│   (host network)──▶ gate    127.0.0.1:2602 ◀┘   │
                         │              │          └─▶ host                │
                         │              └────▶ host    127.0.0.1:2600      │
                         │                       └─ /var/lib/group-host    │
                         └─────────────────────────────────────────────────┘
```

| On the droplet | What |
| --- | --- |
| `/opt/group-host/` | this folder, `.env`, and group-host's `docker-compose.yml` as fetched |
| `/var/lib/group-host/` | `host.sqlite` (accounts, repos, spaces, members, tokens), `blobs/`, `host-secrets.json` (the keys), and the host's logs and counts. Owned by uid 1000 |
| `/var/lib/group-host-census/` | the last count of the groups, one small file ("Counting the groups"), which is all the gate is given to read |
| `/var/backups/group-host/` | the daily snapshots |
| docker volume `group-host_caddy_data` | the certificates |

A droplet of its own, not the consumers' one. `host-secrets.json` holds the key that signs
every group's identity, and the consumers' droplet takes a deploy from GitHub Actions on
each push to `main`. It is Ubuntu 24.04 with 1 CPU, 2 GB of memory and 30 GB of disk, which
is enough to start: idle, the first three containers use about 60 MB between them, and the
gate about 20 MB more. group-host's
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
   one to `gate.cjs` or `names.cjs`, `docker compose restart gate`; after one to a compose
   file or `.env`, `docker compose up -d`.
4. **Fill in `.env`** there:

   ```sh
   cd /opt/group-host && cp env.example .env && chmod 600 .env && nano .env
   ```

   `GROUP_HOST_ADMINS` (your own account's DID), `GROUP_HOST_CONTACT_EMAIL`, `ACME_EMAIL` and
   `GROUP_GATE_SECRET` are the four that have to be filled in. The last is the backend's
   `GROUP_GATE_SECRET` ("Who may start a group"). `GROUP_HOST_CENSUS_KEY` may wait ("Counting
   the groups").
5. **Run `./setup.sh`.** It installs Docker, makes the folders, fetches group-host 0.16.0,
   checks the compose files, the gate and the Caddyfile, opens ports 22, 80 and 443, starts
   the four containers, waits for the host to answer, asks the gate about a name it should
   refuse and whether our server answers it, and turns on the daily backup, and the count of
   groups where it has a key.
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

In both blocks nine `/xrpc/` paths go to the gate first: the calls that give a group an
address or a name, and the one that asks whether an address is free. The console calls the
host over docker's network, not through Caddy, so its `GROUP_HOST` is the gate, which passes
everything else straight on. Nothing else should reach port 2600 with one of those calls.

At `groups.ethogram.app` alone one more path goes to the gate, and is its own rather than the
host's: `/gate/census` ("Counting the groups").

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

Ours to say (D-73; `docs/GROUPS.md`, "Who may start a group"): one group for someone who has
logged in the app on seven different days, five at a time for a supporter. The app's own
backend decides, and **the gate asks it before any new group**, whichever app or console
asks the host for one.

Three lines of `.env` have to do with it:

- **`GROUP_GATE_ASK_URL`**: what the gate asks, `https://api.ethogram.app/groups/gate`.
  `off` asks nobody, so anyone with an Atmosphere account may start groups, five a day each.
- **`GROUP_GATE_SECRET`**: what it shows when it asks. Any long random words
  (`openssl rand -hex 32`), the same as `GROUP_GATE_SECRET` on the backend. To change it,
  change both: between the two, no group can be started.
- **`GROUP_HOST_INVITE_REQUIRED=false`**: the host's own rule, left off. Its invite codes make
  someone a founder, for good and for any number of groups, so they can't say "one" or
  "five", and the app has no field for a code. Don't turn it on: everyone without a code,
  supporters too, would then be refused.

How a start goes through the gate:

1. **Who is calling, as the host says.** A token is shown to the host on a call it can make
   nothing of: 401 is its answer, and the caller gets it. The console's cookie is the host's
   to read (`getViewer`).
2. The address and the name ("Names nobody may take").
3. Five a day for one person, counted here in memory.
4. **Our server's answer**, asked twice, eight seconds each. A no is passed on in its own
   words, which the console shows: "You can start a group here once you’ve logged on 7
   different days in Ethogram. So far that’s 4." No answer is a no too: "Couldn’t check
   whether you can start a group. Try again in a minute."
5. The host makes it, and the gate tells our server whose it is. If that can't be told, the
   gate keeps it in mind, asks again each minute, and lets that person start nothing else
   meanwhile. A restart of the gate in that time loses it.

One person's starts take turns, so several sent at once are counted one by one. The
operators (`GROUP_HOST_ADMINS`) are asked about nothing.

Is it asking? On the droplet:

```sh
curl -s http://127.0.0.1:2602/gate/asks          # {"asks":true}
docker compose logs gate --since 168h --no-log-prefix | grep '"field":"who"'
```

The first asks our server about nobody, and answers 502 when the address or the secret is
wrong or the server is down. The second is who was refused, by the reason alone: `days`,
`full` or `stopped`. `"gate":"unasked"` is a question with no answer, and
`"gate":"uncounted"` a group whose starter couldn't be told.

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

`atgrp admin invite-code` and `founder` are for a host where `GROUP_HOST_INVITE_REQUIRED` is
on, and do nothing here ("Who may start a group"). group-host's `docs/reference/cli.md` has the rest. The same lines are in the machine's
journal: `docker compose logs -f host`, or `journalctl CONTAINER_NAME=group-host-host-1`.

To take a group down (the terms say we may, for one that breaks them): `atgrp admin group
takedown <group>`, signed in as an account in `GROUP_HOST_ADMINS`; `--undo` lifts it.
Nothing reads the group or writes as it meanwhile, and its admins can't switch it back on.

The host keeps a line for 30 days at most, and `setup.sh` holds the journal to the same
(`/etc/systemd/journald.conf.d/group-host.conf`), since the privacy page says 30 days. A
request's line has its path, status and trace, some lines have an account's DID, and none
has a field for the caller's address. Caddy logs no requests. The gate logs the address of
each group started, and the address and the reason of each one refused: never who asked,
and never a group's name.

Never run a second host over `/var/lib/group-host`, even for a moment: the host makes its
writes take turns inside its one process, and two would interleave commits to the same repos.

## Counting the groups

The app has a page, Settings → Admin → **Groups we host** (`/settings/groups`, D-70), for moderators
(`MODERATOR_DIDS`) and admins (People with full access) alone: which groups are here and how
many people are in each. It is for looking after the host, so it says that and no more.

Which groups there are is public already: the host tells anyone (`com.atproto.sync.listRepos`),
as every atproto host does. How many people are in one isn't, so that is counted here.

1. `census.sh`, every 15 minutes, reads the host's database once with `census.sql`, read only
   and as the host's own user, and writes `/var/lib/group-host-census/census.json`.
2. The gate answers `GET https://groups.ethogram.app/gate/census` with that file, to whoever
   sends `GROUP_HOST_CENSUS_KEY`. It is given the one folder, never the host's, which has
   every group's keys in it.
3. Our backend asks with the key (`backend/lib/group-census.js`), after checking that whoever
   is asking it is a moderator or an admin, and keeps nothing.

**What is counted:** each group's DID and address, the day it came here, how many people are in
it, whether it is running (`on`, `off`, `down` for taken down, `arriving` for one still being
moved here) and whether it lets anyone read its name; and how many people that is in all, each
once.

**What never leaves the host:** who is in a group, who runs it or started it, who asked to join,
its roles and rules, its name (the app reads that from the group itself, as anyone may, and only
where the group lets anyone), anything written or tracked in it, and when it was last used.
`scripts/check-group-census.mjs` runs `census.sql` over the host's own tables and fails if any
of that is in the answer. Adding a figure means saying so in the privacy policy first
("Groups we host", `src/constants/legal.js`).

**To turn it on**, once the gate is in ("Putting the gate in"):

1. Make a key, `openssl rand -hex 32`, and put it in `.env` here as `GROUP_HOST_CENSUS_KEY`.
2. `./setup.sh`, which counts once, starts the timer, gives the gate the key and asks for the
   count with it and without. Then `docker compose restart caddy`.
3. Put the same key on the backend's Vercel project (Production) under the same name, and
   Redeploy.

On since 2027-01-02, the backend's key from the same day (Vercel, the project
`habit-tracker-backend`, Environment Variables).

Without it the page lists the groups with no figures beside them, and says why. To turn it
off, empty the key and run `./setup.sh` again: the timer stops and the file goes.

```sh
cat /var/lib/group-host-census/census.json          # the last count
journalctl -u group-host-census --since today       # why one failed
```

A count that fails leaves the last one where it is, and the page says how old it is once that
is over an hour. After an upgrade whose tables `census.sql` can't read, `upgrade.sh` says so
and goes on.

## Upgrading

```sh
cd /opt/group-host && ./upgrade.sh 0.17.0
```

Read group-host's `CHANGELOG.md` for the release first. The script backs up, pulls the
release and its compose file (printing what changed in it), stops the host, starts the new
one, waits for it, and counts the groups again where there is a key. People see a pause of a second or two, which Caddy and the gate hold
requests through. If the new host doesn't come up, the script stops and prints how to go back; it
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

## Putting the gate in

For a droplet set up before there was one. First the backend has to know the secret the gate
will show it: `openssl rand -hex 32`, kept there as `GROUP_GATE_SECRET`, then a Redeploy
(`docs/SETUP.md`). Then, from your computer, in this repository:

```sh
rsync -rlpt --exclude README.md --exclude .env group-host/ root@<droplet>:/opt/group-host/
```

Or on the droplet itself, from GitHub, `C` being a commit of `main` in full. It leaves `.env` and
group-host's own compose file alone:

```sh
cp -a /opt/group-host /opt/group-host.before && cd /opt/group-host
C=<commit>
curl -fsSL https://codeload.github.com/atpota-to/habit-tracker/tar.gz/$C |
  tar -xz --no-same-owner --strip-components=2 --exclude=README.md habit-tracker-$C/group-host
```

Nothing sends this folder by itself: the deploy on a push to `main` is the consumer's, and its
droplet is another one.

On the droplet, add two lines to `/opt/group-host/.env` ("Who may start a group"). Compose
starts nothing without the first:

```sh
GROUP_GATE_ASK_URL=https://api.ethogram.app/groups/gate
GROUP_GATE_SECRET=<the same as on the backend>
```

And there, which takes a few seconds and starts nothing again but the console and the proxy:

```sh
cd /opt/group-host && docker compose up -d && docker compose restart caddy
```

To have the app count the groups too, do "Counting the groups" now: its `./setup.sh` does the
first of those two commands itself.

Then ask the gate whether our server answers it (`curl -s http://127.0.0.1:2602/gate/asks`
there says `{"asks":true}`; if it doesn't, `docker compose logs --tail 5 gate` says why, and a
401 is a secret that isn't the backend's, so paste it again), and, from anywhere, about an address the host alone would call
free, one anybody may have, and a taken one:

```sh
for a in ethogram-help a-free-one community; do
  curl -s "https://groups.ethogram.app/xrpc/org.atgrp.internal.checkAddress?address=$a.ethogram.app"; echo
done
```

`available` should be false, true, false. Last, start a group in the app or the console and
see it in `docker compose logs gate`. To take it out again, go back to the files as they were
before, send them, and run the same two commands with `--remove-orphans` after `up -d`.

If people can't start groups and it isn't clear why, `GROUP_GATE_ASK_URL=off` in `.env` and
`docker compose up -d gate` lets everyone start them again while you look, with the names and
the five a day still held to.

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

The gate came after (2027-01-01) and is on the droplet since 2027-01-02 ("Putting the gate
in", below). Before that it was run with this folder's own compose files and Caddyfile, group-host's compose
file and its console built from source, all at 0.16.0, and **a stand-in for the host**,
since neither its image nor what it is built from could be fetched there. Seen: refused and
allowed calls through Caddy at the host's address and at a group's, and through the console;
the same path written other ways; five a day, and an operator past it; `checkAddress`; a
20 MB upload by both routes; a call held through a four-second restart of the host; no
certificate for a stranger's name.

In front of the real host, asked from outside the day it went in: `ethogram-help` not available,
`a-free-one` available and `community` taken; `createGroup` with no sign-in refused; the count
refused without its key; `/gate/asks` a 404 from outside; the host's health and the console's
page as before. On the droplet `{"asks":true}`. Nobody has started a group through it yet.

**The count** ("Counting the groups") came after that and went in with the gate
(2027-01-02): `setup.sh` counted once, started the timer, and was given the count with the key
and refused it without. Before that, `census.sql` was run over the tables 0.16.0's own migrations leave, made from its
source, and not over the host's real file: 20,000 people in one group counted in 35 ms with a
writer at work beside it, the host's files staying its own. It was run with two releases of
sqlite, 3.45 as Ubuntu 24.04 has and a newer one. The gate's answer was asked for through the
real Caddy and this Caddyfile. The host itself was asked from outside what the app falls back
on: `listRepos` and `describeRepo` named its one group, `community.ethogram.app`.

Asking our server who may start a group came on 2027-01-02. Before the droplet had it, it was
run only in `scripts/check-group-names.mjs`: the gate itself, between a host and a server in memory. What
it rests on was asked of the live host that day, from outside: a token with a signature that
isn't the account's gets 401 (`BadJwtSignature`) on `createGroup` and `startAccountMove`
whatever is sent with it, a call with none gets `AuthMissing`, `getViewer` names nobody to
nobody, and `getRepoStatus` says `RepoNotFound` of an account that isn't there. That a true
token on a call it can't read gets 400 is read from group-host's source. `setup.sh` and
`upgrade.sh` ask whether our server answers, so a wrong secret shows at once.

**Not yet run or seen:** the app against this host, so no group started from New group and
nothing written in a group's space; `upgrade.sh`; a restore. Whether DigitalOcean's backups are on for the droplet was not checked
from here.
