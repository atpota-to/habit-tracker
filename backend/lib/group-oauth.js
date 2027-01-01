/**
 * Signing the app in AS an Atmosphere Group, one person at a time.
 *
 * An Atmosphere Group is an account of its own on a group host, and the host
 * is that account's OAuth server: an app runs ordinary atproto OAuth against
 * it, the host sends the browser to its console, a member signs in there as
 * themselves and approves, and the app gets a session for the GROUP, narrowed
 * to what that member's roles allow (spec §6; group-host's
 * docs/design/signing-in.md). This app keeps one such session per (person,
 * group): "per-person sessions" in the spec's words, so the host, not this
 * app, decides what each person may do as the group.
 *
 * Why not the main OAuth client: it keys sessions by the account they're for
 * (`sub`), and here every person who manages a group gets a session whose sub
 * is the same group DID. In one shared client they'd overwrite each other in
 * the store, and its in-flight dedup (one restore per sub at a time) could
 * hand one person's group session to another. So each person gets a client of
 * their own whose session store namespaces its keys by them
 * (`group:<person>::<group>`, in the same table), and the callback learns whose
 * flow it is from a note written beside the library's state when the flow
 * started (`group-owner:<state>`).
 *
 * The callback also checks WHO approved: the host names the approving member
 * beside the tokens (`member`, a field the OAuth client doesn't keep, so a
 * fetch wrapper reads it). A link to approve the app for your group, sent by
 * someone else, would otherwise leave them holding a session your roles
 * granted. A session approved by anyone but the person who started the flow is
 * given back at once, and so is one whose host names nobody.
 *
 * A browser may ask for the same return twice (a reload, a navigation the phone
 * re-issues while the first is still working). The first spends the state, so
 * how it ended is kept beside it for a few minutes (`group-return:<state>`: the
 * way back and the group, never a session) and the repeat is told the same.
 */

const { AsyncLocalStorage } = require('async_hooks');
const { NodeOAuthClient } = require('@atproto/oauth-client-node');
const { JoseKey } = require('@atproto/jwk-jose');
const config = require('./config');
const { publicFetch } = require('./hosts');
const { sessionStore, stateStore, requestLock, REPLAY_TTL_MS, REPLAY_WAIT_MS, REPLAY_POLL_MS } = require('./oauth-storage');
const { afterAnyRefresh, lockOnlyToRefresh } = require('./refresh-lock');
const { TtlCache } = require('./ttl-cache');

const OWNER_PREFIX = 'group-owner:';
const RETURN_PREFIX = 'group-return:';
const SESSION_PREFIX = 'group:';

// Per request: the member the host named in its token response.
const tokenContext = new AsyncLocalStorage();

async function memberReadingFetch(input, init) {
  // The group's host, and the server it names to sign in at: a stranger's word.
  const res = await publicFetch(input, init);
  const ctx = tokenContext.getStore();
  if (ctx && res.ok) {
    try {
      const url = new URL(typeof input === 'string' || input instanceof URL ? String(input) : input.url);
      if (url.pathname.endsWith('/oauth/token')) {
        const body = await res.clone().json();
        if (typeof body?.member === 'string') ctx.member = body.member;
      }
    } catch {
      // Not JSON, or not a token response: nothing to read.
    }
  }
  return res;
}

function sessionKey(personDid, groupDid) {
  return `${SESSION_PREFIX}${personDid}::${groupDid}`;
}

/** The main store, with every key under this person's prefix. */
function personSessionStore(personDid) {
  return {
    get: (sub) => sessionStore.get(sessionKey(personDid, sub)),
    set: (sub, value) => sessionStore.set(sessionKey(personDid, sub), value),
    // The main store ignores the library's deletes (see oauth-storage.js);
    // signing out of a group deletes for real, through forget().
    del: (sub) => sessionStore.del(sessionKey(personDid, sub)),
  };
}

/** The shared state store, plus a note of whose flow each state is. */
function ownerNotingStateStore(personDid) {
  return {
    get: (key) => stateStore.get(key),
    set: async (key, value) => {
      await stateStore.set(key, value);
      await stateStore.set(`${OWNER_PREFIX}${key}`, { personDid });
    },
    del: (key) => stateStore.del(key),
  };
}

let keysetPromise = null;
function keyset() {
  if (!keysetPromise) {
    keysetPromise = Promise.all(
      (config.oauthPrivateKeys || []).map((jwk) => JoseKey.fromImportable(jwk, jwk.kid).catch(() => null)),
    ).then((keys) => keys.filter(Boolean));
  }
  return keysetPromise;
}

const clients = new TtlCache({ ttlMs: 15 * 60 * 1000, max: 300 });

async function clientFor(personDid) {
  const cached = clients.get(personDid);
  if (cached) return cached;
  // The handle resolver the main client uses (DNS, then an HTTP fallback),
  // without importing the wrapper's instance (and its initialization).
  const main = require('./oauth-client');
  // The library names its lock by the group, so everyone who runs the group
  // waits in one queue for it: only to refresh, then.
  const client = lockOnlyToRefresh(new NodeOAuthClient({
    clientMetadata: config.clientMetadata,
    keyset: await keyset(),
    stateStore: ownerNotingStateStore(personDid),
    sessionStore: personSessionStore(personDid),
    requestLock,
    handleResolver: main.createHandleResolverWithFallback(),
    fetch: memberReadingFetch,
  }));
  clients.set(personDid, client);
  return client;
}

/**
 * The address to send the browser to, to sign the app in as `group` (a DID or
 * a handle). The host's console offers that group (the DID rides as
 * login_hint) and asks the person to approve.
 */
async function startGroupSignIn(personDid, group, appState = {}) {
  if (!config.groupsEnabled) throw Object.assign(new Error('Groups are off on this server'), { status: 503 });
  const client = await clientFor(personDid);
  const url = await client.authorize(group, {
    scope: config.GROUP_SESSION_SCOPE,
    redirect_uri: config.groupRedirectUri,
    state: JSON.stringify({ ...appState, personDid, group, at: Date.now() }),
  });
  return url instanceof URL ? url.toString() : String(url);
}

/** Our own state (JSON) as an object, {} for anything else. */
function stateOf(text) {
  try {
    return JSON.parse(text || '{}') || {};
  } catch {
    return {};
  }
}

/** Keep where a return stands, or forget it (null). Best effort: a sign-in that worked must not fail here. */
async function noteReturn(stateKey, note) {
  const key = `${RETURN_PREFIX}${stateKey}`;
  try {
    await (note ? stateStore.set(key, note, REPLAY_TTL_MS) : stateStore.del(key));
  } catch (error) {
    console.warn('⚠️ [Groups] could not note a return:', error.message);
  }
}

/**
 * How the return for this state ended, { redirect, group }, for a repeat of it;
 * null for one that didn't sign anyone in, or that was never here. One still
 * being worked on is waited for, as a repeat of the main callback waits
 * (oauth-storage.js#CallbackReplayStore).
 */
async function recallReturn(stateKey) {
  if (!stateKey) return null;
  const deadline = Date.now() + REPLAY_WAIT_MS;
  for (;;) {
    const note = await stateStore.get(`${RETURN_PREFIX}${stateKey}`).catch(() => null);
    if (note?.group) return note;
    if (!note || Date.now() + REPLAY_POLL_MS >= deadline) return null;
    await new Promise((resolve) => setTimeout(resolve, REPLAY_POLL_MS));
  }
}

/**
 * Finish a group sign-in from the host's redirect. Resolves
 * { personDid, groupDid, scope, appState }, or throws with `code`:
 * 'unknown_state' (expired, already spent or not ours: see recallReturn),
 * 'refused' (the host said no, or the code couldn't be exchanged), 'not_you'
 * (someone else approved), 'nobody_named' (the host doesn't say who did). The
 * last three carry `appState`, so the callback knows where the sign-in was
 * asked for.
 */
async function finishGroupSignIn(params) {
  const stateKey = params.get('state');
  const owner = stateKey ? await stateStore.get(`${OWNER_PREFIX}${stateKey}`) : null;
  if (!owner?.personDid) throw Object.assign(new Error('This sign-in has expired. Try again.'), { code: 'unknown_state' });
  // Before that note goes, so that a repeat which finds it gone knows to wait.
  await noteReturn(stateKey, { working: true });
  await stateStore.del(`${OWNER_PREFIX}${stateKey}`);

  const client = await clientFor(owner.personDid);
  const ctx = {};
  let done;
  try {
    // Only a sign-in may make a session's row (oauth-storage.js#whileSigningIn),
    // and it waits for a refresh of the one before, as the main client's does.
    done = await afterAnyRefresh(() => sessionStore.whileSigningIn(() =>
      tokenContext.run(ctx, () => client.callback(params, { redirect_uri: config.groupRedirectUri }))));
  } catch (error) {
    // The library puts our state on its error once it has read (and spent) the
    // state's row. Only that and the message go on: its error holds the
    // callback's params too, the authorization code among them.
    const spent = /^Unknown authorization session/.test(error.message); // by a repeat of this return
    if (!spent) await noteReturn(stateKey, null);
    throw Object.assign(new Error(error.message), { code: spent ? 'unknown_state' : 'refused', appState: stateOf(error.state) });
  }
  const { session, state } = done;
  const appState = stateOf(state);

  // Who approved must be who asked. Where the host names nobody it may have
  // been anyone, so that session isn't kept either.
  if (ctx.member !== owner.personDid) {
    await noteReturn(stateKey, null);
    await afterAnyRefresh(() => session.signOut()).catch(() => {});
    await sessionStore.forceDelete(sessionKey(owner.personDid, session.did)).catch(() => {});
    throw Object.assign(
      new Error(ctx.member
        ? 'Someone else approved this sign-in. Sign in at the group host as yourself.'
        : 'The group’s host doesn’t say who approved this sign-in, so it can’t be used here.'),
      { code: ctx.member ? 'not_you' : 'nobody_named', appState },
    );
  }

  await noteReturn(stateKey, { redirect: appState.redirect_uri, group: session.did });
  const info = await session.getTokenInfo(false).catch(() => null);
  return { personDid: owner.personDid, groupDid: session.did, member: ctx.member, scope: info?.scope || null, appState };
}

/** This person's session for `groupDid`, or null when they haven't signed the app in as it. */
async function restoreGroupSession(personDid, groupDid) {
  const stored = await sessionStore.get(sessionKey(personDid, groupDid));
  if (!stored) return null;
  const client = await clientFor(personDid);
  try {
    return await client.restore(groupDid, 'auto');
  } catch {
    return null;
  }
}

/** What this person's session for the group may do: { signedIn, scope }. */
async function groupSessionInfo(personDid, groupDid) {
  const session = await restoreGroupSession(personDid, groupDid);
  if (!session) return { signedIn: false, scope: null };
  const info = await session.getTokenInfo('auto').catch(() => null);
  return { signedIn: true, scope: info?.scope || null };
}

/** Give the group session back (the group's admins see it gone from its apps) and forget it. */
async function forgetGroupSession(personDid, groupDid) {
  await afterAnyRefresh(async () => {
    const session = await restoreGroupSession(personDid, groupDid);
    if (session) await session.signOut().catch(() => {});
  });
  await sessionStore.forceDelete(sessionKey(personDid, groupDid));
}

/**
 * The same for every group they signed this app in as: when they sign out, and
 * when they delete their account. A group's host has `timeoutMs` to take its
 * session back; the rows go either way.
 */
async function forgetAllGroupSessions(personDid, { timeoutMs = 5000 } = {}) {
  const prefix = sessionKey(personDid, '');
  const keys = await sessionStore.keysUnder(prefix);
  if (!keys.length) return 0;
  let timer;
  const late = new Promise((resolve) => { timer = setTimeout(resolve, timeoutMs); });
  const giveBack = (key) => afterAnyRefresh(async () => {
    const client = await clientFor(personDid);
    const session = await client.restore(key.slice(prefix.length), false);
    await session.signOut();
  });
  await Promise.race([Promise.all(keys.map((key) => giveBack(key).catch(() => {}))), late]);
  clearTimeout(timer);
  await Promise.all(keys.map((key) => sessionStore.forceDelete(key)));
  clients.delete(personDid);
  return keys.length;
}

module.exports = {
  startGroupSignIn,
  finishGroupSignIn,
  recallReturn,
  restoreGroupSession,
  groupSessionInfo,
  forgetGroupSession,
  forgetAllGroupSessions,
  // for checks
  sessionKey,
  OWNER_PREFIX,
};
