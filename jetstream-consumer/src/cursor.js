// cursor.js
// Persists the firehose position (time_us) so restarts resume where we left off.
// Writes are throttled to avoid hammering the disk on every event.
//
// The saved position never runs ahead of the work: an event is held from the
// moment it arrives until every row it produced is written (or dropped for
// good), and the file gets the oldest held time_us while anything is held.
// So a Supabase outage, a crash or a restart mid-flush replays what wasn't
// written instead of skipping it. holdCursor/releaseCursor count, so one event
// can be held by each of its rows.

import fs from 'fs';
import path from 'path';
import { config } from './config.js';
import { logger } from './logger.js';

const cursorPath = path.resolve(process.cwd(), config.cursorFile);

let latest = null; // newest time_us seen
let saved = null; // what the file holds
let lastSave = 0;
const holds = new Map(); // time_us -> count

export function loadCursor() {
  try {
    if (fs.existsSync(cursorPath)) {
      const raw = fs.readFileSync(cursorPath, 'utf8').trim();
      if (raw) {
        logger.info('Loaded cursor', { cursor: raw, file: cursorPath });
        return raw;
      }
    }
  } catch (err) {
    logger.warn('Could not load cursor', { err });
  }
  logger.info('No saved cursor; starting from live tail');
  return null;
}

/** Hold a time_us: the saved cursor stays at or before it until released. */
export function holdCursor(t) {
  if (t == null) return;
  holds.set(t, (holds.get(t) || 0) + 1);
}

/** Release one hold on a time_us. */
export function releaseCursor(t) {
  if (t == null) return;
  const n = holds.get(t);
  if (!n) return;
  if (n <= 1) holds.delete(t);
  else holds.set(t, n - 1);
}

/** The position that is safe to resume from now. */
export function safeCursor() {
  let min = null;
  for (const t of holds.keys()) if (min == null || t < min) min = t;
  if (min != null) return min;
  return latest;
}

/** Record an event's time_us; the file is written at most every cursorSaveIntervalMs. */
export function recordCursor(cursor) {
  if (cursor != null && (latest == null || cursor > latest)) latest = cursor;
  const now = Date.now();
  if (now - lastSave >= config.cursorSaveIntervalMs) {
    flushCursor();
    lastSave = now;
  }
}

export function flushCursor() {
  const at = safeCursor();
  if (at == null || at === saved) return;
  try {
    fs.writeFileSync(cursorPath, String(at));
    saved = at;
    logger.debug('Saved cursor', { cursor: at, held: holds.size });
  } catch (err) {
    logger.error('Failed to save cursor', { err });
  }
}

/** For tests: forget everything held and seen. */
export function _resetCursorState() {
  holds.clear();
  latest = null;
  saved = null;
  lastSave = 0;
}
