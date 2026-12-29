#!/usr/bin/env bash
# Put a commit of the consumer live on the droplet. ../README.md, "Deploy", has the steps.
#
#   /opt/ethogram-deploy/deploy.sh             # the tip of main
#   /opt/ethogram-deploy/deploy.sh <commit>    # a commit: a rollback, or a branch to try
#   FORCE=1 /opt/ethogram-deploy/deploy.sh     # restart even if its code didn't change
#
# GitHub Actions runs it for each push to main that touches the consumer
# (.github/workflows/consumer.yml, through ci-deploy.sh), once the checks have passed there.
#
# What it does:
#  1. Stops, changing nothing, if the live files were edited by hand, the commit's systemd unit
#     isn't the one installed, or the database lacks a column the commit writes.
#  2. Copies the commit's files over the live ones. .env and the cursors are never touched. If the
#     consumer's code is the same, that is all.
#  3. Restarts the service, and waits until one process has stayed up and saved a cursor newer
#     than the restart. If it doesn't, puts back the commit that was running.
#
# The droplet has a copy of its own of this file, which is only replaced by hand.
set -euo pipefail

LIVE=/root/tracker-jetstream-consumer # the service's folder: a plain copy, with .env and cursors
STATE=/opt/ethogram-deploy            # this script, a bare clone, what it remembers and its log
DIR=jetstream-consumer
UNIT=tracker-jetstream
WAIT_S=120
export PATH=/opt/node22/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
# What the running consumer is made of: a change here restarts it.
CODE=(src package.json package-lock.json)

repo() { git -C "$STATE/repo.git" "$@"; }

sha='' running='' work=''
record() { echo "$(date -u +%FT%TZ) ${running:0:12}->${sha:0:12} $1" >>"$STATE/deploys.log"; }
# The "::error" form shows as an annotation on the GitHub Actions run, which anyone can read.
fail() {
	echo "::error title=$1::$2"
	exit 1
}

# The consumer's folder as a commit has it, in $2.
unpack() {
	mkdir -p "$2"
	repo archive "$1" "$DIR" | tar -x --strip-components=1 -C "$2"
}

# The packages a folder's lockfile asks for: the live ones when it is the same lockfile. Nothing a
# package would run at its installation is run.
packages() {
	if cmp -s "$1/package-lock.json" "$LIVE/package-lock.json" && [[ -d $LIVE/node_modules ]]; then
		cp -a "$LIVE/node_modules" "$1/"
	else
		(cd "$1" && npm ci --omit=dev --ignore-scripts --no-audit --no-fund --loglevel=error)
	fi
}

# Puts an unpacked commit where the service runs from. Only the folders named are emptied of what
# the commit doesn't have.
put() {
	local folder
	for folder in src scripts droplet node_modules; do
		if [[ -d $1/$folder ]]; then rsync -a --delete --chown=root:root "$1/$folder/" "$LIVE/$folder/"; fi
	done
	rsync -a --chown=root:root --exclude='*/' --exclude=.env --exclude='tracker-*.txt' --exclude='tracker-*.json' "$1/" "$LIVE/"
}

same_code() {
	local part
	for part in "${CODE[@]}"; do
		diff -rq "$1/$part" "$2/$part" >/dev/null 2>&1 || return 1
	done
}

# Whether the service came up after a restart at $1 (seconds): the same process for 15 seconds,
# and a saved cursor from after the restart, so it reads the network and its writer isn't stuck.
healthy() {
	local pid='' since=0 now cursor i
	for ((i = 5; i <= WAIT_S; i += 5)); do
		sleep 5
		now=$(systemctl show -P MainPID "$UNIT")
		cursor=$(head -c 32 "$LIVE/tracker-cursor.txt" 2>/dev/null | tr -dc 0-9) || true
		if [[ $now == 0 ]]; then
			pid=''
		elif [[ $now != "$pid" ]]; then
			pid=$now since=$i
		elif ((i - since >= 15 && 10#${cursor:-0} / 1000000 > $1)); then
			return 0
		fi
	done
	return 1
}

restart() {
	systemctl restart "$UNIT" || true
	healthy "$(date +%s)"
}

main() {
	exec 9>"$STATE/lock"
	flock -w 600 9 || fail 'Busy' 'Another deploy has been running for 10 minutes.'
	repo fetch --quiet --prune origin

	sha=$(repo rev-parse --verify --quiet "${1:-origin/main}^{commit}") || fail 'No such commit' "${1:-origin/main}"
	if [[ -n ${ONLY_MAIN:-} ]]; then
		repo merge-base --is-ancestor "$sha" origin/main || fail 'Refused' "${sha:0:12} is not on main."
	fi
	repo cat-file -e "$sha:$DIR/src/index.js" 2>/dev/null || fail 'No consumer' "${sha:0:12} has no $DIR."
	running=$(cat "$STATE/running")
	echo "== ${running:0:12} -> ${sha:0:12}"

	work=$(mktemp -d "$STATE/work.XXXXXX")
	trap 'rm -rf "$work"' EXIT
	unpack "$running" "$work/old"
	unpack "$sha" "$work/new"

	if ! same_code "$work/old" "$LIVE"; then
		record 'held: edited'
		fail 'Edited on the droplet' "Nothing was deployed. $LIVE isn't what ${running:0:12} has: put the change in git, or the files back, then deploy again."
	fi
	if ! cmp -s "$work/new/$UNIT.service" "/etc/systemd/system/$UNIT.service"; then
		record 'held: unit'
		fail 'Unit changed' "Nothing was deployed. $DIR/$UNIT.service is not the one installed. Read it, copy it to /etc/systemd/system/ on the droplet, run systemctl daemon-reload, then deploy again."
	fi
	if ! cmp -s "$work/new/droplet/deploy.sh" "$STATE/deploy.sh" || ! cmp -s "$work/new/droplet/ci-deploy.sh" "$STATE/ci-deploy.sh"; then
		echo "== note: this commit's $DIR/droplet/ is not the copy installed here, which was used"
	fi

	if [[ -z ${FORCE:-} ]] && same_code "$work/old" "$work/new"; then
		put "$work/new"
		echo "$sha" >"$STATE/running"
		echo "== the consumer's code is the same: no restart"
		record unchanged
		return 0
	fi
	repo --no-pager diff --stat "$running" "$sha" -- "${CODE[@]/#/$DIR/}" || true

	packages "$work/old"
	packages "$work/new"
	if [[ -f $work/new/scripts/check-columns.mjs ]]; then
		local said code=0
		said=$(cd "$work/new" && node --env-file="$LIVE/.env" scripts/check-columns.mjs) || code=$?
		if ((code == 1)); then
			record 'held: columns'
			fail 'Migration needed' "Nothing was deployed. The database lacks $said. Apply the file in sql/ that adds it, then run this workflow again."
		elif ((code != 0)); then
			record 'held: supabase'
			fail 'No answer from Supabase' "Nothing was deployed: its columns couldn't be checked. $said"
		fi
		echo "== $said"
	fi

	# Restart=always keeps it from being inactive unless somebody stopped it.
	if [[ $(systemctl is-active "$UNIT" || true) == inactive ]]; then
		put "$work/new"
		echo "$sha" >"$STATE/running"
		record stopped
		echo "::warning title=Consumer is stopped::Its code is now ${sha:0:12}, but somebody stopped the service, so it was left stopped."
		return 0
	fi

	put "$work/new"
	echo "== restarting on ${sha:0:12}"
	if restart; then
		echo "$sha" >"$STATE/running"
		echo '== healthy: it stayed up, and its cursor is moving'
		record ok
		return 0
	fi

	# Its log names accounts, so it stays on the droplet.
	echo "!! not healthy after ${WAIT_S}s. On the droplet: journalctl -u $UNIT -n 50"
	if [[ $running == "$sha" ]]; then
		record unhealthy
		fail 'Not healthy' "${sha:0:12} was already the commit running, so there is nothing to go back to."
	fi
	echo "== going back to ${running:0:12}"
	put "$work/old"
	if restart; then
		record rolled-back
		fail 'Rolled back' "${sha:0:12} didn't come up healthy. The consumer is running ${running:0:12} again."
	fi
	record rolled-back-unhealthy
	fail 'Consumer is down' "${sha:0:12} didn't come up healthy, and neither did ${running:0:12} after it. Something outside the code may be wrong."
}

main "$@"
