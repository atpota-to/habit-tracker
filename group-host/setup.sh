#!/usr/bin/env bash
# Install the group host on a fresh Ubuntu droplet, or bring an installed one back to what
# .env says. README.md, "First install", has the steps before and after it.
#
#   cd /opt/group-host && ./setup.sh
#
# Safe to run again: it installs what is missing, checks the files, and starts what isn't
# running. It never touches the data directory's contents, and it changes the release that
# runs only when there is none yet (upgrade.sh does that).
#
#   SKIP_FIREWALL=1 ./setup.sh    # leave ufw alone, for a droplet behind a cloud firewall
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

version=$(setting GROUP_HOST_VERSION)
domain=$(setting GROUP_HOST_DOMAIN)
handles=$(setting GROUP_HOST_HANDLE_DOMAIN)
data=$(setting GROUP_HOST_DATA)
data=${data:-/var/lib/group-host}

is_version "$version" || die "GROUP_HOST_VERSION in .env isn't a version: '$version'"
[[ -n $domain ]] || die 'GROUP_HOST_DOMAIN in .env is empty'
[[ $handles == .* ]] || die "GROUP_HOST_HANDLE_DOMAIN in .env needs its leading dot: '$handles'"
[[ -n $(setting ACME_EMAIL) ]] || die 'ACME_EMAIL in .env is empty'
check_cpus
[[ -n $(setting GROUP_HOST_ADMINS) ]] ||
	echo "-- note: GROUP_HOST_ADMINS is empty, so nobody can read the host's logs or take a group down"
[[ $(setting GROUP_GATE_ASK_URL) == off || ( -n $(setting GROUP_GATE_ASK_URL) && -n $(setting GROUP_GATE_SECRET) ) ]] ||
	die 'GROUP_GATE_ASK_URL and GROUP_GATE_SECRET in .env say who may start a group: fill both in'
census_key=$(setting GROUP_HOST_CENSUS_KEY)
[[ -z $census_key || ${#census_key} -ge 32 ]] ||
	die 'GROUP_HOST_CENSUS_KEY in .env is under 32 characters: make one with openssl rand -hex 32'
chmod 600 .env

# Something else on the web ports would stop Caddy, and Caddy would take them from it.
if [[ -z $(docker compose ps -q caddy 2>/dev/null) ]]; then
	taken=$(ss -tlnH '( sport = :80 or sport = :443 )' | awk '{print $4}' | sort -u | tr '\n' ' ')
	[[ -z $taken ]] || die "something already listens on $taken: this setup wants ports 80 and 443 to itself"
fi

say 'packages'
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq ca-certificates curl sqlite3 rsync ufw >/dev/null
if ! docker compose version >/dev/null 2>&1; then
	# Docker's own packages, as docs.docker.com/engine/install/ubuntu has them: the compose file
	# uses a healthcheck setting older ones don't know.
	install -m 0755 -d /etc/apt/keyrings
	curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
	chmod a+r /etc/apt/keyrings/docker.asc
	# shellcheck disable=SC1091
	echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
		>/etc/apt/sources.list.d/docker.list
	apt-get update -qq
	apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-compose-plugin >/dev/null
fi

say 'folders'
# The host runs as uid 1000 and writes its keys here on its first start.
install -d -o 1000 -g 1000 -m 700 "$data"
install -d -o 1000 -g 1000 -m 700 /var/backups/group-host
install -d -m 755 "$CENSUS"
# The compose file names this network, though our proxy doesn't join it.
docker network inspect group-host >/dev/null 2>&1 || docker network create group-host >/dev/null

if [[ ! -f docker-compose.yml ]]; then
	say "group-host $version"
	fetch_compose "$version" docker-compose.yml
fi
if ! docker image inspect group-host:current >/dev/null 2>&1; then
	docker pull -q "$IMAGE:$version"
	docker tag "$IMAGE:$version" group-host:current
fi

say 'checking the files'
docker compose config -q
docker run --rm -v "$HERE/gate.cjs:/gate/gate.cjs:ro" -v "$HERE/names.cjs:/gate/names.cjs:ro" \
	group-host:current node -e 'require("/gate/gate.cjs")'
docker run --rm -v "$HERE/Caddyfile:/etc/caddy/Caddyfile:ro" \
	-e GROUP_HOST_DOMAIN="$domain" -e ACME_EMAIL="$(setting ACME_EMAIL)" \
	caddy:2 caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null

if [[ -z ${SKIP_FIREWALL:-} ]]; then
	say 'firewall'
	ufw allow OpenSSH >/dev/null 2>&1 || ufw allow 22/tcp >/dev/null
	ufw allow 80/tcp >/dev/null
	ufw allow 443/tcp >/dev/null
	ufw allow 443/udp >/dev/null
	ufw --force enable >/dev/null
fi

say 'starting'
docker compose up -d
out=$(wait_healthy 90) || die 'the host did not answer within 90 s: docker compose logs --tail 50 host'
say "the host is up: $out"
# One that was running already read its two files when it started.
docker compose restart gate
check_gate
say 'the gate is up'

say 'daily backup'
install -m 644 group-host-backup.service group-host-backup.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now group-host-backup.timer >/dev/null

say 'logs'
# The host keeps a line 30 days at most (logs.sqlite), and the privacy page says so. Its
# lines also go to the machine's journal, which by default is pruned by size alone, and by
# whole files: a day's files, gone after 30 days.
conf=/etc/systemd/journald.conf.d/group-host.conf
want=$'[Journal]\nMaxRetentionSec=30day\nMaxFileSec=1day'
if [[ "$(cat "$conf" 2>/dev/null)" != "$want" ]]; then
	install -d /etc/systemd/journald.conf.d
	printf '%s\n' "$want" >"$conf"
	systemctl restart systemd-journald
fi

# Last, so that a count that can't be made leaves nothing else undone.
if [[ -n $census_key ]]; then
	say 'counting the groups'
	install -m 644 group-host-census.service group-host-census.timer /etc/systemd/system/
	systemctl daemon-reload
	./census.sh
	systemctl enable --now group-host-census.timer >/dev/null
	check_census "$census_key"
else
	echo '-- note: GROUP_HOST_CENSUS_KEY is empty, so Groups we host in the app shows no counts'
	systemctl disable --now group-host-census.timer >/dev/null 2>&1 || true
	rm -f "$CENSUS/census.json"
fi

cat <<EOF

Done on this machine. What is left (README.md has each):
  1. DNS, if not there yet:  $domain  and  *$handles  ->  this droplet, DNS only.
  2. From anywhere:          curl https://$domain/xrpc/_health
  3. Once, now:              put $data/host-secrets.json in 1Password. It can't be made again.
EOF
