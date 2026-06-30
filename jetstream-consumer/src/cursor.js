// cursor.js
// Persists the firehose position (time_us) so restarts resume where we left off.
// Writes are throttled to avoid hammering the disk on every event.

import fs from 'fs';
import path from 'path';
import { config } from './config.js';
import { logger } from './logger.js';

const cursorPath = path.resolve(process.cwd(), config.cursorFile);

let pending = null;
let lastSave = 0;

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

/** Record the latest cursor; flushed to disk at most every cursorSaveIntervalMs. */
export function recordCursor(cursor) {
  pending = cursor;
  const now = Date.now();
  if (now - lastSave >= config.cursorSaveIntervalMs) {
    flushCursor();
    lastSave = now;
  }
}

export function flushCursor() {
  if (pending == null) return;
  try {
    fs.writeFileSync(cursorPath, String(pending));
    logger.debug('Saved cursor', { cursor: pending });
  } catch (err) {
    logger.error('Failed to save cursor', { err });
  }
}
