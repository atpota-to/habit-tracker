// A view a later migration adds, asked first; on an index that doesn't have
// it yet, the name it stood in for. So the app can ship before the SQL, or
// run against an index a migration behind, and read what it read before.
//
//   const res = await onView('trackerapp_profile_entries', 'trackerapp_feed_entries', (from) => from.select('*').eq('did', did))
//
// `ask(from)` builds and awaits one query on `from`, a PostgREST table. A
// view found missing isn't asked for again for five minutes, and then is: an
// app left open (an installed one stays open for days) starts reading the
// view soon after the migration goes in, without a reload. That matters for
// sql/038, whose views are where "kept off feeds" is enforced.
//
// And where the older name REFUSES the app's key inside those five minutes
// (sql/038 closes the challenge board, which is read through its view from
// then on), the migration went in since the view was found missing: the view
// is asked for at once, so a board open while the migration is applied never
// says it didn't load.
import { supabase } from './supabase.js'

export const MISSING_FOR_MS = 5 * 60 * 1000
const missing = new Map() // view → when it was found missing
// PostgREST's and Postgres's "no such relation".
const isMissing = (res) => ['PGRST205', '42P01'].includes(res?.error?.code)
// Postgres's "permission denied".
const isClosed = (res) => res?.error?.code === '42501'

export async function onView(view, fallback, ask, now = Date.now()) {
  const at = missing.get(view)
  if (at === undefined || now - at >= MISSING_FOR_MS) {
    const res = await ask(supabase.from(view))
    if (!isMissing(res)) {
      missing.delete(view)
      return res
    }
    missing.set(view, now)
    return ask(supabase.from(fallback))
  }
  const older = await ask(supabase.from(fallback))
  if (!isClosed(older)) return older
  const res = await ask(supabase.from(view))
  if (isMissing(res)) return older
  missing.delete(view)
  return res
}

/** For the checks: ask for every view again. */
export function forgetViews() {
  missing.clear()
}
