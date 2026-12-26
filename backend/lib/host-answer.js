/**
 * Reading an account host's answer: the parts of it the app acts on
 * (docs/design/account-deletion.md §9.2). Pure, no dependencies.
 */

// Our own error codes, on which the app signs someone out or asks for a new
// sign-in. A host is a stranger's server: one of these as ITS error name would
// do that to everyone it serves.
const OUR_CODES = new Set(['DATA_DELETED', 'FRONTEND_SESSION_INVALID', 'OAUTH_SESSION_MISSING', 'SCOPE_MISSING']);

/** A host's error name as we pass it on: one of our own becomes HOST_ERROR. */
function hostErrorCode(name) {
  return OUR_CODES.has(name) ? 'HOST_ERROR' : name;
}

/** Headers as a function of a lower-case name, from a Headers or a plain object. */
function reader(headers) {
  if (!headers) return () => null;
  if (typeof headers.get === 'function') return (name) => headers.get(name);
  const byName = {};
  for (const [k, v] of Object.entries(headers)) byName[k.toLowerCase()] = Array.isArray(v) ? v[0] : v;
  return (name) => byName[name] ?? null;
}

const count = (v) => (typeof v === 'string' && /^\s*\d{1,15}\s*$/.test(v) ? Number(v) : null);

/**
 * `{ limit, remaining, resetIn }` from the host's RateLimit-* headers, or null
 * when it sent none. `RateLimit-Reset` is a moment on the host's clock, so
 * `resetIn` (seconds) is that less the same answer's `Date`: neither ours nor
 * the device's clock is trusted. A small number is already a number of seconds
 * (the IETF draft's form).
 */
function rateLimitOf(headers, nowMs = Date.now()) {
  const get = reader(headers);
  const limit = count(get('ratelimit-limit'));
  const remaining = count(get('ratelimit-remaining'));
  const reset = count(get('ratelimit-reset'));
  if (limit === null || remaining === null || reset === null) return null;
  const date = Date.parse(get('date') || '');
  const at = Math.floor((Number.isFinite(date) ? date : nowMs) / 1000);
  return { limit, remaining, resetIn: reset < 1e9 ? reset : Math.max(0, reset - at) };
}

/** Seconds to wait after a 429: its Retry-After, else when the limit resets, else a minute. */
function retryAfterOf(headers, nowMs = Date.now()) {
  const get = reader(headers);
  const after = get('retry-after');
  const seconds = count(after);
  if (seconds !== null) return seconds;
  const until = after ? Date.parse(after) : NaN;
  if (Number.isFinite(until)) {
    const date = Date.parse(get('date') || '');
    return Math.max(0, Math.ceil((until - (Number.isFinite(date) ? date : nowMs)) / 1000));
  }
  const limit = rateLimitOf(headers, nowMs);
  return limit ? limit.resetIn : 60;
}

module.exports = { OUR_CODES, hostErrorCode, rateLimitOf, retryAfterOf };
