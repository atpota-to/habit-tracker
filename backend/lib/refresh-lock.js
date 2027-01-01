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
  if (!getter || typeof getter.getSession !== 'function' || typeof getter.getStored !== 'function') {
    throw new Error('@atproto/oauth-client has no sessionGetter with getSession and getStored: lib/refresh-lock.js needs both');
  }
  const locked = getter.getSession.bind(getter);
  const forced = new Map();
  getter.getSession = async (sub, refresh = 'auto') => {
    // The host refused tokens that have time left. Every call under way is
    // refused with them, and would refresh in its turn, each ending the tokens
    // the one before had just been given. One does, and they all use what it got.
    if (refresh === true) {
      if (!forced.has(sub)) forced.set(sub, locked(sub, true).finally(() => forced.delete(sub)));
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
