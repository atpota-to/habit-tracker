#!/usr/bin/env bash
# Counts the groups here and how many people are in each, for the app's Groups we host page.
# README.md, "Counting the groups", says what it writes and who may read it.
#
#   /opt/group-host/census.sh
#
# group-host-census.timer runs it every 15 minutes, and upgrade.sh after an upgrade, since a
# release may have changed the tables census.sql reads. When it can't count, the last count
# stays where it is, with the time it was made in it.
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

DATA=$(setting GROUP_HOST_DATA)
DATA=${DATA:-/var/lib/group-host}

[[ -n $(setting GROUP_HOST_CENSUS_KEY) ]] || die 'GROUP_HOST_CENSUS_KEY in .env is empty, so nothing is counted'
[[ -f $DATA/host.sqlite ]] || die "no database at $DATA/host.sqlite"
install -d -m 755 "$CENSUS"

# Written beside the last one and moved over it, so the gate never reads half of one.
new=$CENSUS/census.json.new
trap 'rm -f "$new"' EXIT
as_host sqlite3 -readonly -bail -cmd '.timeout 10000' "$DATA/host.sqlite" <census.sql >"$new"
grep -q '^{"v":1,' "$new" || die "what was counted isn't a count"
chmod 644 "$new"
mv "$new" "$CENSUS/census.json"
