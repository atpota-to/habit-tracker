/**
 * OAuth scopes: what the app asks for at sign-in, what it may ask for later,
 * and how to read what a session was actually granted.
 *
 * Three layers (atproto granular permissions, https://atproto.com/specs/permission):
 *
 *   1. BASE: every sign-in asks for `atproto`, write access to the app's own
 *      `to.atpota.tracker.*` record collections (one `repo:<nsid>` each),
 *      image uploads (`blob:image/*`) and creating Bluesky posts (sharing a
 *      check-in; create and update only, never delete), and reading the
 *      account's email address (`account:email`, read only: never changing
 *      it; lib/account-email.js). Nothing else: no blanket
 *      `transition:generic`, no other app's records.
 *   2. INTEGRATIONS: another app's collections the app knows it writes
 *      (Bluesky posts; Bookhive's books and Popfeed's diary, reviews and
 *      lists for the Books and Films trackers, D-31). Always declared in the
 *      client metadata, never registered, so a step-up to them never waits
 *      on the account's server to see a new collection.
 *   3. REGISTERED: any other collection someone asked to connect with a
 *      "step-up" sign-in (api/oauth/step-up.js), recorded in
 *      lib/scope-registry.js so the client metadata can declare it too.
 *
 * Why declare at all: an authorization server only accepts a scope written,
 * word for word, in the client metadata's `scope` (the reference PDS compares
 * strings; it does not reason about `repo:*` covering `repo:x`). So "any
 * collection, later" means the metadata has to grow to name it first.
 *
 * Reads need none of this: com.atproto.repo.listRecords / getRecord /
 * describeRepo are public, so a tracker that counts another app's records
 * (utils/connection.js) works on the base grant.
 *
 * Dependency free on purpose (no @atproto/oauth-scopes): this file is loaded
 * by the backend (CommonJS) and by scripts/check-oauth-scopes.mjs.
 */

// The app's own record collections: the `"type": "record"` lexicons in
// lexicons/ but the space-only ones below (the two `"type": "space"`
// declarations are not collections). A literal copy, like the other copies
// CLAUDE.md lists: a new record lexicon goes here too (or below), or a write
// to it fails with SCOPE_MISSING.
const APP_COLLECTIONS = Object.freeze([
  'to.atpota.tracker.block',
  'to.atpota.tracker.challenge',
  'to.atpota.tracker.challengeParticipant',
  'to.atpota.tracker.checkin',
  'to.atpota.tracker.checkins',
  'to.atpota.tracker.comment',
  'to.atpota.tracker.dashboard',
  'to.atpota.tracker.dashboard.widget',
  'to.atpota.tracker.dataset',
  'to.atpota.tracker.entry',
  'to.atpota.tracker.folder',
  'to.atpota.tracker.follow',
  'to.atpota.tracker.game',
  'to.atpota.tracker.like',
  'to.atpota.tracker.list',
  'to.atpota.tracker.number',
  'to.atpota.tracker.preferences',
  'to.atpota.tracker.profile',
  'to.atpota.tracker.progress',
  'to.atpota.tracker.project',
  'to.atpota.tracker.referral',
  'to.atpota.tracker.time',
  'to.atpota.tracker.timer',
]);

// Record lexicons the app writes only into the personal space, never the
// public repo: a form row's private part and an area's (P8.3, P8.4;
// src/constants/spaces.js#SPACE_COLLECTIONS). A space write is covered by the
// `space:` grants (lib/config.js), not a `repo:` one, so the base never asks
// for these: a `repo:` grant would only let a session put a private part in
// the public repo, which the outbox refuses anyway.
const SPACE_ONLY_COLLECTIONS = Object.freeze([
  'to.atpota.tracker.entryPart',
  'to.atpota.tracker.folderPart',
]);

// The app's own namespace: a collection under it is the app's, never an
// "outside" lexicon to connect.
const APP_NAMESPACE = 'to.atpota.tracker';

// Uploads are images (avatars, banners, journal photos, a post's card image).
const BLOB_SCOPE = 'blob:image/*';

// Sharing to Bluesky: postService putRecords a post under its own TID rkey,
// and the PDS checks putRecord against both create and update.
const BSKY_POST_SCOPE = 'repo:app.bsky.feed.post?action=create&action=update';

// Reading the account's email address and whether it's confirmed
// (lib/account-email.js). `read` is the default action; never `manage`, which
// would let the app change the address.
const EMAIL_SCOPE = 'account:email';

// Other apps' collections the app knows it writes to. Declared in full
// (`repo:<nsid>`) so a step-up may widen them; the base asks for less.
const INTEGRATIONS = Object.freeze({
  bluesky: Object.freeze({ id: 'bluesky', collections: Object.freeze(['app.bsky.feed.post']) }),
  // Books (D-31): a book on your Bookhive shelf. src/utils/library.js#LIBRARIES.
  bookhive: Object.freeze({ id: 'bookhive', collections: Object.freeze(['buzz.bookhive.book']) }),
  // Films (D-31): a diary entry, its review, and the Watched Movies and Movie
  // Watchlist lists Popfeed keeps. src/utils/library.js#LIBRARIES.
  popfeed: Object.freeze({
    id: 'popfeed',
    collections: Object.freeze([
      'social.popfeed.feed.log',
      'social.popfeed.feed.review',
      'social.popfeed.feed.listItem',
      'social.popfeed.feed.list',
    ]),
  }),
});

// NSIDs that are never handed out through a step-up, whatever is asked:
// protocol and account-level namespaces, and Bluesky's private chat.
const RESERVED_PREFIXES = ['com.atproto.', 'chat.bsky.', 'tools.ozone.'];

// One NSID (https://atproto.com/specs/nsid): a reversed domain authority of at
// least two segments, then a name that starts with a letter and is letters
// and digits only. 317 characters at most.
const NSID_RE = /^[a-zA-Z](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+\.[a-zA-Z][a-zA-Z0-9]{0,62}$/;

function isNsid(value) {
  return typeof value === 'string' && value.length <= 317 && NSID_RE.test(value);
}

function isAppCollection(nsid) {
  return APP_COLLECTIONS.includes(nsid);
}

function isInAppNamespace(nsid) {
  return typeof nsid === 'string' && (nsid === APP_NAMESPACE || nsid.startsWith(`${APP_NAMESPACE}.`));
}

function integrationCollections() {
  return Object.values(INTEGRATIONS).flatMap((i) => i.collections);
}

function isIntegrationCollection(nsid) {
  return integrationCollections().includes(nsid);
}

/**
 * Why `nsid` can't be connected by a step-up, or null when it can. The app's
 * own collections are already in every sign-in, so they are not "outside".
 */
function connectRefusal(nsid) {
  if (!isNsid(nsid)) return 'not-an-nsid';
  if (isInAppNamespace(nsid)) return 'app-namespace';
  if (RESERVED_PREFIXES.some((p) => nsid.startsWith(p))) return 'reserved';
  return null;
}

/** The scope string for write access to one collection. */
function repoScope(nsid) {
  return `repo:${nsid}`;
}

function uniq(list) {
  return [...new Set(list.filter(Boolean))];
}

/** The scope tokens every sign-in asks for. `extraTokens` are the opt-in `space:` grants. */
function baseScopeTokens({ extraTokens = [] } = {}) {
  return uniq(['atproto', ...APP_COLLECTIONS.map(repoScope), BLOB_SCOPE, BSKY_POST_SCOPE, EMAIL_SCOPE, ...extraTokens]);
}

/**
 * The outside collections in `collections` that the base scope doesn't
 * already let the app create records in: what a sign-in has to add for them.
 */
function beyondBase(collections, { extraTokens = [] } = {}) {
  const base = baseScopeTokens({ extraTokens }).join(' ');
  return uniq(collections || []).filter((n) => !allowsRepo(base, n, ['create']));
}

/**
 * The client metadata's `scope`: the most this client may ever ask for. Base,
 * every integration, and every registered outside collection.
 */
function declaredScope({ registered = [], extraTokens = [] } = {}) {
  const outside = uniq([...integrationCollections(), ...registered.filter((n) => !connectRefusal(n))]);
  return uniq([...baseScopeTokens({ extraTokens }), ...outside.map(repoScope)]).join(' ');
}

/**
 * The scope for one sign-in: base plus write access to `collections` (outside
 * collections only; anything refused or not in `declared` is left out, since
 * the server would refuse the whole request over one undeclared word).
 * Returns { scope, collections, undeclared }.
 */
function requestScope({ collections = [], declared, extraTokens = [] } = {}) {
  const declaredSet = new Set(String(declared || '').split(' ').filter(Boolean));
  const asked = uniq(collections).filter((n) => !connectRefusal(n));
  const undeclared = declared ? asked.filter((n) => !declaredSet.has(repoScope(n))) : [];
  const granted = asked.filter((n) => !undeclared.includes(n));
  return {
    scope: uniq([...baseScopeTokens({ extraTokens }), ...granted.map(repoScope)]).join(' '),
    collections: granted,
    undeclared,
  };
}

// ---- reading a granted scope ----

// One scope token as { resource, positional, params }, or null when it isn't
// the general `resource[:positional][?params]` shape.
function parseToken(token) {
  if (typeof token !== 'string' || !token) return null;
  const q = token.indexOf('?');
  const head = q < 0 ? token : token.slice(0, q);
  const query = q < 0 ? '' : token.slice(q + 1);
  const c = head.indexOf(':');
  const resource = c < 0 ? head : head.slice(0, c);
  let positional = c < 0 ? null : head.slice(c + 1);
  if (!/^[a-z]+$/.test(resource)) return null;
  try {
    if (positional != null) positional = decodeURIComponent(positional);
  } catch {
    return null;
  }
  const params = {};
  for (const [k, v] of new URLSearchParams(query)) (params[k] ||= []).push(v);
  return { resource, positional, params };
}

const REPO_ACTIONS = ['create', 'update', 'delete'];

// The repo permissions in a scope string: [{ collections, actions }].
function repoPermissions(scope) {
  const out = [];
  for (const token of String(scope || '').split(' ')) {
    const t = parseToken(token);
    if (!t || t.resource !== 'repo') continue;
    if (t.positional != null && t.params.collection) continue; // invalid: both forms
    const collections = t.positional != null ? [t.positional] : t.params.collection || [];
    if (!collections.length) continue;
    const actions = t.params.action ? t.params.action.filter((a) => REPO_ACTIONS.includes(a)) : REPO_ACTIONS;
    if (!actions.length) continue;
    out.push({ collections, actions });
  }
  return out;
}

function tokens(scope) {
  return String(scope || '').split(' ').filter(Boolean);
}

function hasTransitionGeneric(scope) {
  return tokens(scope).includes('transition:generic');
}

/**
 * Does `scope` let the app write `collection` with every one of `actions`
 * ('create' | 'update' | 'delete')? `transition:generic` (a session from
 * before granular scopes) allows every collection.
 */
function allowsRepo(scope, collection, actions = REPO_ACTIONS) {
  if (hasTransitionGeneric(scope)) return true;
  const perms = repoPermissions(scope);
  return [].concat(actions).every((action) =>
    perms.some((p) => p.actions.includes(action) && (p.collections.includes('*') || p.collections.includes(collection))),
  );
}

// Does a MIME pattern ('image/*', '*/*', 'image/png') accept `mime`?
function mimeMatches(pattern, mime) {
  if (pattern === '*/*') return true;
  if (pattern.endsWith('/*')) return String(mime).startsWith(pattern.slice(0, -1));
  return pattern === mime;
}

/** Does `scope` let the app upload a blob of type `mime`? */
function allowsBlob(scope, mime) {
  if (hasTransitionGeneric(scope)) return true;
  for (const token of tokens(scope)) {
    const t = parseToken(token);
    if (!t || t.resource !== 'blob') continue;
    const accept = t.positional != null ? [t.positional] : t.params.accept || [];
    if (accept.some((p) => mimeMatches(p, mime))) return true;
  }
  return false;
}

/**
 * Does `scope` let the app read the account's email address? `account:email`
 * (read or manage), or the older `transition:email`. `transition:generic`
 * alone does not: it never covered the email.
 */
function allowsEmail(scope) {
  for (const token of tokens(scope)) {
    if (token === 'transition:email') return true;
    const t = parseToken(token);
    if (!t || t.resource !== 'account') continue;
    if (t.positional != null && t.params.attr) continue; // invalid: both forms
    const attr = t.positional != null ? t.positional : (t.params.attr || [])[0];
    if (attr !== 'email') continue;
    const action = (t.params.action || ['read'])[0];
    if (action === 'read' || action === 'manage') return true;
  }
  return false;
}

/**
 * What a granted scope means to the frontend: whether it's the old blanket
 * grant, which outside collections it can write, and which of the app's own
 * collections it can't (a session from before a new record lexicon was added).
 */
function describeGrant(scope) {
  const generic = hasTransitionGeneric(scope);
  const anyCollection = repoPermissions(scope).some((p) => p.collections.includes('*'));
  const outside = uniq(
    repoPermissions(scope)
      .flatMap((p) => p.collections)
      .filter((n) => n !== '*' && !isAppCollection(n) && allowsRepo(scope, n, ['create'])),
  ).sort();
  return {
    generic,
    anyCollection: generic || anyCollection,
    collections: outside,
    missingAppCollections: APP_COLLECTIONS.filter((n) => !allowsRepo(scope, n)),
    images: allowsBlob(scope, 'image/jpeg'),
    email: allowsEmail(scope),
  };
}

/**
 * The repo writes an XRPC call makes, as [{ collection, actions }], or [] for
 * anything that isn't a repo write. putRecord may create or update, so it
 * needs both (the PDS checks both).
 */
function repoWritesOf(method, body) {
  const b = body || {};
  switch (method) {
    case 'com.atproto.repo.createRecord':
      return b.collection ? [{ collection: b.collection, actions: ['create'] }] : [];
    case 'com.atproto.repo.putRecord':
      return b.collection ? [{ collection: b.collection, actions: ['create', 'update'] }] : [];
    case 'com.atproto.repo.deleteRecord':
      return b.collection ? [{ collection: b.collection, actions: ['delete'] }] : [];
    case 'com.atproto.repo.applyWrites':
      return (Array.isArray(b.writes) ? b.writes : [])
        .map((w) => {
          const kind = String(w?.$type || '').split('#')[1];
          const action = { create: 'create', update: 'update', delete: 'delete' }[kind];
          return action && w.collection ? { collection: w.collection, actions: [action] } : null;
        })
        .filter(Boolean);
    default:
      return [];
  }
}

/** The first write in `writes` that `scope` doesn't allow, or null. */
function firstMissingWrite(scope, writes) {
  return writes.find((w) => !allowsRepo(scope, w.collection, w.actions)) || null;
}

module.exports = {
  APP_COLLECTIONS,
  SPACE_ONLY_COLLECTIONS,
  APP_NAMESPACE,
  BLOB_SCOPE,
  BSKY_POST_SCOPE,
  EMAIL_SCOPE,
  INTEGRATIONS,
  isNsid,
  isAppCollection,
  isIntegrationCollection,
  integrationCollections,
  connectRefusal,
  repoScope,
  baseScopeTokens,
  beyondBase,
  declaredScope,
  requestScope,
  parseToken,
  allowsRepo,
  allowsBlob,
  allowsEmail,
  describeGrant,
  repoWritesOf,
  firstMissingWrite,
};
