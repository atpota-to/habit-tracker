#!/usr/bin/env bash
# Shared by setup.sh, upgrade.sh and backup.sh: sourced, never run on its own.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$HERE"

IMAGE=ghcr.io/bluesky-social/group-host
SOURCE=https://raw.githubusercontent.com/bluesky-social/group-host
HEALTH=http://127.0.0.1:2600/xrpc/_health

say() { echo "== $*"; }
die() {
	echo "!! $*" >&2
	exit 1
}

[[ $EUID == 0 ]] || die 'run it as root'
[[ -f .env ]] || die "no .env in $HERE: cp env.example .env, fill it in, then chmod 600 .env"

# One setting from .env as compose reads it: the last line that sets it, without its quotes.
setting() {
	local v
	v=$(sed -n "s/^$1=//p" .env | tail -n 1)
	v=${v%\"}
	v=${v#\"}
	printf '%s' "$v"
}

is_version() { [[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; }

# The host's CPU limit can't be above what the machine has: docker refuses to create the
# container, and compose's own check of the files doesn't catch it.
check_cpus() {
	local cpus have
	cpus=$(setting GROUP_HOST_CPUS)
	cpus=${cpus:-1}
	have=$(nproc)
	[[ $cpus =~ ^[1-9][0-9]*$ ]] || die "GROUP_HOST_CPUS in .env isn't a whole number: '$cpus'"
	((cpus <= have)) || die "GROUP_HOST_CPUS in .env is $cpus and this droplet has $have: docker won't start the host"
}

# group-host's own compose file as release $1 has it, written to $2.
fetch_compose() {
	curl -fsSL --retry 3 "$SOURCE/v$1/deploy/docker-compose.yml" -o "$2" ||
		die "couldn't fetch the compose file of v$1"
	grep -q '^name: group-host$' "$2" || die "what came for v$1 isn't group-host's compose file"
}

# That the gate is up and refuses what names.cjs does, asked about an address the host's own
# list doesn't have.
check_gate() {
	local handles asked
	handles=$(setting GROUP_HOST_HANDLE_DOMAIN)
	asked="http://127.0.0.1:2602/xrpc/org.atgrp.internal.checkAddress?address=ethogram-help$handles"
	curl -fsS --retry 10 --retry-delay 1 --retry-all-errors "$asked" 2>/dev/null | grep -q '"available":false' ||
		die 'the gate does not answer, or lets a refused address by: docker compose logs --tail 50 gate'
}

# Waits up to $1 seconds for the host to answer, then prints what it said: its version and commit.
wait_healthy() {
	local i out
	for ((i = 0; i < $1; i += 2)); do
		if out=$(curl -fsS --max-time 3 "$HEALTH" 2>/dev/null); then
			echo "$out"
			return 0
		fi
		sleep 2
	done
	return 1
}
