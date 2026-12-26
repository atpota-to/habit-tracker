// order.js
// Every event of one account goes one after another, whichever host sent it: a
// create that waits for a handle would otherwise land after its own delete, and
// the slower host's create would put a deleted record back. Accounts don't wait
// for each other.
// docs/design/account-deletion.md §11.1

import { config } from './config.js';

const chains = new Map(); // did -> the end of what is still to do for it

/**
 * Runs `task` after everything this account still has to do. With nothing to
 * wait for it runs at once, and a task that finishes at once leaves nothing
 * behind. Returns what the task returned, or a promise of it.
 */
export function inOrder(did, task) {
  const before = chains.get(did);
  const out = before ? before.then(task, task) : task();
  if (typeof out?.then !== 'function') return out;
  chains.set(did, out);
  const clean = () => {
    if (chains.get(did) === out) chains.delete(did);
  };
  out.then(clean, clean);
  return out;
}

/** Whether this account still has something to do. */
export const isBusy = (did) => chains.has(did);

/** Waits for what is under way, `ms` at most. Returns how many were left. */
export async function settled(ms) {
  const until = Date.now() + ms;
  while (chains.size && Date.now() < until) {
    let timer;
    const late = new Promise((resolve) => (timer = setTimeout(resolve, until - Date.now())));
    await Promise.race([Promise.allSettled([...chains.values()]), late]);
    clearTimeout(timer);
  }
  return chains.size;
}

// The newest revision seen of each record. `rev` is the repo's own clock, the
// same from every host, and a delete carries it too. Two halves, so that letting
// the oldest go costs nothing: the last config.revCacheMax / 2 records at least.
let recent = new Map(); // uri -> rev
let older = new Map();

/** Whether this is news of the record: false for a repeat, or for a host that is behind. */
export function isNewer(uri, rev) {
  if (!rev) return true;
  const last = recent.get(uri) ?? older.get(uri);
  if (last !== undefined && rev <= last) return false;
  recent.set(uri, rev);
  if (recent.size >= config.revCacheMax / 2) {
    older = recent;
    recent = new Map();
  }
  return true;
}
