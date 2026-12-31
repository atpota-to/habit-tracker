// cursor.js
// Persists the firehose position (time_us) so restarts resume where we left off:
// at the oldest event that isn't in the database yet.

import fs from 'fs';
import path from 'path';
import { config } from './config.js';
import { logger } from './logger.js';

const cursorPath = path.resolve(process.cwd(), config.cursorFile);

/** Whole or not at all: a stop half way through leaves the file as it was, not empty. */
export function saveFile(file, text) {
  fs.writeFileSync(`${file}.new`, text);
  fs.renameSync(`${file}.new`, file);
}

let latest = null;
const underWay = new Set(); // events still being dealt with, in the order they came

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

/**
 * An event came. `work`: the promise of one that isn't done with: it waits for a
 * handle, for a host, or for the account's other events.
 */
export function recordCursor(cursor, work) {
  latest = cursor;
  if (!work) return;
  const event = { cursor };
  const done = () => underWay.delete(event);
  underWay.add(event);
  work.then(done, done);
}

/** Save where a restart has to begin, once what is done with is written: `flush` is the writer's. */
export async function saveCursor(flush) {
  const [oldest] = underWay;
  const cursor = oldest ? Math.min(oldest.cursor, latest) : latest;
  if (cursor == null) return;
  await flush();
  try {
    saveFile(cursorPath, String(cursor));
    logger.debug('Saved cursor', { cursor });
  } catch (err) {
    logger.error('Failed to save cursor', { err });
  }
}
