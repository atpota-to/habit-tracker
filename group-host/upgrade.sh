#!/usr/bin/env bash
# Move the host to another release of group-host. README.md, "Upgrading".
#
#   cd /opt/group-host && ./upgrade.sh 0.17.0
#
# It takes a backup, fetches the release and its compose file, checks them, then stops the old
# host and starts the new one: the host never runs twice over one data directory. If the new
# one doesn't come up it stops there and says how to go back. It doesn't go back by itself,
# since a release may have changed the database.
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

new=${1:-}
is_version "$new" || die 'usage: upgrade.sh <version>, such as 0.17.0 (group-host CHANGELOG.md says what each changes)'
old=$(setting GROUP_HOST_VERSION)
[[ $new != "$old" ]] || die "$old is already the release in .env"
docker image inspect group-host:current >/dev/null 2>&1 || die 'nothing is installed yet: run setup.sh'
check_cpus

say 'backing up first'
./backup.sh

say "fetching $new"
docker pull -q "$IMAGE:$new"
fetch_compose "$new" docker-compose.yml.new
if ! diff -u docker-compose.yml docker-compose.yml.new; then
	echo "-- its compose file differs from $old's, as above: a new setting may want a line in .env"
fi

# What ran, kept to go back to.
docker tag group-host:current group-host:previous
cp -p docker-compose.yml docker-compose.yml.previous
mv docker-compose.yml.new docker-compose.yml
docker tag "$IMAGE:$new" group-host:current
if ! docker compose config -q; then
	cp -p docker-compose.yml.previous docker-compose.yml
	docker tag group-host:previous group-host:current
	die "$new's compose file doesn't read with this .env. Nothing was restarted."
fi

say "restarting on $new"
docker compose stop host
docker compose up -d host
docker compose up -d gate console

if out=$(wait_healthy 90); then
	sed -i "s/^GROUP_HOST_VERSION=.*/GROUP_HOST_VERSION=$new/" .env
	say "up: $out"
	check_gate
	# The count reads the host's own tables, which a release may have changed. It stops nothing
	# else, and the app goes on showing the last one.
	if [[ -n $(setting GROUP_HOST_CENSUS_KEY) ]]; then
		./census.sh || echo "-- the groups can't be counted on $new: census.sql needs a look (README.md, \"Counting the groups\")"
	fi
	exit 0
fi

cat >&2 <<EOF
!! The host did not answer within 90 s. See why:
     docker compose logs --tail 80 host
   To go back to $old:
     docker compose stop host
     docker tag group-host:previous group-host:current
     cp -p docker-compose.yml.previous docker-compose.yml
     docker compose up -d
   If $old then refuses the database, $new changed it: restore the backup this run
   took (README.md, "Restoring").
EOF
exit 1
