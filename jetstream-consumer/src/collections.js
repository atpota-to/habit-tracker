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

// We ingest records of ALL visibilities (public AND unlisted) so the AppView has
// the full picture — for internal monitoring/analytics and to power server-side
// social features. The public/unlisted choice is preserved in the `visibility`
// column; what the app SHOWS is gated at READ time by RLS (anon/authenticated see
// only visibility='public'; the service-role key sees everything). See
// sql/010_appview_tables.sql. Nothing is dropped here based on visibility.

export const COLLECTIONS = [
  // ---------------------------------------------------------------------------
  // Trackers (4 types) -> tracker_records  [one table, filter by `collection`]
  // ALL visibilities are indexed; RLS + the `visibility` column decide what's
  // publicly served. Promoted scalar columns power feed cards; the full record is
  // kept in `record` (native jsonb) via each entry's derive; `kind` tags the type.
  // ---------------------------------------------------------------------------

  // to.atpota.tracker.habit — good/bad daily habit.
  {
    nsid: 'to.atpota.tracker.habit',
    table: 'trackerapp_tracker_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'color', 'icon', 'visibility'),
      archivedAt: 'archived_at',
    },
    derive: ({ record }) => ({ kind: 'habit', record }),
  },

  // to.atpota.tracker.target — reach a value by a date.
  {
    nsid: 'to.atpota.tracker.target',
    table: 'trackerapp_tracker_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'unit', 'direction', 'aggregation', 'scale', 'color', 'icon', 'visibility'),
      targetValue: 'target_value',
      startDate: 'start_date',
      targetDate: 'target_date',
      archivedAt: 'archived_at',
    },
    derive: ({ record }) => ({ kind: 'target', record }),
  },

  // to.atpota.tracker.average — average over a period / rolling window.
  {
    nsid: 'to.atpota.tracker.average',
    table: 'trackerapp_tracker_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'unit', 'period', 'scope', 'scale', 'color', 'icon', 'visibility'),
      target: 'target_value',
      archivedAt: 'archived_at',
    },
    derive: ({ record }) => ({ kind: 'average', record }),
  },

  // to.atpota.tracker.project — milestones with a pace line. Milestones are an
  // embedded array, promoted to its own jsonb column for cheap checklist reads.
  {
    nsid: 'to.atpota.tracker.project',
    table: 'trackerapp_tracker_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'color', 'icon', 'visibility'),
      startDate: 'start_date',
      targetDate: 'target_date',
      archivedAt: 'archived_at',
    },
    derive: ({ record }) => ({ kind: 'project', milestones: record?.milestones ?? null, record }),
  },

  // ---------------------------------------------------------------------------
  // Entries -> entry_records
  // A datapoint on a date for a habit/target/average. `tracker` is a durable
  // at-uri STRING (not a strongRef), but we handle both shapes defensively.
  // ---------------------------------------------------------------------------
  {
    nsid: 'to.atpota.tracker.entry',
    table: 'trackerapp_entry_records',
    conflictKey: 'uri',
    fields: {
      ...same('value', 'note', 'visibility'),
      trackerKind: 'tracker_kind',
      date: 'entry_date',
    },
    derive: ({ record }) => ({
      tracker_uri: (typeof record?.tracker === 'string' ? record.tracker : record?.tracker?.uri) ?? null,
      record,
    }),
  },

  // ---------------------------------------------------------------------------
  // Folders -> folder_records  (phase-2 social; a group of the owner's
  // trackers/challenges). Members are an embedded ordered at-uri array, promoted
  // to its own jsonb column. Ingested at all visibilities; RLS gates public reads.
  // ---------------------------------------------------------------------------
  {
    nsid: 'to.atpota.tracker.folder',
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
  // The metric's unit is nested under `metric`; promote it.
  // ---------------------------------------------------------------------------
  {
    nsid: 'to.atpota.tracker.challenge',
    table: 'trackerapp_challenge_records',
    conflictKey: 'uri',
    fields: {
      ...same('name', 'description', 'rule', 'visibility'),
      targetValue: 'target_value',
      startDate: 'start_date',
      endDate: 'end_date',
    },
    // Promote the metric unit and the allowlist (the leaderboard enforces it).
    derive: ({ record }) => ({ unit: record?.metric?.unit ?? null, allowlist: record?.allowlist ?? null, record }),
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
          subject_collection: 'to.atpota.tracker.challenge',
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
    nsid: 'to.atpota.tracker.challengeParticipant',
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
          subject_collection: 'to.atpota.tracker.challenge',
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
    nsid: 'to.atpota.tracker.comment',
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
];

// ---- Derived lookups (don't edit) ------------------------------------------

/** Map of nsid -> collection definition. */
export const BY_NSID = new Map(COLLECTIONS.map((c) => [c.nsid, c]));

/** Unique list of NSIDs to subscribe to on the firehose. */
export const WANTED_COLLECTIONS = [...BY_NSID.keys()];

/** Unique list of tables we write to (used for handle backfill, etc.). */
export const ALL_TABLES = [...new Set(COLLECTIONS.map((c) => c.table))];
