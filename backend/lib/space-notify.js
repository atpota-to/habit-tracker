/**
 * Group invites by web push: the spaces beta's write notifications on a
 * person's inbox (docs/GROUPS.md "Notifications", sql/029).
 *
 * A group invites someone by writing an org.atgrp.invite into their inbox
 * space (at:space/<them>/org.atgrp.inbox/self). The group's host tells the
 * person's PDS (com.atproto.space.notifyRepoUpdate), and the PDS tells every
 * app registered for that space (com.atproto.space.notifySpaceUpdate). So:
 *
 *   registerInbox(session, did)   ask the person's PDS for a credential on
 *                                 their inbox with `notify` set to this
 *                                 deployment's BASE_URL and a token kept in
 *                                 trackerapp_space_notify. The PDS checks the
 *                                 endpoint first (confirmRegistration) and
 *                                 refuses with RegistrationNotConfirmed when
 *                                 it doesn't answer.
 *   handleXrpc(method, body)      what /xrpc/com.atproto.space.<method>
 *                                 answers: confirmRegistration echoes the
 *                                 challenge for a token we issued for that
 *                                 space; notifySpaceUpdate turns a group's
 *                                 write into a push to the person's browsers.
 *
 * A registration lasts as long as the credential it came with. After that the
 * PDS sends `registrationExpired` in place of the next update: that still
 * means a write happened, so it pushes too, then registers again with the
 * person's stored OAuth session. `spaceDeleted` drops the row.
 *
 * What a push can say is thin: the update names the writer (the group's DID,
 * whose handle we look up) but not the record, and reading the invite would
 * take a credential this request can't get cheaply. It says a group invited
 * you and opens Groups and challenges, where the app reads the inbox itself.
 *
 * Env-gated: ENABLE_GROUPS (so ENABLE_SPACES), Supabase, the push keys
 * (lib/push.js#pushConfig) and an https BASE_URL the person's PDS can reach.
 * Untested against a real PDS: the reference implementation's notify support
 * is new in the beta.
 */

const crypto = require('crypto');
const config = require('./config');
const { getSupabaseClient } = require('./supabase');
const { didDocument } = require('./hosts');
const { getSpaceCredential, parseSpaceUri } = require('./spaces');
const push = require('./push');

const TABLE = 'trackerapp_space_notify';
const INBOX_TYPE = 'org.atgrp.inbox';
// Re-register at most this often from a sign-in or a session check; an
// expired registration re-registers itself on its next update.
const REREGISTER_MS = 12 * 60 * 60 * 1000;
const HANDLE_TIMEOUT_MS = 3000;

const T_WRITE = 'com.atproto.space.defs#repoWrite';
const T_EXPIRED = 'com.atproto.space.notifySpaceUpdate#registrationExpired';
const T_DELETED = 'com.atproto.space.notifySpaceUpdate#spaceDeleted';

function httpError(status, message, error) {
  const e = new Error(message);
  e.status = status;
  if (error) e.error = error;
  return e;
}

/** What this deployment has: { enabled, reason } (reason when it isn't). */
function notifyConfig() {
  if (!config.groupsEnabled) return { enabled: false, reason: 'groups_off' };
  if (!getSupabaseClient()) return { enabled: false, reason: 'no_database' };
  if (!push.pushConfig().configured) return { enabled: false, reason: 'no_push' };
  if (!/^https:\/\//.test(String(config.baseUrl || ''))) return { enabled: false, reason: 'no_https_base_url' };
  return { enabled: true };
}

const inboxOf = (did) => `at:space/${did}/${INBOX_TYPE}/self`;
const newToken = () => crypto.randomBytes(32).toString('base64url');

/* ==========================================================================
   The table (private: service role only)
   ========================================================================== */

function db() {
  const supabase = getSupabaseClient();
  if (!supabase) throw httpError(503, 'Group notifications are not available right now');
  return supabase;
}

/** The table isn't there: sql/029 hasn't been run on this database. */
const isNoTable = (e) => e?.code === 'PGRST205' || e?.code === '42P01';

const store = {
  async byDidSpace(did, space) {
    const { data, error } = await db().from(TABLE).select('*').eq('did', did).eq('space', space).maybeSingle();
    if (error) throw error;
    return data || null;
  },
  async byToken(token) {
    const { data, error } = await db().from(TABLE).select('*').eq('token', token).maybeSingle();
    if (error) throw error;
    return data || null;
  },
  async insert(row) {
    const { data, error } = await db().from(TABLE).upsert(row, { onConflict: 'did,space' }).select('*').single();
    if (error) throw error;
    return data;
  },
  async patch(id, patch) {
    const { error } = await db().from(TABLE).update(patch).eq('id', id);
    if (error) throw error;
  },
  async remove(id) {
    const { error } = await db().from(TABLE).delete().eq('id', id);
    if (error) throw error;
  },
  async removeForDid(did) {
    const { error } = await db().from(TABLE).delete().eq('did', did);
    if (error && !isNoTable(error)) throw error;
  },
};

/* ==========================================================================
   Registering
   ========================================================================== */

/**
 * Register this deployment for `did`'s inbox. Returns { registered, reason? }:
 * reason `fresh` (registered lately), `not_confirmed` (the PDS couldn't reach
 * us), `no_table` (sql/029 not run), or a notifyConfig reason. Other failures throw.
 */
async function registerInbox(session, did, { force = false, deps = {} } = {}) {
  const cfg = deps.config || notifyConfig();
  if (!cfg.enabled) return { registered: false, reason: cfg.reason };
  const s = deps.store || store;
  const credential = deps.getSpaceCredential || getSpaceCredential;
  const space = inboxOf(did);
  let row;
  try {
    row = await s.byDidSpace(did, space);
  } catch (e) {
    if (isNoTable(e)) return { registered: false, reason: 'no_table' };
    throw e;
  }
  if (!force && row?.registered_at && Date.now() - Date.parse(row.registered_at) < REREGISTER_MS) {
    return { registered: true, reason: 'fresh' };
  }
  // The row first, so the PDS's confirmRegistration finds the token. The token
  // stays the same across registrations, as the lexicon asks.
  if (!row) row = await s.insert({ did, space, token: newToken() });
  try {
    await credential(session, did, space, { notify: { endpoint: deps.endpoint || config.baseUrl, token: row.token } });
  } catch (e) {
    if (e?.error === 'RegistrationNotConfirmed') return { registered: false, reason: 'not_confirmed' };
    throw e;
  }
  await s.patch(row.id, { registered_at: new Date().toISOString() });
  return { registered: true };
}

/** Forget an account's registrations (sign-out, and deleting the account). */
async function forgetAccount(did) {
  if (!getSupabaseClient()) return;
  await store.removeForDid(did);
}

/* ==========================================================================
   What the PDS calls
   ========================================================================== */

async function handleOf(did) {
  try {
    const doc = await didDocument(did, { signal: AbortSignal.timeout(HANDLE_TIMEOUT_MS) });
    const aka = (doc?.alsoKnownAs || []).find((a) => String(a).startsWith('at://'));
    return aka ? String(aka).slice('at://'.length) : null;
  } catch {
    return null;
  }
}

/** The push a group's invite sends (public/sw-push.js shows it). */
function invitePayload(handle) {
  return {
    v: 1,
    kind: 'group-invite',
    title: 'A group invited you to join',
    body: handle ? `@${handle}` : '',
    url: '/friends/groups',
    tag: 'group-invite',
  };
}

/** The row a request's token names, checked against the space it names. */
async function registrationFor(body, s) {
  const space = String(body?.space || '');
  const token = String(body?.token || '');
  const parsed = parseSpaceUri(space);
  if (!parsed || !token || token.length > 512) throw httpError(400, 'A space and a token are required', 'InvalidRequest');
  const row = await s.byToken(token);
  // One answer for an unknown token and a token for another space: neither
  // says which registrations exist.
  if (!row || row.space !== parsed.spaceUri) throw httpError(400, 'Unknown registration', 'InvalidToken');
  return row;
}

/**
 * Answer /xrpc/com.atproto.space.<method>. Returns the JSON body (an object)
 * or throws an error with `status` and `error`.
 */
async function handleXrpc(method, body, deps = {}) {
  const s = deps.store || store;
  if (method === 'com.atproto.space.confirmRegistration') {
    await registrationFor(body, s);
    const challenge = String(body?.challenge || '');
    if (!challenge || challenge.length > 512) throw httpError(400, 'A challenge is required', 'InvalidRequest');
    return { challenge };
  }
  if (method === 'com.atproto.space.notifySpaceUpdate') {
    const row = await registrationFor(body, s);
    const update = body?.update || {};
    const type = update.$type;
    const send = deps.sendToDid || push.sendToDid;
    if (type === T_DELETED) {
      await s.remove(row.id);
      return {};
    }
    await s.patch(row.id, { last_update_at: new Date().toISOString() });
    if (type === T_WRITE) {
      // The person's own writes to their inbox aren't news to them.
      if (update.repo && update.repo !== row.did) {
        const handle = await (deps.handleOf || handleOf)(update.repo);
        await send(row.did, invitePayload(handle));
      }
      return {};
    }
    if (type === T_EXPIRED) {
      // Sent in place of the first update after expiry: something was written.
      await send(row.did, invitePayload(null));
      const reregister = deps.reregister || defaultReregister;
      await reregister(row.did).catch((e) => console.warn('⚠️ [Notify] re-register failed:', e?.message || e));
      return {};
    }
    return {};
  }
  throw httpError(404, `Method not implemented: ${method}`, 'MethodNotImplemented');
}

async function defaultReregister(did) {
  // Required lazily: the OAuth client loads keys and storage this module's
  // checks don't need.
  const oauthClient = require('./oauth-client');
  const session = await oauthClient.restoreSession(did);
  if (!session) return { registered: false, reason: 'no_session' };
  return registerInbox(session, did, { force: true });
}

module.exports = {
  notifyConfig,
  registerInbox,
  forgetAccount,
  handleXrpc,
  invitePayload,
  inboxOf,
};
