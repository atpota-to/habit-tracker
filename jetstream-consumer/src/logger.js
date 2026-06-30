// logger.js
// Tiny dependency-free leveled logger.
//
// A firehose consumer that logs a line for EVERY event can grow syslog past
// gigabytes and fill the host's disk. This logger defaults to `info` and keeps
// all per-record/per-event chatter at `debug`/`trace`, so production stays quiet
// unless you opt in via LOG_LEVEL.

const LEVELS = { error: 0, warn: 1, info: 2, debug: 3, trace: 4 };

const envLevel = (process.env.LOG_LEVEL || 'info').toLowerCase();
const threshold = LEVELS[envLevel] ?? LEVELS.info;

// Structured single-line output. systemd already stamps the time, so we keep
// lines compact; set LOG_JSON=true for machine-readable logs.
const asJson = (process.env.LOG_JSON || 'false').toLowerCase() === 'true';

function emit(level, msg, fields) {
  if (LEVELS[level] > threshold) return;

  if (asJson) {
    const line = { level, msg, ...(fields || {}) };
    (level === 'error' || level === 'warn' ? console.error : console.log)(JSON.stringify(line));
    return;
  }

  let line = `[${level.toUpperCase()}] ${msg}`;
  if (fields && Object.keys(fields).length > 0) {
    const parts = Object.entries(fields).map(([k, v]) => {
      if (v instanceof Error) return `${k}=${v.message}`;
      if (typeof v === 'object' && v !== null) return `${k}=${JSON.stringify(v)}`;
      return `${k}=${v}`;
    });
    line += ` { ${parts.join(', ')} }`;
  }
  (level === 'error' || level === 'warn' ? console.error : console.log)(line);
}

export const logger = {
  error: (msg, fields) => emit('error', msg, fields),
  warn: (msg, fields) => emit('warn', msg, fields),
  info: (msg, fields) => emit('info', msg, fields),
  debug: (msg, fields) => emit('debug', msg, fields),
  trace: (msg, fields) => emit('trace', msg, fields),
  level: envLevel,
};
