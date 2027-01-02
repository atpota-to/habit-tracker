-- The tables group-host/census.sql reads, as group-host 0.16.0 leaves them once every step of
-- its MIGRATIONS has run (crates/group-host/src/store.rs at df9a0ee). Not the host's whole
-- schema. When GROUP_HOST_VERSION in group-host/env.example moves, read that file again and
-- write the new release's beside this: scripts/check-group-census.mjs fails until then.
CREATE TABLE account (
    did TEXT PRIMARY KEY,
    handle TEXT NOT NULL UNIQUE,
    signing_key BLOB NOT NULL,
    kem_key BLOB NOT NULL,
    created_at INTEGER NOT NULL
);
CREATE TABLE space (
    uri TEXT PRIMARY KEY,
    authority TEXT NOT NULL REFERENCES account (did),
    public_read INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    policy TEXT NOT NULL DEFAULT '{}'
);
CREATE TABLE space_record (
    did TEXT NOT NULL,
    space TEXT NOT NULL,
    path TEXT NOT NULL,
    cid TEXT NOT NULL,
    value BLOB NOT NULL,
    rev TEXT NOT NULL,
    PRIMARY KEY (did, space, path)
);
CREATE TABLE deactivation (
    did TEXT PRIMARY KEY REFERENCES account (did),
    at INTEGER NOT NULL,
    by TEXT NOT NULL,
    stewards TEXT NOT NULL
);
CREATE TABLE host_takedown (
    did TEXT PRIMARY KEY REFERENCES account (did),
    at INTEGER NOT NULL,
    by TEXT NOT NULL
);
CREATE TABLE group_receive (
    did TEXT PRIMARY KEY REFERENCES account (did),
    whole INTEGER NOT NULL
);
CREATE TABLE account_import (
    did TEXT PRIMARY KEY REFERENCES account (did),
    founder TEXT NOT NULL,
    display_name TEXT NOT NULL,
    description TEXT,
    created_at INTEGER NOT NULL,
    copied INTEGER NOT NULL DEFAULT 1,
    keep_keys TEXT NOT NULL DEFAULT '[]'
);
