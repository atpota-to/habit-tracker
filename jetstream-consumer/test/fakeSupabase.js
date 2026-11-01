// A supabase-js lookalike over in-memory tables, for the consumer's tests:
// the calls db.js makes (upsert, delete().in() and .eq(), select().in(), a
// page with select().eq().gt().order().limit(), update().eq().neq(), rpc),
// PostgREST's answers ({ data, error, status }), and the database's rules
// the consumer has to live with: `indexed_at` and
// `id` are set on insert only unless a row names `indexed_at`; a batch upsert
// names the union of its rows' columns and writes NULL where a row leaves one
// out (supabase-js and PostgREST do), and `indexed_at` is NOT NULL (23502); a
// column type refuses a bad value (22P02, and the whole statement fails);
// failNext(n) makes the next n calls fail the way an outage does. The purge
// RPC does what sql/025's trackerapp_purge_accounts does.

const INTEGER = new Set(['value', 'target_value', 'claimed_level', 'scale']);
const DATE = new Set(['entry_date']);
const TIMESTAMP = new Set(['created_at', 'updated_at', 'start_date', 'target_date', 'end_date', 'archived_at', 'started_at', 'ended_at', 'indexed_at', 'purged_at']);
const NOTIFICATIONS = 'trackerapp_notifications';
const INACTIVE = 'trackerapp_inactive_accounts';
// The backend's private tables (sql/024), keyed by did; not record tables.
const PUSH = ['trackerapp_push_subscriptions', 'trackerapp_push_schedules'];

function refuse(row) {
  for (const [k, v] of Object.entries(row)) {
    if (v == null) continue;
    if (INTEGER.has(k) && !Number.isInteger(v)) return `invalid input syntax for type bigint: "${v}"`;
    if (DATE.has(k) && !/^\d{4}-\d{2}-\d{2}$/.test(v)) return `invalid input syntax for type date: "${v}"`;
    if (TIMESTAMP.has(k) && !Number.isFinite(Date.parse(v))) return `invalid input syntax for type timestamp with time zone: "${v}"`;
    if (JSON.stringify(v).includes('\\u0000')) return 'unsupported Unicode escape sequence';
  }
  return null;
}

export function fakeSupabase({ tables = [], missing = [] } = {}) {
  const db = new Map(tables.map((t) => [t, []]));
  const gone = new Set(missing);
  const calls = [];
  let failing = 0;
  let seq = 0;
  let clock = Date.parse('2026-10-31T12:00:00.000Z');

  const rows = (t) => {
    if (!db.has(t)) db.set(t, []);
    return db.get(t);
  };
  const refused = []; // the SQLSTATE of every statement refused
  const answer = (data = null) => Promise.resolve({ data, error: null, status: 200 });
  const fail = (error, status = 400) => {
    if (error.code) refused.push(error.code);
    return Promise.resolve({ data: null, error, status });
  };
  const outage = () => {
    if (failing > 0) {
      failing--;
      return fail({ message: 'TypeError: fetch failed', code: '' }, 0);
    }
    return null;
  };
  const absent = (t) => (gone.has(t) ? fail({ code: 'PGRST205', message: `Could not find the table 'trackerapp.${t}' in the schema cache` }, 404) : null);

  function from(table) {
    return {
      upsert(given, { onConflict = 'uri' } = {}) {
        calls.push({ table, op: 'upsert', n: given.length });
        const o = outage() || absent(table);
        if (o) return o;
        // The batch names the union of its rows' columns; a row without one writes NULL.
        const cols = [...new Set(given.flatMap((r) => Object.keys(r)))];
        const list = given.map((r) => Object.fromEntries(cols.map((c) => [c, r[c] === undefined ? null : r[c]])));
        if (list.some((r) => 'indexed_at' in r && r.indexed_at == null)) {
          return fail({ code: '23502', message: 'null value in column "indexed_at" violates not-null constraint' });
        }
        for (const r of list) {
          const why = refuse(r);
          if (why) return fail({ code: '22P02', message: why });
        }
        const keys = list.map((r) => r[onConflict]);
        if (new Set(keys).size !== keys.length) return fail({ code: '21000', message: 'ON CONFLICT DO UPDATE command cannot affect row a second time' });
        const t = rows(table);
        const at = new Date((clock += 1000)).toISOString(); // one transaction, one NOW()
        for (const r of list) {
          const i = t.findIndex((x) => x[onConflict] === r[onConflict]);
          if (i >= 0) t[i] = { ...t[i], ...r };
          else t.push({ id: ++seq, indexed_at: at, ...r });
        }
        return answer();
      },
      delete() {
        const filters = [];
        const run = () => {
          calls.push({ table, op: 'delete', col: filters.map((f) => f.col).join(','), n: filters[0]?.n ?? 0 });
          const o = outage() || absent(table);
          if (o) return o;
          db.set(table, rows(table).filter((r) => !filters.every((f) => f.test(r))));
          return answer();
        };
        const q = {
          in(col, vals) {
            filters.push({ col, n: vals.length, test: (r) => vals.includes(r[col]) });
            return q;
          },
          eq(col, v) {
            filters.push({ col, n: 1, test: (r) => r[col] === v });
            return q;
          },
          then(resolve, reject) {
            return run().then(resolve, reject);
          },
        };
        return q;
      },
      select(cols) {
        const names = cols.split(',');
        const pick = (list) => list.map((r) => Object.fromEntries(names.map((c) => [c, r[c]])));
        // A page: .eq() filters, .gt() after a key, .order() and .limit(), awaited.
        const filters = [];
        let order = null;
        let limit = Infinity;
        const page = {
          eq(col, v) {
            filters.push((r) => r[col] === v);
            return page;
          },
          gt(col, v) {
            filters.push((r) => r[col] > v);
            return page;
          },
          order(col, { ascending = true } = {}) {
            order = { col, ascending };
            return page;
          },
          limit(n) {
            limit = n;
            return page;
          },
          then(resolve, reject) {
            calls.push({ table, op: 'select', col: 'page', n: limit });
            const o = outage() || absent(table);
            if (o) return o.then(resolve, reject);
            let list = rows(table).filter((r) => filters.every((f) => f(r)));
            if (order) list = [...list].sort((a, b) => (a[order.col] < b[order.col] ? -1 : a[order.col] > b[order.col] ? 1 : 0) * (order.ascending ? 1 : -1));
            return answer(pick(list.slice(0, limit))).then(resolve, reject);
          },
        };
        return {
          ...page,
          in(col, vals) {
            calls.push({ table, op: 'select', col, n: vals.length });
            const o = outage() || absent(table);
            if (o) return o;
            return answer(pick(rows(table).filter((r) => vals.includes(r[col]))));
          },
        };
      },
      update(patch) {
        // .eq() / .in() / .neq() filters, awaited. PostgREST's neq is SQL's
        // <>, so a NULL never matches it.
        const filters = [];
        const q = {
          eq(col, v) {
            filters.push((r) => r[col] === v);
            return q;
          },
          in(col, vals) {
            filters.push((r) => vals.includes(r[col]));
            return q;
          },
          neq(col, v) {
            filters.push((r) => r[col] != null && r[col] !== v);
            return q;
          },
          then(resolve, reject) {
            calls.push({ table, op: 'update', patch });
            const o = outage() || absent(table);
            if (o) return o.then(resolve, reject);
            for (const r of rows(table)) if (filters.every((f) => f(r))) Object.assign(r, patch);
            return answer().then(resolve, reject);
          },
        };
        return q;
      },
    };
  }

  // sql/025's trackerapp_purge_accounts(p_dids, p_statuses, p_remember).
  function rpc(name, args) {
    calls.push({ op: 'rpc', name, n: args?.p_dids?.length, args });
    const o = outage();
    if (o) return o;
    if (name !== 'trackerapp_purge_accounts' || gone.has(name)) return fail({ code: 'PGRST202', message: `Could not find the function trackerapp.${name}` }, 404);
    // One status per DID (the last given wins); remembered if any copy asks.
    const last = new Map();
    (args.p_dids || []).forEach((d, i) => {
      if (!d) return;
      const prev = last.get(d);
      last.set(d, { status: args.p_statuses?.[i] ?? null, remember: !!args.p_remember?.[i] || !!prev?.remember });
    });
    const hit = new Set();
    for (const [t, list] of db) {
      if (t === INACTIVE || PUSH.includes(t)) continue;
      const col = t === NOTIFICATIONS ? 'actor_did' : 'did';
      db.set(t, list.filter((r) => !(last.has(r[col]) && hit.add(r[col]))));
    }
    const deleted = new Set([...last].filter(([, x]) => x.status === 'deleted').map(([d]) => d));
    db.set(NOTIFICATIONS, rows(NOTIFICATIONS).filter((r) => !deleted.has(r.recipient_did)));
    for (const t of PUSH) if (db.has(t)) db.set(t, rows(t).filter((r) => !deleted.has(r.did)));
    const inactive = rows(INACTIVE).filter((r) => !deleted.has(r.did));
    for (const [did, x] of last) {
      if (x.status === 'deleted' || !(hit.has(did) || x.remember)) continue;
      const row = { did, status: x.status, purged_at: new Date((clock += 1000)).toISOString() };
      const i = inactive.findIndex((r) => r.did === did);
      if (i >= 0) inactive[i] = row;
      else inactive.push(row);
    }
    db.set(INACTIVE, inactive);
    return answer(hit.size);
  }

  return {
    from,
    rpc,
    db,
    calls,
    refused,
    rows,
    failNext(n) {
      failing = n;
    },
    drop(table) {
      gone.add(table);
    },
    restore(table) {
      gone.delete(table);
    },
  };
}
