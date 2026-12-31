// check-columns.mjs
// Whether the database has every table and column the registry writes. A missing
// column fails every upsert to its table, so the deploy asks this first
// (droplet/deploy.sh). It only reads, and prints names of columns, never rows.
//
//   node --env-file=.env scripts/check-columns.mjs
//
// Exit: 0 all there, 1 something is missing, 2 the database didn't answer.

import { createClient } from '@supabase/supabase-js';
import WebSocket from 'ws';
import { COLLECTIONS } from '../src/collections.js';
import { buildRow } from '../src/mapper.js';

globalThis.WebSocket ??= WebSocket; // as in src/db.js

const { SUPABASE_URL, SUPABASE_KEY } = process.env;
if (!SUPABASE_URL || !SUPABASE_KEY) {
  console.log('SUPABASE_URL and SUPABASE_KEY are not set');
  process.exit(2);
}
const db = createClient(SUPABASE_URL, SUPABASE_KEY, { auth: { persistSession: false }, db: { schema: 'trackerapp' } });

const wanted = new Map(); // table -> Set(column)
for (const def of COLLECTIONS) {
  const event = { did: 'did:plc:none', time_us: 1, commit: { collection: def.nsid, operation: 'create', rkey: 'none', cid: 'none', record: {} } };
  const { row } = buildRow(def, event, 'none');
  const columns = wanted.get(def.table) ?? new Set();
  for (const column of [...Object.keys(row), ...Object.values(def.fields ?? {}), def.conflictKey]) columns.add(column);
  wanted.set(def.table, columns);
}

/** What the database says of these columns: nothing when they are there. */
async function ask(table, columns) {
  const { error, status } = await db.from(table).select(columns.join(',')).limit(1).abortSignal(AbortSignal.timeout(20_000));
  return error ? { code: error.code, status } : null;
}

const MISSING_TABLE = ['42P01', 'PGRST205'];
const MISSING_COLUMN = ['42703', 'PGRST204'];
const missing = [];
for (const [table, columns] of wanted) {
  const wrong = await ask(table, [...columns]);
  if (!wrong) continue;
  if (MISSING_TABLE.includes(wrong.code)) missing.push(table);
  else if (MISSING_COLUMN.includes(wrong.code)) {
    for (const column of columns) if (MISSING_COLUMN.includes((await ask(table, [column]))?.code)) missing.push(`${table}.${column}`);
  } else {
    console.log(`The database didn't answer for ${table} (status ${wrong.status}, code ${wrong.code || 'none'})`);
    process.exit(2);
  }
}
if (missing.length) {
  console.log(missing.join(', '));
  process.exit(1);
}
console.log(`${wanted.size} tables have every column ${COLLECTIONS.length} collections write`);
