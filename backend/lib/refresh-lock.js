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
 * is refused, and every copy of the server with a call under way is. One after
 * another under the lock, each would end the tokens the last had just been
 * given, and the ones at the back would wait past the lock's limit and go ahead
 * without it, on a refresh token another is spending: the host takes that for a
 * stolen one and ends the sign-in. So what is replaced is what was refused and
 * nothing else. A call waits for the lock as above, and one whose answer comes
 * back after the new tokens are in the row just uses them. A session held from
 * before a new sign-in signs with the old key and is refused whatever tokens it
 * carries: the new ones are good and are left alone, and its caller restores
 * the account (api/oauth/proxy.js).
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
const { TtlCache } = require('./ttl-cache');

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

/** A token with the key it goes with, as one word: with any other it is refused. */
const pair = (token, jwk) => `${token} ${(jwk && (jwk.x || jwk.n)) || ''}`;

/** The pair a request went out with: its Authorization, and the key in its DPoP proof. */
function sentWith({ headers }) {
  const given = new Headers(headers);
  const [proof] = (given.get('dpop') || '').split('.');
  return pair((given.get('authorization') || '').split(' ')[1], proof && JSON.parse(Buffer.from(proof, 'base64url').toString()).jwk);
}

/**
 * Have `client` (a NodeOAuthClient) take its lock only as above, and return
 * it. Throws when the library no longer has what this stands in for: a server
 * that doesn't start is seen at once, one that quietly changed when it locks
 * is not.
 */
function lockOnlyToRefresh(client) {
  const getter = client && client.sessionGetter;
  if (!getter || typeof getter.getSession !== 'function' || typeof getter.getStored !== 'function' || typeof getter.options?.isStale !== 'function' || typeof client.fetch !== 'function') {
    throw new Error('@atproto/oauth-client has no fetch, or no sessionGetter with getSession, getStored and options.isStale: lib/refresh-lock.js needs them all');
  }

  // What a host has refused here, told as the library tells it. Kept for the
  // hour tokens last, or so: one that is forgotten is refused again.
  const refused = new TtlCache({ ttlMs: 60 * 60 * 1000, max: 1000 });
  const ask = client.fetch;
  client.fetch = async (request, init) => {
    const answer = await ask(request, init);
    if (answer.status === 401 && (answer.headers.get('www-authenticate') || '').includes('error="invalid_token"')) refused.set(sentWith(request), true);
    return answer;
  };
  const wasRefused = ({ tokenSet, dpopKey }) => refused.get(pair(tokenSet.access_token, dpopKey && dpopKey.bareJwk)) === true;
  const waiting = new Map(); // sub -> what every call refused here meanwhile gets
  const { isStale } = getter.options;
  getter.options.isStale = (sub, stored) => (waiting.has(sub) && wasRefused(stored)) || isStale(sub, stored);

  const locked = getter.getSession.bind(getter);
  const read = async (sub, refresh) => {
    if (!signingOut.getStore()) {
      const stored = await getter.getStored(sub); // undefined when it can't be read
      const tokens = stored && stored.tokenSet;
      const hasTime = tokens && tokens.sub === sub && Date.parse(tokens.expires_at) - Date.now() > FRESH_MS;
      if (hasTime && !(refresh === true && wasRefused(stored))) return stored;
    }
    return locked(sub, refresh === true ? 'auto' : refresh);
  };
  getter.getSession = async (sub, refresh = 'auto') => {
    if (refresh !== true) return read(sub, refresh);
    if (!waiting.has(sub)) waiting.set(sub, read(sub, true).finally(() => waiting.delete(sub)));
    return waiting.get(sub);
  };
  return client;
}

module.exports = { FRESH_MS, afterAnyRefresh, lockOnlyToRefresh };
