// A supabase-js lookalike over in-memory tables, for the consumer's tests:
// the calls db.js makes (upsert, delete().in(), select().in(), update().eq()
// .neq(), rpc), PostgREST's answers ({ data, error, status }), and the
// database's rules the consumer has to live with: `indexed_at` and `id` are
// set on insert only, a column type refuses a bad value (22P02, and the whole
// statement fails), and failNext(n) makes the next n calls fail the way an
// outage does.

const INTEGER = new Set(['value', 'target_value', 'claimed_level', 'scale']);
const DATE = new Set(['entry_date']);
const TIMESTAMP = new Set(['created_at', 'updated_at', 'start_date', 'target_date', 'end_date', 'archived_at', 'started_at', 'ended_at']);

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
  const answer = (data = null) => Promise.resolve({ data, error: null, status: 200 });
  const fail = (error, status = 400) => Promise.resolve({ data: null, error, status });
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
      upsert(list, { onConflict = 'uri' } = {}) {
        calls.push({ table, op: 'upsert', n: list.length });
        const o = outage() || absent(table);
        if (o) return o;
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
        return {
          in(col, vals) {
            calls.push({ table, op: 'delete', col, n: vals.length });
            const o = outage() || absent(table);
            if (o) return o;
            const t = rows(table);
            db.set(table, t.filter((r) => !vals.includes(r[col])));
            return answer();
          },
        };
      },
      select(cols) {
        return {
          in(col, vals) {
            calls.push({ table, op: 'select', col, n: vals.length });
            const o = outage() || absent(table);
            if (o) return o;
            const names = cols.split(',');
            return answer(rows(table).filter((r) => vals.includes(r[col])).map((r) => Object.fromEntries(names.map((c) => [c, r[c]]))));
          },
        };
      },
      update(patch) {
        return {
          eq(col, v) {
            return {
              neq(col2, v2) {
                calls.push({ table, op: 'update' });
                const o = outage() || absent(table);
                if (o) return o;
                for (const r of rows(table)) if (r[col] === v && r[col2] !== v2) Object.assign(r, patch);
                return answer();
              },
            };
          },
        };
      },
    };
  }

  function rpc(name, args) {
    calls.push({ op: 'rpc', name, n: args?.p_dids?.length });
    const o = outage();
    if (o) return o;
    if (name !== 'trackerapp_purge_accounts' || gone.has(name)) return fail({ code: 'PGRST202', message: `Could not find the function trackerapp.${name}` }, 404);
    const dids = new Set(args.p_dids);
    let hit = 0;
    for (const [t, list] of db) {
      const col = t === 'trackerapp_notifications' ? 'actor_did' : 'did';
      const keep = list.filter((r) => !dids.has(r[col]));
      if (keep.length !== list.length) hit++;
      db.set(t, keep);
    }
    return answer(hit);
  }

  return {
    from,
    rpc,
    db,
    calls,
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
