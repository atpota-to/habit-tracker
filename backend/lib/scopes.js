/**
 * OAuth scopes: what the app asks for at sign-in, what it may ask for later,
 * and how to read what a session was actually granted.
 *
 * Three layers (atproto granular permissions, https://atproto.com/specs/permission):
 *
 *   1. BASE: every sign-in asks for `atproto`, write access to the app's own
 *      `app.ethogram.*` record collections (one permission set,
 *      `include:app.ethogram.authFull`, which the consent page shows as one
 *      titled line), image uploads (`blob:image/*`), creating Bluesky posts
 *      (sharing a check-in; create and update only, never delete), and
 *      Bookhive's and Popfeed's records for the Books and Films trackers.
 *      No blanket `transition:generic`. Where the deployment asks for it
 *      (lib/config.js, ENABLE_EMAIL), a sign-in adds reading the account's
 *      email address (`account:email`, read only: never changing it;
 *      lib/account-email.js), as an extra token like the `space:` grants.
 *   2. INTEGRATIONS: another app's collections the app knows it writes
 *      (Bluesky posts; Bookhive's books and Popfeed's diary, reviews and
 *      lists, D-31; Arabica's brews, beans and gear, D-82; the feedback
 *      board's records, D-61; the app's own news, D-68). Always declared in
 *      the client metadata, never registered. A session from before they were
 *      in the base gets them with a step-up, and so does everyone for
 *      Arabica's, the feedback board's and the news, which sign-in never asks
 *      for.
 *   3. REGISTERED: any other collection someone asked to connect with a
 *      "step-up" sign-in (api/oauth/step-up.js), recorded in
 *      lib/scope-registry.js so the client metadata can declare it too.
 *
 * Why declare at all: an authorization server only accepts a scope written,
 * word for word, in the client metadata's `scope` (the reference PDS compares
 * strings; it does not reason about `repo:*` covering `repo:x`). So "any
 * collection, later" means the metadata has to grow to name it first.
 *
 * A permission set is a lexicon (lexicons/app.ethogram.authFull.json) the
 * account's server looks up on the network when the sign-in starts, and it
 * refuses the whole request when it can't (our publishing account's host is
 * down, or it holds an older copy of our metadata). So the metadata declares
 * the same grants word by word as well, and a refused sign-in is asked again
 * in that `plain` form (api/oauth/login.js). A server caches a set for up to a
 * day: a new record lexicon goes in the set, published, a day before the app
 * writes it. The token names the set's collections one by one.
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
  'app.ethogram.block',
  'app.ethogram.challenge',
  'app.ethogram.challengeParticipant',
  'app.ethogram.checkin',
  'app.ethogram.checkins',
  'app.ethogram.comment',
  'app.ethogram.dashboard',
  'app.ethogram.dashboard.widget',
  'app.ethogram.dataset',
  'app.ethogram.entry',
  'app.ethogram.folder',
  'app.ethogram.follow',
  'app.ethogram.game',
  'app.ethogram.like',
  'app.ethogram.list',
  'app.ethogram.number',
  'app.ethogram.preferences',
  'app.ethogram.profile',
  'app.ethogram.progress',
  'app.ethogram.project',
  'app.ethogram.referral',
  'app.ethogram.time',
  'app.ethogram.timer',
]);

// The published set of all of them, asked for at sign-in in their place. Its
// file's collections are these, in full (scripts/check-oauth-scopes.mjs).
const APP_SET = 'app.ethogram.authFull';
const APP_SET_SCOPE = `include:${APP_SET}`;

// Record lexicons the app writes only into the personal space, never the
// public repo: a form row's private part, an area's (P8.3, P8.4) and the
// private settings (D-50; src/constants/spaces.js#SPACE_COLLECTIONS). A space write is covered by the
// `space:` grants (lib/config.js), not a `repo:` one, so the base never asks
// for these: a `repo:` grant would only let a session put a private part in
// the public repo, which the outbox refuses anyway.
const SPACE_ONLY_COLLECTIONS = Object.freeze([
  'app.ethogram.entryPart',
  'app.ethogram.folderPart',
  'app.ethogram.privateSettings',
]);

// The app's own namespace: a collection under it is the app's, never an
// "outside" lexicon to connect.
const APP_NAMESPACE = 'app.ethogram';

// Uploads are images (avatars, banners, journal photos, a post's card image).
const BLOB_SCOPE = 'blob:image/*';

// Sharing to Bluesky: postService putRecords a post under its own TID rkey,
// and the PDS checks putRecord against both create and update.
const BSKY_POST_SCOPE = 'repo:app.bsky.feed.post?action=create&action=update';

// Reading the account's email address and whether it's confirmed (D-41,
// lib/account-email.js). `read` is the default action; never `manage`, which
// would let the app change the address. It can't be part of a permission
// set, so it is a line of its own on the account's consent page. Opt-in
// (lib/config.js, ENABLE_EMAIL): an extra token, like the `space:` grants,
// never part of the base, so a host that refuses it can be asked without it.
const EMAIL_SCOPE = 'account:email';

// Other apps' collections the app knows it writes to. Declared in full
// (`repo:<nsid>`) so a step-up may widen them. The base asks for less of
// Bluesky (BSKY_POST_SCOPE) and all of the others (SIGN_IN_COLLECTIONS).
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
  // Coffee (D-82): a brew, and the beans, roaster, brewer, grinder and recipe
  // it names. src/utils/library.js#ARABICA. Not in SIGN_IN_COLLECTIONS: six
  // more lines on everyone's consent page for the few who keep a coffee
  // tracker, so the first save asks with a step-up. A recipe is only read
  // for now, and is asked for with the rest so that writing one later needs
  // no second trip.
  arabica: Object.freeze({
    id: 'arabica',
    collections: Object.freeze([
      'social.arabica.alpha.brew',
      'social.arabica.alpha.bean',
      'social.arabica.alpha.roaster',
      'social.arabica.alpha.brewer',
      'social.arabica.alpha.grinder',
      'social.arabica.alpha.recipe',
    ]),
  }),
  // Feedback (D-61): the app's feedback board is made of userinput.app's
  // shared records in people's own repos. Not in SIGN_IN_COLLECTIONS: most
  // people never send feedback, so the first vote, reply or piece of feedback
  // asks with a step-up (src/constants/feedback.js#FEEDBACK_WRITES: the last
  // six are the board's owner's and its moderators').
  userinput: Object.freeze({
    id: 'userinput',
    collections: Object.freeze([
      'app.userinput.discussion',
      'app.userinput.reply',
      'app.userinput.upvote',
      'app.userinput.status',
      'app.userinput.pin',
      'app.userinput.hide',
      'app.userinput.lock',
      'app.userinput.space',
      'app.userinput.member',
    ]),
  }),
  // Updates (D-68): the news about the app, a standard.site publication and
  // its documents in the app's own account. Not in SIGN_IN_COLLECTIONS: only
  // that account ever writes them, and Set up updates asks it with a step-up
  // (src/constants/news.js#NEWS_WRITES).
  standard: Object.freeze({
    id: 'standard',
    collections: Object.freeze(['site.standard.publication', 'site.standard.document']),
  }),
});

// The other apps' collections every sign-in asks for, so a first book or film
// is saved without a trip back to the account's server.
const SIGN_IN_COLLECTIONS = Object.freeze([
  ...INTEGRATIONS.bookhive.collections,
  ...INTEGRATIONS.popfeed.collections,
]);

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

/**
 * The scope tokens every sign-in asks for. `extraTokens` are the opt-in
 * `space:` grants. `plain`: the app's collections one by one in place of the
 * set, for a server that couldn't look the set up.
 */
function baseScopeTokens({ extraTokens = [], plain = false } = {}) {
  return uniq([
    'atproto',
    ...(plain ? APP_COLLECTIONS.map(repoScope) : [APP_SET_SCOPE]),
    BLOB_SCOPE,
    BSKY_POST_SCOPE,
    ...SIGN_IN_COLLECTIONS.map(repoScope),
    ...extraTokens,
  ]);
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
 * The client metadata's `scope`: the most this client may ever ask for. Base
 * (with the set, and word by word), every integration, and every registered outside collection.
 */
function declaredScope({ registered = [], extraTokens = [] } = {}) {
  const outside = uniq([...integrationCollections(), ...registered.filter((n) => !connectRefusal(n))]);
  return uniq([
    ...baseScopeTokens({ extraTokens }),
    ...baseScopeTokens({ extraTokens, plain: true }),
    ...outside.map(repoScope),
  ]).join(' ');
}

/**
 * The scope for one sign-in: base plus write access to `collections` (outside
 * collections only; anything refused or not in `declared` is left out, since
 * the server would refuse the whole request over one undeclared word).
 * `plain` as in baseScopeTokens. Returns { scope, collections, undeclared }.
 */
function requestScope({ collections = [], declared, extraTokens = [], plain = false } = {}) {
  const declaredSet = new Set(String(declared || '').split(' ').filter(Boolean));
  const asked = uniq(collections).filter((n) => !connectRefusal(n));
  const undeclared = declared ? asked.filter((n) => !declaredSet.has(repoScope(n))) : [];
  const granted = asked.filter((n) => !undeclared.includes(n));
  return {
    scope: uniq([...baseScopeTokens({ extraTokens, plain }), ...granted.map(repoScope)]).join(' '),
    collections: granted,
    undeclared,
  };
}

/**
 * Ask for each of `scopes` until the account's server takes one: `ask(scope)`
 * throws an error with `refused` when the server turned the request down
 * (lib/oauth-client.js#generateLoginUrl). Any other failure, and the last
 * refusal, is thrown.
 */
async function askInTurn(scopes, ask) {
  const list = uniq(scopes);
  for (let i = 0; ; i++) {
    try {
      return await ask(list[i]);
    } catch (error) {
      if (!error.refused || i === list.length - 1) throw error;
      console.warn(`⚠️ [Scopes] Refused (${error.message}); asking another way`);
    }
  }
}

/**
 * A grant that still holds the set's own word and not what is in it. A server
 * that knows permission sets spells the set out in the token; one from before
 * them (2025) can hand the word back unread, and would then refuse every write.
 * The callback asks it again in the plain form.
 */
function setLeftUnread(scope) {
  return String(scope || '').split(' ').includes(APP_SET_SCOPE) && describeGrant(scope).missingAppCollections.length > 0;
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
 * in any of its forms (reading is the default action, and managing covers
 * it), or the older `transition:email`. The blanket `transition:generic`
 * never did.
 */
function allowsEmail(scope) {
  for (const token of tokens(scope)) {
    if (token === 'transition:email') return true;
    const t = parseToken(token);
    if (!t || t.resource !== 'account') continue;
    if (t.positional != null && t.params.attr) continue; // invalid: both forms
    const attrs = t.positional != null ? [t.positional] : t.params.attr || [];
    if (!attrs.includes('email')) continue;
    const actions = t.params.action || ['read'];
    if (actions.includes('read') || actions.includes('manage')) return true;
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
  APP_SET,
  APP_SET_SCOPE,
  SIGN_IN_COLLECTIONS,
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
  askInTurn,
  setLeftUnread,
  parseToken,
  allowsRepo,
  allowsBlob,
  allowsEmail,
  describeGrant,
  repoWritesOf,
  firstMissingWrite,
};
