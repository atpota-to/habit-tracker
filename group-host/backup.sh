#!/usr/bin/env bash
# A copy of the host's database and files that is safe to restore from, kept on this machine in
# /var/backups/group-host. README.md, "Backups", says how it leaves the machine.
#
#   /opt/group-host/backup.sh
#
# group-host-backup.timer runs it once a day, and upgrade.sh before each upgrade. The keys
# (host-secrets.json) aren't copied here: they never change, and their one copy off this
# machine is the one in 1Password.
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

DATA=$(setting GROUP_HOST_DATA)
DATA=${DATA:-/var/lib/group-host}
DEST=/var/backups/group-host
KEEP_DAYS=14
stamp=$(date -u +%Y%m%dT%H%M%SZ)

[[ -f $DATA/host.sqlite ]] || die "no database at $DATA/host.sqlite"
install -d -o 1000 -g 1000 -m 700 "$DEST"

# As the host's own user. The database is in WAL mode, where every reader writes beside it:
# run as root, sqlite3 could leave files there that the host can't write, and it would stop.
as_host() { env HOME=/nonexistent setpriv --reuid=1000 --regid=1000 --clear-groups "$@"; }

# Copying host.sqlite while the host runs can give a broken file. VACUUM INTO gives a whole one.
snapshot=$DEST/host-$stamp.sqlite
as_host sqlite3 "$DATA/host.sqlite" "VACUUM INTO '$snapshot'"
check=$(as_host sqlite3 "$snapshot" 'PRAGMA integrity_check;')
[[ $check == ok ]] || die "the snapshot failed its check ($check): $snapshot"
as_host gzip "$snapshot"

# A mirror: a file a group deleted is gone from here at the next run, as it should be.
if [[ -d $DATA/blobs ]]; then
	as_host rsync -a --delete "$DATA/blobs/" "$DEST/blobs/"
fi

# A deleted group stays in the snapshots for this long.
find "$DEST" -maxdepth 1 -name 'host-*.sqlite.gz' -mtime "+$KEEP_DAYS" -delete

say "$(du -h "$snapshot.gz" | cut -f1) database, $(du -sh "$DEST" | cut -f1) in $DEST"
