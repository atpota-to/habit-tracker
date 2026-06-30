// mapper.js
// Turns a Jetstream commit event + collection definition into a Supabase row.

/** Build the at:// URI for a record. */
export function makeUri(did, collection, rkey) {
  return `at://${did}/${collection}/${rkey}`;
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

  // Base columns present on every table.
  const row = {
    did,
    collection: def.nsid,
    type: record?.$type ?? def.nsid,
    created_at: record?.createdAt || nowIso,
    cid,
    uri,
    indexed_at: nowIso,
    handle: handle || 'unknown',
  };

  // Collection-specific fields: { recordField: dbColumn }.
  for (const [field, column] of Object.entries(def.fields || {})) {
    const value = record?.[field];
    if (value === undefined) {
      row[column] = null;
    } else {
      // NATIVE JSONB: pass objects/arrays through AS-IS. supabase-js serializes
      // them into native jsonb, so `record->>'key'` and `col->>'key'` work in
      // SQL directly — no decode helper needed.
      //
      // NOTE: this is the one deliberate deviation from anisota's consumer,
      // which JSON.stringify()'d every object/array (storing jsonb columns as
      // *string scalars*, jsonb_typeof = 'string'). That "stringified JSONB"
      // contract forces every reader to JSON.parse / decode before `->>` returns
      // anything — the footgun we are avoiding here.
      row[column] = value;
    }
  }

  // Optional derived/computed columns.
  if (typeof def.derive === 'function') {
    Object.assign(row, def.derive({ record, did, collection: def.nsid, rkey }));
  }

  const key = def.conflictKey === 'did' ? did : row[def.conflictKey];
  return { table: def.table, conflictKey: def.conflictKey, key, uri, row };
}
