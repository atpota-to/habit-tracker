/**
 * When the OAuth library takes the account's lock.
 *
 * A refresh token works once, so two copies of this server must never spend
 * the same one: `requestLock` (lib/oauth-storage.js) lets one at a time in.
 * The library takes it for more than that. It asks for the account's tokens
 * before every call to a host and reads them under the lock each time, whether
 * or not they need refreshing: two more trips to the database for every call,
 * and a page that asks for twenty things at once has them answered one by one.
 *
 * So tokens with more than FRESH_MS left are read without it. That is safe:
 * the library never refreshes on its own with more than 40 seconds left (10,
 * and up to 30 at random), so the tokens read here are at least five seconds
 * from being replaced. Anything else (tokens near their end or past it, no
 * row, one that can't be read, one with no date) goes to the library's own
 * call, which reads the row again once it holds the lock: whoever waited finds
 * the new tokens there and refreshes nothing.
 *
 * Tokens the host refuses though they have time left are refreshed by whoever
 * is refused, and every copy of the server with a call under way is, at once.
 * One after another under the lock, each would end the tokens the last had just
 * been given, and the ones at the back would wait past the lock's limit and go
 * ahead without it, on a refresh token another is spending: the host takes that
 * for a stolen one and ends the sign-in. So the lock is waited for as above,
 * and only the tokens that were there to begin with are replaced.
 *
 * The row is still read for every call, never kept and never shared between
 * two: it is what stops a request for an account whose row has just gone
 * (docs/design/account-deletion.md §9.3).
 *
 * `sessionGetter` is not part of the library's public types, which is why
 * package.json pins its version. scripts/check-refresh-lock.mjs runs the real
 * library through this.
 */

const { AsyncLocalStorage } = require('node:async_hooks');

/** More than the library's 40 seconds, with room for a call already on its way. */
const FRESH_MS = 45 * 1000;

const signingOut = new AsyncLocalStorage();

/**
 * Run a sign-out, or a sign-in's callback, which ends the sign-in before it.
 * Inside it every read of the tokens takes the lock, as the library has it, so
 * it waits for a refresh under way. Without the wait it could give back the old
 * tokens while the new ones are being stored: the host would be left with a
 * sign-in that nothing here knows of, and a new sign-in's tokens would be
 * written over by the old one's.
 */
function afterAnyRefresh(fn) {
  return signingOut.run(true, fn);
}

/**
 * Have `client` (a NodeOAuthClient) take its lock only as above, and return
 * it. Throws when the library no longer has what this stands in for: a server
 * that doesn't start is seen at once, one that quietly changed when it locks
 * is not.
 */
function lockOnlyToRefresh(client) {
  const getter = client && client.sessionGetter;
  if (!getter || typeof getter.getSession !== 'function' || typeof getter.getStored !== 'function' || typeof getter.options?.isStale !== 'function') {
    throw new Error('@atproto/oauth-client has no sessionGetter with getSession, getStored and options.isStale: lib/refresh-lock.js needs them all');
  }
  const locked = getter.getSession.bind(getter);
  const { isStale } = getter.options;
  const refused = new Map(); // sub -> the access token to replace, time left or not
  getter.options.isStale = (sub, stored) => (refused.has(sub) && refused.get(sub) === stored.tokenSet.access_token) || isStale(sub, stored);
  const replace = async (sub) => {
    const stored = await getter.getStored(sub);
    const token = stored && stored.tokenSet && stored.tokenSet.access_token;
    if (!token) return locked(sub, true);
    refused.set(sub, token);
    try {
      return await locked(sub, 'auto');
    } finally {
      refused.delete(sub);
    }
  };
  const forced = new Map();
  getter.getSession = async (sub, refresh = 'auto') => {
    // The host refused tokens that have time left. Every call under way here
    // shares one answer; between copies, the first to hold the lock refreshes.
    if (refresh === true) {
      if (!forced.has(sub)) forced.set(sub, replace(sub).finally(() => forced.delete(sub)));
      return forced.get(sub);
    }
    if (!signingOut.getStore()) {
      const stored = await getter.getStored(sub); // undefined when it can't be read
      const tokens = stored && stored.tokenSet;
      if (tokens && tokens.sub === sub && Date.parse(tokens.expires_at) - Date.now() > FRESH_MS) return stored;
    }
    return locked(sub, refresh);
  };
  return client;
}

module.exports = { FRESH_MS, afterAnyRefresh, lockOnlyToRefresh };
