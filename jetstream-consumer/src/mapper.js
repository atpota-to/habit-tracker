// mapper.js
// Turns a Jetstream commit event + collection definition into a Supabase row.
//
// Records come from anyone on the network and no PDS checks them against this
// app's lexicons, so every value is made safe for its column here: a row that
// Postgres would refuse fails the whole batch it is written in (db.js then
// splits the batch to find it, but it is cheaper never to send one).
//   * integer columns take a safe integer, else null;
//   * timestamp columns take an RFC 3339 datetime (or one Date can read), else
//     null; a date column takes a real YYYY-MM-DD, else null;
//   * text columns take a string (a number or boolean as its text), else null;
//   * every string, in any column or nested in jsonb, loses NUL characters
//     and unpaired surrogates, which Postgres can't store.
// `indexed_at` is left out: the column's DEFAULT stamps it when the row is
// first inserted and an upsert of an edit or a replay leaves it alone, so an
// edited entry, a reconnect or a backfill re-run doesn't move old activity to
// the top of the feeds. The one exception is a read-back of an account that
// was purged and came back: its rows are inserted again, so ingest.js sets
// their `indexed_at` to when the record happened.

/** Build the at:// URI for a record. */
export function makeUri(did, collection, rkey) {
  return `at://${did}/${collection}/${rkey}`;
}

// Columns that aren't text, by type (every table; sql/010 onwards).
const TIMESTAMP_COLUMNS = new Set(['created_at', 'updated_at', 'start_date', 'target_date', 'end_date', 'archived_at', 'started_at', 'ended_at']);
const DATE_COLUMNS = new Set(['entry_date']);
const BIGINT_COLUMNS = new Set(['value', 'target_value']);
const INT_COLUMNS = new Set(['claimed_level', 'scale']);
const BOOLEAN_COLUMNS = new Set(['auto', 'backfill']);
const JSONB_COLUMNS = new Set([
  'record', 'milestones', 'goal', 'rating', 'vocabulary', 'fields', 'rollups', 'categories',
  'round_fields', 'scoring', 'members', 'allowlist', 'template', 'rounds',
]);

// NUL, and a surrogate half without its pair: neither survives into text or jsonb.
const UNSTORABLE = /\u0000|[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/g;

/** A string Postgres can store. */
export function cleanString(s) {
  return typeof s === 'string' ? s.replace(UNSTORABLE, '') : s;
}

/** A JSON value with every string (keys too) made storable. */
export function cleanJson(v, depth = 0) {
  if (typeof v === 'string') return cleanString(v);
  if (v === null || typeof v !== 'object') return typeof v === 'number' && !Number.isFinite(v) ? null : v;
  if (depth > 64) return null;
  if (Array.isArray(v)) return v.map((x) => cleanJson(x, depth + 1));
  const out = {};
  for (const [k, x] of Object.entries(v)) {
    if (x === undefined) continue;
    out[cleanString(k)] = cleanJson(x, depth + 1);
  }
  return out;
}

const pad = (n, w = 2) => String(n).padStart(w, '0');
function realDay(y, m, d) {
  if (y < 1 || y > 9999 || m < 1 || m > 12 || d < 1) return false;
  const dt = new Date(Date.UTC(2000, m - 1, d)); // any leap year works for the day check
  dt.setUTCFullYear(y);
  return dt.getUTCMonth() === m - 1 && dt.getUTCDate() === d;
}

/** A YYYY-MM-DD that is a real day, else null. */
export function toDate(v) {
  if (typeof v !== 'string') return null;
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(v);
  if (!m || !realDay(+m[1], +m[2], +m[3])) return null;
  return v;
}

const RFC3339 = /^(\d{4})-(\d{2})-(\d{2})[Tt ](\d{2}):(\d{2}):(\d{2})(\.\d{1,9})?([Zz]|[+-](\d{2}):(\d{2}))$/;

/** An instant Postgres accepts as timestamptz, else null. */
export function toTimestamp(v) {
  if (typeof v !== 'string' || v.length > 64) return null;
  const m = RFC3339.exec(v);
  if (m) {
    const [, y, mo, d, h, mi, s, , , oh] = m;
    if (realDay(+y, +mo, +d) && +h <= 23 && +mi <= 59 && +s <= 59 && (oh === undefined || +oh <= 14)) return v;
  }
  // Something Date can read (a date alone, another layout): its UTC instant.
  const t = Date.parse(v);
  if (!Number.isFinite(t)) return null;
  const dt = new Date(t);
  const y = dt.getUTCFullYear();
  if (y < 1 || y > 9999) return null;
  return `${pad(y, 4)}-${pad(dt.getUTCMonth() + 1)}-${pad(dt.getUTCDate())}T${pad(dt.getUTCHours())}:${pad(dt.getUTCMinutes())}:${pad(dt.getUTCSeconds())}.${pad(dt.getUTCMilliseconds(), 3)}Z`;
}

/** A value fit for `column`. */
export function coerceColumn(column, v) {
  if (v === undefined || v === null) return null;
  if (JSONB_COLUMNS.has(column)) return cleanJson(v);
  if (TIMESTAMP_COLUMNS.has(column)) return toTimestamp(v);
  if (DATE_COLUMNS.has(column)) return toDate(v);
  if (BIGINT_COLUMNS.has(column)) return Number.isSafeInteger(v) ? v : null;
  if (INT_COLUMNS.has(column)) return Number.isInteger(v) && v >= -2147483648 && v <= 2147483647 ? v : null;
  if (BOOLEAN_COLUMNS.has(column)) return typeof v === 'boolean' ? v : null;
  if (typeof v === 'string') return cleanString(v);
  if (typeof v === 'number') return Number.isFinite(v) ? String(v) : null;
  if (typeof v === 'boolean') return String(v);
  return null; // an object or array where text belongs
}

/**
 * Build a row from a create/update commit.
 * @returns {{ table: string, conflictKey: string, key: string, uri: string, row: object }}
 */
export function buildRow(def, event, handle) {
  const { did } = event;
  const { rkey, record, cid } = event.commit;
  const nowIso = new Date().toISOString();
  const uri = makeUri(did, def.nsid, rkey);

  // Base columns present on every table (indexed_at is the column's DEFAULT).
  const row = {
    did,
    collection: def.nsid,
    type: record?.$type ?? def.nsid,
    created_at: record?.createdAt || nowIso,
    cid,
    uri,
    handle: handle || 'unknown',
  };

  // Collection-specific fields: { recordField: dbColumn }.
  for (const [field, column] of Object.entries(def.fields || {})) {
    const value = record?.[field];
    // NATIVE JSONB: objects/arrays pass through (cleaned, not stringified), so
    // `record->>'key'` and `col->>'key'` work in SQL directly. This is the
    // one deliberate deviation from anisota's consumer, which stored jsonb
    // columns as stringified scalars that every reader had to decode.
    row[column] = value === undefined ? null : value;
  }

  // Optional derived/computed columns.
  if (typeof def.derive === 'function') {
    Object.assign(row, def.derive({ record, did, collection: def.nsid, rkey }));
  }

  for (const [column, value] of Object.entries(row)) row[column] = coerceColumn(column, value);
  if (!row.created_at) row.created_at = nowIso; // a createdAt Postgres can't read
  if (typeof row.type !== 'string') row.type = def.nsid;

  const key = def.conflictKey === 'did' ? did : row[def.conflictKey];
  return { table: def.table, conflictKey: def.conflictKey, key, uri, row };
}

/** A derived notification row (collections.js notify()) made safe the same way. */
export function cleanNotification(n) {
  const out = {};
  for (const [k, v] of Object.entries(n || {})) out[k] = coerceColumn(k, v);
  return out;
}
