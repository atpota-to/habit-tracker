// collections.js
// =============================================================================
// THE REGISTRY — this is the only file you edit to monitor a new lexicon NSID.
// =============================================================================
//
// Each entry maps an ATProto collection (NSID) to a Supabase table and describes
// how to turn a record into a row.
//
//   nsid        The collection / lexicon NSID to subscribe to.
//   table       Supabase table to write rows into.
//   conflictKey The unique column used as the upsert conflict target AND as the
//               per-flush de-dup key. 'uri' for almost everything; 'did' for
//               singletons (one row per user).
//   fields      Map of { recordField: dbColumn }. The record field is read from
//               the lexicon record; the dbColumn is where it lands. Use `same()`
//               for fields whose column name matches the record field.
//   filter      (optional) (record) => boolean. Return false to skip the record.
//   derive      (optional) (ctx) => object. Extra columns computed from context
//               { record, did, collection, rkey }. Merged last, can override.
//
// Every row also gets these BASE columns automatically (present on all tables),
// written by mapper.buildRow():
//   did, collection, type, created_at, cid, uri, indexed_at, handle
//
// To add a collection: copy an entry, set nsid/table/fields, done. If the new
// table uses snake_case or lowercase columns, spell the mapping out explicitly
// (Postgres folds unquoted identifiers to lowercase — camelCase columns only
// work if the table was created with quoted identifiers).
//
// JSONB NOTE: mapper.js writes objects/arrays as NATIVE jsonb (no stringify),
// so `record` and any jsonb column are real objects — query with `col->>'key'`
// directly, no decode helper. See sql/010_appview_tables.sql.

/** Identity mapping helper: same('a','b') -> { a:'a', b:'b' }. */
const same = (...names) => Object.fromEntries(names.map((n) => [n, n]));

/** Promote a tracker's copy/save provenance backlink to flat columns. */
const sourceCols = (record) => ({
  source_uri: record?.source?.uri ?? null,
  source_did: record?.source?.did ?? null,
});

// The dimensions a measured tracker or challenge may name (D-24). A parity
// contract like TRACKER_COLLECTIONS: src/utils/units.js#DIMENSIONS is the
// source of truth, and this copy exists because the consumer can't import the
// app's src/. Keep the two lists equal.
const DIMENSIONS = new Set(['distance', 'elevation', 'length', 'mass', 'volume', 'temperature', 'speed']);

/**
 * Promote what a number tracker measures (D-24; sql/025_units.sql). Mirrors
 * src/utils/units.js#measureOf: a tracker measures only as an amount (inputMethod
 * absent or 'value') that isn't connected to another app; anything else is free
 * text. Always both keys, so a tracker that stops measuring writes NULL. The
 * figures themselves are never converted here: entries are already base units.
 */
const unitCols = (record) => {
  const measured =
    DIMENSIONS.has(record?.dimension) &&
    (!record?.inputMethod || record.inputMethod === 'value') &&
    !record?.connection;
  return {
    dimension: measured ? record.dimension : null,
    unit_override: measured ? (record?.unitOverride ?? null) : null,
  };
};

/** What a challenge's template measures (sql/025): the same rule, without a pin. */
const challengeDimension = (t) =>
  DIMENSIONS.has(t?.dimension) && (!t.inputMethod || t.inputMethod === 'value') ? t.dimension : null;

/** The record that says whether Bluesky's follows and blocks count here (graph.js). */
export const PREFERENCES = 'app.ethogram.preferences';

/**
 * What it says (D-36). Mirrors src/utils/bskyGraph.js#graphSettings, a parity
 * contract like DIMENSIONS: only `true` is on, each list DIDs alone, once, and
 * at most 2,000 of them (the lexicon's most).
 */
const didList = (v) => [...new Set((Array.isArray(v) ? v : []).filter((d) => typeof d === 'string' && /^did:[a-z]+:./.test(d)))].slice(0, 2000);
export const graphCols = (record) => {
  const g = record?.bskyGraph;
  return {
    follows: g?.follows === true,
    blocks: g?.blocks === true,
    unfollowed: didList(g?.unfollowed),
    unblocked: didList(g?.unblocked),
  };
};

// We ingest records of ALL visibilities (public AND unlisted) so the AppView has
// the full picture. `visibility` is a DISCOVERABILITY flag, not an access wall:
// the app applies visibility='public' only on the global feed / public-profile
// surfaces, while challenges, shared trackers, and self-views read regardless.
// AppView reads are permissive (see sql/010). Nothing is dropped here by visibility.

export const COLLECTIONS = [
  // ---------------------------------------------------------------------------
  // Trackers (6 substrates) -> tracker_records  [one table, filter by `collection`]
  // The substrate×input×goal recut: number (absorbs habit/target/average), time
  // (start/stop clock sessions), list (absorbs logbook), dataset (new,
  // structured multi-field), game (scorecard matches), project. ALL
  // visibilities are indexed; `visibility` is a discoverability flag the app
  // applies at the surface (feed/profile), not an ingest filter. A small common
  // scalar set (name/description/color/icon/visibility/archived_at) is promoted;
  // everything shape-specific (inputMethod, goal, rating, vocabulary, fields,
  // rollups) is promoted to its own jsonb column via derive, and the full record
  // is kept in `record` (native jsonb). `kind` tags the substrate. Old promoted
  // columns (unit/scale/direction/aggregation/target_value/period/scope) are left
  // nullable — read them from `record` jsonb; see sql/019_substrate_recut.sql.
  // ---------------------------------------------------------------------------

  // app.ethogram.number — a number per day (toggle/counter/value/rating/timer);
  // absorbs the old habit/target/average kinds. inputMethod picks the entry UI;
  // the embedded goal (streak/reach/range/limit) carries the old direction/
  // aggregation/targetValue/schedule. `rating` holds the rating scale. An amount
  // that measures a physical quantity (D-24) promotes `dimension` and the owner's
  // pin `unit_override` (NULL for free text; deploy sql/025_units.sql first).
  {
    nsid: 'app.ethogram.number',
    table: 'trackerapp_tracker_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'color', 'icon', 'visibility'),
      archivedAt: 'archived_at',
    },
    derive: ({ record }) => ({
      kind: 'number',
      engagement: record?.engagement ?? null,
      input_method: record?.inputMethod ?? null,
      goal: record?.goal ?? null,
      rating: record?.rating ?? null,
      ...unitCols(record),
      ...sourceCols(record),
      record,
    }),
  },

  // app.ethogram.time — start/stop clock sessions (inputMethod 'clock').
  // Entries are TID-rkey sessions (many per day) carrying the duration in WHOLE
  // SECONDS as `value` (scale 0), plus startedAt/endedAt timestamps and an
  // optional `choice` category label. `categories` holds the tracker's category
  // buckets (same role as the list `vocabulary`).
  {
    nsid: 'app.ethogram.time',
    table: 'trackerapp_tracker_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'color', 'icon', 'visibility'),
      archivedAt: 'archived_at',
    },
    derive: ({ record }) => ({
      kind: 'time',
      engagement: record?.engagement ?? null,
      input_method: record?.inputMethod ?? 'clock',
      goal: record?.goal ?? null,
      categories: record?.categories ?? null,
      ...sourceCols(record),
      record,
    }),
  },

  // app.ethogram.list — a running log (note/composer/choice); absorbs the old
  // logbook kind. Entries are TID-rkey pages (many per day, value=1). `vocabulary`
  // holds the choice-list labels; only streak / reach(count) goals apply.
  {
    nsid: 'app.ethogram.list',
    table: 'trackerapp_tracker_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'color', 'icon', 'visibility'),
      archivedAt: 'archived_at',
    },
    derive: ({ record }) => ({
      kind: 'list',
      engagement: record?.engagement ?? null,
      input_method: record?.inputMethod ?? null,
      vocabulary: record?.vocabulary ?? null,
      goal: record?.goal ?? null,
      ...sourceCols(record),
      record,
    }),
  },

  // app.ethogram.dataset — a structured form / table (inputMethod 'form').
  // `fields` is the schema (#field[]); `rollups` are derived per-row computations
  // (#rollup[]). Entries are TID-rkey rows carrying #fieldValue[] (value omitted).
  {
    nsid: 'app.ethogram.dataset',
    table: 'trackerapp_tracker_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'color', 'icon', 'visibility'),
      archivedAt: 'archived_at',
    },
    derive: ({ record }) => ({
      kind: 'dataset',
      engagement: record?.engagement ?? null,
      input_method: record?.inputMethod ?? 'form',
      fields: record?.fields ?? null,
      rollups: record?.rollups ?? null,
      goal: record?.goal ?? null,
      ...sourceCols(record),
      record,
    }),
  },

  // app.ethogram.game — a score / match tracker (inputMethod 'scorecard').
  // `roundFields` is the per-round schema (#field[]); `scoring` says which field
  // totals the match + who wins; `format` is solo|versus. Sessions are TID-rkey
  // …entry records (many matches per day) carrying `rounds[]`, an `opponent`, a
  // `result` (win|loss|draw), and startedAt/endedAt (promoted in the entry entry).
  {
    nsid: 'app.ethogram.game',
    table: 'trackerapp_tracker_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'color', 'icon', 'visibility'),
      archivedAt: 'archived_at',
    },
    derive: ({ record }) => ({
      kind: 'game',
      engagement: record?.engagement ?? null,
      input_method: record?.inputMethod ?? 'scorecard',
      format: record?.format ?? null,
      round_fields: record?.roundFields ?? null,
      scoring: record?.scoring ?? null,
      rollups: record?.rollups ?? null,
      goal: record?.goal ?? null,
      ...sourceCols(record),
      record,
    }),
  },

  // app.ethogram.project — milestones with a pace line. Milestones are an
  // embedded array, promoted to its own jsonb column for cheap checklist reads.
  // LINKED milestones (rows with `trackerUri`) ride inside the `milestones` jsonb
  // VERBATIM — their completion is derived at read time and NOT stored (no
  // done/doneAt on a linked row); the AppView/leveling view ignores `done` when
  // `trackerUri` is set (see sql/019_substrate_recut.sql). No Axis-2 goal.
  {
    nsid: 'app.ethogram.project',
    table: 'trackerapp_tracker_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'color', 'icon', 'visibility'),
      startDate: 'start_date',
      targetDate: 'target_date',
      archivedAt: 'archived_at',
    },
    derive: ({ record }) => ({ kind: 'project', engagement: record?.engagement ?? null, milestones: record?.milestones ?? null, ...sourceCols(record), record }),
  },

  // ---------------------------------------------------------------------------
  // Entries -> entry_records
  // A datapoint on a date for a NUMBER tracker (deterministic day rkey, one per
  // day), or one timestamped TIME session / LIST page / DATASET row (TID rkey,
  // many per day). `tracker_kind` now carries the SUBSTRATE (number|time|list|
  // dataset). Time sessions carry the duration in whole seconds as value (plus
  // startedAt/endedAt, promoted below); list pages set value=1 (uniform count/
  // streak math); dataset rows OMIT value (null here) and carry their data in
  // `fields` (#fieldValue[]). `choice` holds a choice-list label OR a time
  // session's category. `tracker` is a durable at-uri STRING (not a strongRef),
  // but we handle both shapes defensively.
  // ---------------------------------------------------------------------------
  {
    nsid: 'app.ethogram.entry',
    table: 'trackerapp_entry_records',
    conflictKey: 'uri',
    fields: {
      ...same('value', 'note', 'title', 'choice', 'visibility'),
      trackerKind: 'tracker_kind',
      date: 'entry_date',
    },
    derive: ({ record }) => ({
      tracker_uri: (typeof record?.tracker === 'string' ? record.tracker : record?.tracker?.uri) ?? null,
      // Structured dataset rows carry their data as an embedded #fieldValue[] array;
      // promote it to its own jsonb column for client-side analytics.
      fields: record?.fields ?? null,
      // Game sessions carry their rounds + head-to-head opponent + result; promoted
      // for cheap match reads (null for every other substrate's entries).
      rounds: record?.rounds ?? null,
      opponent: record?.opponent ?? null,
      result: record?.result ?? null,
      // Time (and game) sessions carry their start/stop instants; promoted for
      // timeline reads (null for every other substrate's entries).
      started_at: record?.startedAt ?? null,
      ended_at: record?.endedAt ?? null,
      // A workout's PUBLIC route (P8.6, D-28): its encoded polyline only, the
      // ends already cut off before it was written (sql/026; the whole
      // `{ polyline, trimmed }` stays in `record`). A private route is never
      // in an entry (it lives in the owner's personal space), so never here.
      // Null for every entry without one. Apply sql/026 BEFORE deploying this.
      route: typeof record?.route?.polyline === 'string' ? record.route.polyline : null,
      // Normalize the optional auto-tracking flags to real booleans (absent → false)
      // so feed queries can cheaply exclude imported history (backfill=true).
      auto: record?.auto === true,
      backfill: record?.backfill === true,
      record,
    }),
  },

  // ---------------------------------------------------------------------------
  // Folders -> folder_records  (phase-2 social; a group of the owner's
  // trackers/challenges). Members are an embedded ordered at-uri array, promoted
  // to its own jsonb column. Ingested at all visibilities; RLS gates public reads.
  // ---------------------------------------------------------------------------
  {
    nsid: 'app.ethogram.folder',
    table: 'trackerapp_folder_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'color', 'icon', 'visibility'),
      archivedAt: 'archived_at',
    },
    derive: ({ record }) => ({ members: record?.members ?? null, record }),
  },

  // ---------------------------------------------------------------------------
  // Challenges -> challenge_records  (phase-2 social; indexed now for completeness)
  // Goal-driven model: promote `substrate` + the embedded `goal`/`template`; the
  // unit lives on the template, and so does `dimension` when the challenge's
  // figure is a physical quantity (D-24; its goal is then in base units). The
  // leaderboard compares it with each tracker's `dimension` (D-25, sql/025).
  // (`rule`/`targetValue` are retired.)
  // ---------------------------------------------------------------------------
  {
    nsid: 'app.ethogram.challenge',
    table: 'trackerapp_challenge_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'substrate', 'visibility'),
      startDate: 'start_date',
      endDate: 'end_date',
    },
    // Promote the template unit and dimension (an amount's only; a template
    // never carries a pin), the goal/template JSONB, and the allowlist (the
    // leaderboard enforces it and the dimension).
    derive: ({ record }) => ({
      unit: record?.template?.unit ?? null,
      dimension: challengeDimension(record?.template),
      goal: record?.goal ?? null,
      template: record?.template ?? null,
      allowlist: record?.allowlist ?? null,
      record,
    }),
    // Notify everyone on the allowlist that they've been invited.
    notify: ({ record, did, handle, uri }) => {
      const list = Array.isArray(record?.allowlist) ? record.allowlist : [];
      return list
        .filter((d) => typeof d === 'string')
        .map((recipient) => ({
          key: `${uri}::invite::${recipient}`,
          recipient_did: recipient,
          type: 'challenge_invite',
          actor_did: did,
          actor_handle: handle,
          subject_uri: uri,
          subject_collection: 'app.ethogram.challenge',
          reason_uri: uri,
          created_at: record?.createdAt || null,
          record: { name: record?.name ?? null },
        }));
    },
  },

  // ---------------------------------------------------------------------------
  // Challenge participants -> challenge_participant_records  (phase-2 social)
  // Written to the joiner's repo. `challenge` and `tracker` are durable at-uri
  // strings (handle both shapes defensively).
  // ---------------------------------------------------------------------------
  {
    nsid: 'app.ethogram.challengeParticipant',
    table: 'trackerapp_challenge_participant_records',
    conflictKey: 'uri',
    fields: {
      trackerKind: 'tracker_kind',
    },
    derive: ({ record }) => ({
      challenge_uri: (typeof record?.challenge === 'string' ? record.challenge : record?.challenge?.uri) ?? null,
      tracker_uri: (typeof record?.tracker === 'string' ? record.tracker : record?.tracker?.uri) ?? null,
      record,
    }),
    // Notify the challenge owner that someone joined.
    notify: ({ record, did, handle, uri }) => {
      const chUri = typeof record?.challenge === 'string' ? record.challenge : record?.challenge?.uri;
      const ownerDid = chUri ? chUri.split('/')[2] : null; // at://<did>/<coll>/<rkey>
      if (!ownerDid) return [];
      return [
        {
          key: `${uri}::join`,
          recipient_did: ownerDid,
          type: 'challenge_join',
          actor_did: did,
          actor_handle: handle,
          subject_uri: chUri,
          subject_collection: 'app.ethogram.challenge',
          reason_uri: uri,
          created_at: record?.createdAt || null,
          record: { displayName: record?.displayName ?? null },
        },
      ];
    },
  },

  // ---------------------------------------------------------------------------
  // Comments -> comment_records  (phase-2 social). A reply on a tracker/entry/
  // challenge. subjectDid is denormalized so we can route a reply notification.
  // Ingested at all visibilities; RLS gates public reads.
  // ---------------------------------------------------------------------------
  {
    nsid: 'app.ethogram.comment',
    table: 'trackerapp_comment_records',
    conflictKey: 'uri',
    fields: {
      ...same('subject', 'text', 'visibility'),
      subjectDid: 'subject_did',
      subjectCollection: 'subject_collection',
    },
    derive: ({ record }) => ({ record }),
    // Notify the subject's author that they got a reply. Unlisted comments are
    // still ingested but don't produce a (publicly-readable) notification.
    notify: ({ record, did, handle, uri }) => {
      const subjectDid = record?.subjectDid;
      if (!subjectDid || record?.visibility === 'unlisted') return [];
      return [
        {
          key: uri, // one notification per comment
          recipient_did: subjectDid,
          type: 'comment',
          actor_did: did,
          actor_handle: handle,
          subject_uri: record?.subject ?? null,
          subject_collection: record?.subjectCollection ?? null,
          reason_uri: uri,
          created_at: record?.createdAt || null,
          record: { text: String(record?.text || '').slice(0, 300) },
        },
      ];
    },
  },

  // ---------------------------------------------------------------------------
  // Follows -> follow_records  (the social graph that powers the following feed).
  // The record's author (`did`, a BASE column) is the follower; `subject` is the
  // followed account's DID, promoted to `subject_did`. A deterministic rkey keeps
  // one follow per (follower, subject), so re-follows upsert on `uri`.
  // ---------------------------------------------------------------------------
  {
    nsid: 'app.ethogram.follow',
    table: 'trackerapp_follow_records',
    conflictKey: 'uri',
    fields: {
      subject: 'subject_did', // the DID being followed
    },
    derive: ({ record }) => ({ record }),
    // Notify the followed account that they have a new follower.
    notify: ({ record, did, handle, uri }) => {
      const target = record?.subject;
      if (!target || typeof target !== 'string') return [];
      return [
        {
          key: uri, // one notification per follow record
          recipient_did: target,
          type: 'follow',
          actor_did: did,
          actor_handle: handle,
          subject_uri: uri,
          subject_collection: 'app.ethogram.follow',
          reason_uri: uri,
          created_at: record?.createdAt || null,
          record: {},
        },
      ];
    },
  },

  // ---------------------------------------------------------------------------
  // Blocks -> block_records  (app-scoped account blocks). The record author
  // (`did`, a BASE column) is the BLOCKER; `subject` is the blocked account's
  // DID, promoted to `subject_did`. A deterministic rkey keeps one block per
  // (blocker, subject), so a re-block upserts on `uri` and unblock deletes.
  // NO notify() — a block must never notify the blocked account. Enforcement
  // (hiding content in BOTH directions) happens at the READ surfaces
  // (feedService / notificationService), never here: the consumer processes
  // firehose events in isolation and can't cross-reference existing rows.
  // ---------------------------------------------------------------------------
  {
    nsid: 'app.ethogram.block',
    table: 'trackerapp_block_records',
    conflictKey: 'uri',
    fields: {
      subject: 'subject_did', // the DID being blocked
    },
    derive: ({ record }) => ({ record }),
  },

  // ---------------------------------------------------------------------------
  // Likes -> like_records  (engagement on a feed item / tracker / challenge).
  // subject is a durable at-uri; subjectDid is denormalized for notification
  // routing. A deterministic rkey keeps one like per (liker, subject) so a like
  // toggles cleanly (re-like upserts, unlike deletes). Ingested at all
  // visibilities; RLS gates public reads.
  // ---------------------------------------------------------------------------
  {
    nsid: 'app.ethogram.like',
    table: 'trackerapp_like_records',
    conflictKey: 'uri',
    fields: {
      ...same('subject'),
      subjectDid: 'subject_did',
      subjectCollection: 'subject_collection',
    },
    derive: ({ record }) => ({ record }),
    // Notify the liked record's author. Fall back to the DID embedded in the
    // subject at-uri (at://<did>/<coll>/<rkey>) when subjectDid is absent.
    notify: ({ record, did, handle, uri }) => {
      const subjectDid =
        record?.subjectDid ||
        (typeof record?.subject === 'string' ? record.subject.split('/')[2] : null);
      if (!subjectDid) return [];
      return [
        {
          key: uri, // one notification per like record
          recipient_did: subjectDid,
          type: 'like',
          actor_did: did,
          actor_handle: handle,
          subject_uri: record?.subject ?? null,
          subject_collection: record?.subjectCollection ?? null,
          reason_uri: uri,
          created_at: record?.createdAt || null,
          record: {},
        },
      ];
    },
  },

  // ---------------------------------------------------------------------------
  // Progress -> progress_records  (SINGLETON: one row per user, rkey 'self').
  // The leveling anchor. XP/level itself is DERIVED by the trackerapp_levels view
  // from the scored activity tables — this row only carries the NON-derivable
  // bits: the equipped-badge flair id and a claimedLevel bookkeeping value. Keyed
  // on `did` (conflictKey:'did') so a re-write upserts the same row. Ingested at
  // all visibilities (it's a public, social-ready record); no notification.
  // ---------------------------------------------------------------------------
  {
    nsid: 'app.ethogram.progress',
    table: 'trackerapp_progress_records',
    conflictKey: 'did',
    fields: {
      equippedBadge: 'equipped_badge',
      claimedLevel: 'claimed_level',
      updatedAt: 'updated_at',
    },
    derive: ({ record }) => ({ record }),
  },

  // ---------------------------------------------------------------------------
  // Referral -> referral_records  (SINGLETON: one row per user, rkey 'self').
  // Attribution: the record's author (`did`) is the NEW user; `referrer` is the
  // DID of whoever invited them. The trackerapp_referrals view counts these per
  // referrer to credit them (XP/badges/rewards) and the trackerapp_levels view
  // folds a referral XP term in. Keyed on `did` (one referral per user — you can
  // only be referred once). Notifies the referrer of the new signup.
  // ---------------------------------------------------------------------------
  {
    nsid: 'app.ethogram.referral',
    table: 'trackerapp_referral_records',
    conflictKey: 'did',
    fields: {
      referrer: 'referrer_did',
      ...same('via'),
    },
    derive: ({ record }) => ({ record }),
    notify: ({ record, did, handle, uri }) => {
      const target = record?.referrer;
      if (!target || typeof target !== 'string' || target === did) return [];
      return [
        {
          key: uri, // one notification per referral record
          recipient_did: target,
          type: 'referral',
          actor_did: did,
          actor_handle: handle,
          subject_uri: uri,
          subject_collection: 'app.ethogram.referral',
          reason_uri: uri,
          created_at: record?.createdAt || null,
          record: {},
        },
      ];
    },
  },

  // ---------------------------------------------------------------------------
  // Preferences -> graph_settings  (SINGLETON: one row per user, rkey 'self';
  // sql/032, D-36). Of the record only `bskyGraph` is kept: whether the
  // account's Bluesky follows and blocks count here, and the ones it undid
  // here. graph.js reads and follows those lists for the accounts that say so.
  // Every account gets a row, whatever it says: it is how one is known to be
  // here. No notification of its own.
  // ---------------------------------------------------------------------------
  {
    nsid: PREFERENCES,
    table: 'trackerapp_graph_settings',
    conflictKey: 'did',
    fields: {},
    derive: ({ record }) => graphCols(record),
  },

  // ---------------------------------------------------------------------------
  // Group declarations -> group_declarations  (Atmosphere Groups discovery,
  // docs/GROUPS.md "Finding groups", sql/030). An empty record at rkey `self`
  // in a GROUP's public repo says "this account is a group, its meta space is
  // at org.atgrp.meta/self". Not this app's namespace: any group on any host
  // that wants to be found publishes one. The row only lists the DID; the app
  // reads the group's name and about from its meta space, and a group whose
  // meta space isn't public stays out of the list. One per account, so a
  // re-publish upserts on `did` and a delete removes it by `uri`.
  // ---------------------------------------------------------------------------
  {
    nsid: 'org.atgrp.declaration',
    table: 'trackerapp_group_declarations',
    conflictKey: 'did',
    fields: {},
  },
];

// ---- Derived lookups (don't edit) ------------------------------------------

/** Map of nsid -> collection definition. */
export const BY_NSID = new Map(COLLECTIONS.map((c) => [c.nsid, c]));

/** Unique list of NSIDs to subscribe to on the firehose. */
export const WANTED_COLLECTIONS = [...BY_NSID.keys()];

/** Unique list of tables we write to (used for handle backfill, etc.). */
export const ALL_TABLES = [...new Set(COLLECTIONS.map((c) => c.table))];
