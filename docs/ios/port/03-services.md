# 03 · Services, network and the backend contract (iOS port spec)

Scope: everything the web app uses to talk to the outside world, and the
backend contract it relies on.

| Area | Files read in full |
|---|---|
| BFF auth client | `oauth-client-backend.js` (and its caller `src/hooks/useAuth.js` for the singleton rules); `src/hooks/useWriteAccess.js` (the step-up hook; called by `src/hooks/useLibrarySheet.js`, P10, owner 14) and `src/app/effects/SignInPrompt.jsx` (the `scope` reason's words, owner 11) |
| Books and films (P10, web `7ad3c23`; 14 owns the services) | `src/services/catalogService.js` (its two hosts), `src/hooks/useLibrarySheet.js` and `src/screens/library/LibrarySheet.jsx` (the step-up's caller), `backend/lib/scopes.js`'s `INTEGRATIONS` |
| Accounts and the sign-in lookup (P9.1, web `2ac5180`) | `src/utils/accounts.js`, `src/utils/signInIdentity.js`, `src/services/identityService.js`; `useAuth.js`'s `switchAccount`, `changesLeft`, `unkeptChanges`, `signOutAccount`, `forgetAccount`, `checkAccounts` |
| Services | `src/services/{bskyService,challengeService,connectionService,discoveryService,feedService,friendsService,levelingService,notificationService,postService,pushService,referralService,reportService,spaceService,supabase,supporterService,trackerService}.js` |
| Identity / hosts | `src/utils/{appViewService,plcDirectoryService,didResolver,versionService,updateGate}.js` |
| Web share page | `api/share.js` (the `/s` page's destination: which params it keeps) |
| Backend HTTP | `backend/api/oauth/{login,callback,session,logout,proxy,upload-blob,step-up}.js`, `backend/api/spaces/read.js`, `backend/api/moderation/report.js`, `backend/api/push/{config,send,subscription}.js`, `backend/api/stripe/{create-checkout-session,create-portal-session,status,webhooks}.js`, `backend/api/{client-metadata,jwks}.js`, `backend/vercel.json`; this branch's S0.5 (`login.js`, `callback.js`, `step-up.js`, `lib/config.js`, `lib/oauth-client.js`) and S0.7's `backend/api/appstore/{account-token,verify}.js` and `stripe/status.js` (their answers) |
| Backend libs the contract depends on | `backend/lib/{config,oauth-storage,oauth-client,scopes,scope-registry,spaces,stripe,push,push-schedule,push-store,supabase,ttl-cache}.js` |
| SQL the frontend reads | `sql/001`…`sql/027` (every table, view and RPC named below; two files carry 025: `025_oauth_scopes.sql`, backend only, and `025_units.sql`; S0.7's `027_supporters_apple.sql` makes `trackerapp_supporters` a view) |
| Check scripts | `scripts/check-moderation.mjs`, `scripts/check-referrals.mjs`, `scripts/check-sharing.mjs` (postService part), `scripts/check-reminders.mjs`, `scripts/check-social-models.mjs` (reportService part), `scripts/check-preview-social.mjs` (PostgREST + hosts parts), `scripts/check-shell.mjs` (the sign-in nonce groups and `/s`), `scripts/check-oauth-scopes.mjs` (the scope model and the client's `grantAllowsWrite`), `scripts/check-library.mjs` (P10: its L339 access group only), `backend/scripts/check-push.mjs`, `backend/scripts/check-native-auth.mjs` (S0.5) |
| Library behaviour verified at source | `@supabase/postgrest-js@2.108.2` and `@supabase/supabase-js@2.108.2` (the lockfile's resolved versions), `@atproto/oauth-client@0.6.1` (callback/appState) |

**Web baseline.** This spec follows the web at `7ad3c23` (main after #176,
Books and films, and #177). The update at the end (2026-12-17: web
7ad3c23) lists what changed from `2ac5180`.

Dependencies owned by other specs (named here with the signatures this layer
needs): `utils/tid.js` (TID + SHA-256 rkeys), `utils/spaceUri.js`,
`utils/richtext.js`, `utils/connection.js` (`deriveEntries`, `flattenPaths`),
`utils/challenge.js#CHALLENGE_SUBSTRATES`, `utils/appLink.js`, `utils/og.js`,
`constants/spaces.js`, `utils/checkin.js` (seed rule), and the shared Swift
types from `02-store.md` §3.2 (`JSONValue`, `JSONObject`, `RepoRecord`,
`Substrate`, `XRPCError`, `StoreServices`, `KeyValueStore`).

---

## 1. Inventory

One line each: name, signature, purpose. "Never throws" means every failure
becomes the documented empty answer.

### 1.1 `oauth-client-backend.js` — `class BackendOAuthClient`

Constants:

| Name | Value | Purpose |
|---|---|---|
| `SESSION_PREFIX` | `'tracker-backend-session-'` | localStorage key prefix: one BFF token per DID |
| `ACTIVE_DID_KEY` | `'tracker-backend-did'` | the active account pointer |
| `PROFILE_PREFIX` | `'tracker-backend-profile-'` | last confirmed `{ session, capabilities, grants, issuer, terms, email }` per DID, for an offline cold launch and one that opens ahead (§2.2; `grants` since #166, the last three since `c8fe5884`) |
| `SESSION_CHECK_TIMEOUT_MS` | `8000` | `/oauth/session` timeout before launching offline |
| `SIGN_IN_CODES` | `{ FRONTEND_SESSION_INVALID: 'expired', OAUTH_SESSION_MISSING: 'reauth' }` | the two 401 codes that mean "sign in again" (the third reason, `'scope'`, comes from a 403, §2.3) |
| `isTransientStatus(s)` | `s >= 500 \|\| s === 408 \|\| s === 429` | a session-check status that is not an answer |
| `SIGN_IN_KEY` | `'tracker-backend-signin'` | the pending sign-ins `[{ nonce, at }]`, newest last (localStorage, else this tab's sessionStorage) |
| `SIGN_IN_KEEP` | `5` | pending sign-ins kept (two tabs signing in at once both land) |
| `SIGN_IN_WINDOW_MS` (exported) | `15 * 60 * 1000` | how long a started sign-in may take to come back before its nonce is refused |
| `CALLBACK_PARAMS` (exported) | `['session', 'did', 'signin', 'error']` | the OAuth trip's params on the way back; they never stay on the address |

Pure functions (exported; `scripts/check-shell.mjs` asserts them):

| Name | Signature | Purpose |
|---|---|---|
| `isPending` (private) | `(x, now) => bool` | `x.nonce` a non-empty string, `x.at` finite, `x.at <= now + 60_000` (a clock up to a minute ahead), `now - x.at < SIGN_IN_WINDOW_MS` |
| `addPendingSignIn` | `(pending, nonce, now) => [{ nonce, at }]` | drop stale entries and any with the same nonce, append `{ nonce, at: now }`, keep the last 5; a non-array reads as `[]` |
| `claimPendingSignIn` | `(pending, nonce, now) => { ok, pending }` | `ok` when a live entry names `nonce` (a non-empty string); `pending` is the live list without it when ok, else the live list (stale entries always dropped) |
| `readCallbackQuery` | `(search) => { found, session, did, signin, error, search }` | the trip's params on a query string and the query without them (§2.2 step 2) |
| `grantAllowsWrite` | `(grants, collection) => true \| false \| null` | whether a session grant covers writing `collection` (§2.2 "Grants"); null when either is missing |

Private helpers: `newNonce()` (16 bytes from `crypto.getRandomValues`, lowercase
hex, 32 chars); `signInStores()` (`[localStorage, sessionStorage]`, each only
when reachable); `readPending(store)` (the parsed list, `[]` on a parse error
or a non-array); `writePending(store, list)` (removes the key when the list is
empty). **iOS:** none of the nonce machinery is ported (§2.5: the native
redirect carries no nonce and needs none); `readCallbackQuery` is, as
`CallbackQuery.read` (§3.4), for the callback URL and for stripping every
other URL the app receives.

Instance state: `backendUrl` (`VITE_BACKEND_URL` with trailing `/` stripped),
`sessionToken`, `userDid`, `session` (`{ did, sub, handle, displayName, avatar }`),
`agent`, `authError`, `capabilities` (`{ spaces: false }` default), `grants`
(`{ scope, generic, anyCollection, collections, missingAppCollections, images }`
or null = unknown), `offline`, `needsSignIn`, `signInReason`
(`'expired' | 'reauth' | 'scope' | null`), `_listeners` (Set),
`_accountListeners` (Set), `_revalidating` and `_checkingAccounts`
(single-flight promises).

| Member | Signature | Purpose |
|---|---|---|
| `onChange` | `(fn) => unsubscribe` | subscribe to status changes |
| `_emit` | `() => void` | call every listener with `getStatus()`, swallowing listener errors |
| `getStatus` | `() => { offline, needsSignIn, signInReason, session }` | current status snapshot |
| `_setSignIn` | `(reason: 'expired'\|'reauth'\|'scope'\|null) => void` | set needsSignIn/signInReason; emits only on a change |
| `_failure` | `(res, data, fallback) => Error{code,status[,collection,actions,base]}` | turn a failed backend response into an Error; raises needsSignIn on the two session 401s and on a 403 `SCOPE_MISSING` with `base: true` (§2.3) |
| `_noteSuccess` | `() => void` | after a successful proxy call: clear `'reauth'`; if it was, or offline, `revalidate()` (fire and forget) |
| `_readProfile` / `_writeProfile` / `_clearProfile` | `(did)` | the per-DID profile cache |
| `_enterOffline` | `() => { authenticated: true, session, offline: true }` | sign in on the saved token without the backend's word |
| `_applySession` | `(data) => void` | apply a confirmed `/oauth/session` answer |
| `_checkSession` | `(token = sessionToken) => Promise<{ res, data }>` | `GET /oauth/session` for this session or another saved token, with the 8 s abort timeout; throws on network error/abort |
| `_tokenFor` / `_setToken` / `_clearToken` | `(did[, token])` | token storage with the active pointer |
| `_dropToken` / `_setActive` | `(did)` | another account's token only (the pointer stays) / move the pointer (null removes it) |
| `_tokenDids` | `(list?) => Set<did>` | the DIDs this device holds a token for: the listed accounts' and any found by key |
| `_inSession` | `(did) => bool` | `did === userDid` with a token held: a session refused at launch keeps `userDid` but is not in session |
| `_readAccounts` / `_writeAccounts` / `_emitAccounts` | `()` / `(list)` / `()` | the `tracker-accounts` list (`utils/accounts.js`, §1.24); a write always emits |
| `accounts` | `() => [{ did, handle, displayName, avatar, lastUsed, signedOut?, signedIn, active }]` | the accounts this device has signed in with (§2.2a) |
| `onAccountsChange` | `(fn) => unsubscribe` | the list changing |
| `switchTo` | `(did) => Promise<{ ok, same?, offline?, reason? }>` | ask about that account's token, then move the pointer (the caller reloads) |
| `checkAccounts` | `() => Promise<accounts>` | ask about every other saved token; a refused one is signed out |
| `signOutAccount` | `(did) => Promise<void>` | end another account's session here (never the active one) |
| `forgetAccount` | `(did) => bool` | take a signed-out account off the list |
| `updateProfiles` | `(profiles) => void` | fresher public faces for listed accounts |
| `nextAccount` | `() => entry \| null` | who signing out would carry on as |
| `_startSignIn` | `() => nonce` | a fresh nonce added (`addPendingSignIn`) to the first store that takes the write; the nonce is returned even when none does |
| `_claimSignIn` | `(nonce) => bool` | `claimPendingSignIn` against every store, each store's list rewritten; true when any held it |
| `initialize` | `() => Promise<{ authenticated, session, offline? }>` | consume a callback redirect this browser started (its `?signin=` nonce) or restore the saved token, then validate |
| `revalidate` | `() => Promise<status>` | ask the backend about the saved session again; never signs out |
| `signIn` | `(handle, { redirectPath }?) => void` | note a nonce, then navigate to `${backend}/oauth/login?handle&redirect_uri` with the nonce on the return address |
| `signOut` | `() => Promise<{ next }>` | best-effort `POST /oauth/logout`, then clear local auth state (`grants` too), move the pointer to the next account signed in here, list this one signed out, and emit |
| `hasWriteAccess` | `(collection) => true \| false \| null` | `grantAllowsWrite(this.grants, collection)` (one NSID; `useWriteAccess` reads a list through it, §2.2 "Step-up") |
| `requestAccess` | `(collections, { returnPath }?) => Promise<{ already: true } \| { redirecting: true }>` | `POST /oauth/step-up`, then the browser goes to the returned `authUrl` (§2.2 "Step-up"); rejects with `code` (+ `retryAfter`, `collection`). Several NSIDs go in one trip (P10: Popfeed's four) |
| `proxyCall` | `(httpMethod, xrpcMethod, params = {}, body = null, { atprotoProxy }?) => Promise<data>` | one XRPC call through `/oauth/proxy` |
| `readSpace` | `(space, collections, { dids }?) => Promise<{ records, members, partial, failures }>` | `POST /spaces/read` |
| `_groups` | `(httpMethod, action, { query, body }?) => Promise<data>` | one call to `/groups/<action>` (§2.4.15): a GET drops a null or empty parameter; a refusal goes through `_failure` ("Group call failed (<status>)"); an answer is `_noteSuccess` |
| `groupHost`, `resolveGroup`, `groupSession`, `groupSignOut` | `()`, `(group)` | `GET host`, `resolve`, `session`; `POST logout` |
| `groupSignIn` | `(group, returnTo?) => authUrl` | `GET login`, then the browser goes to `authUrl` (§2.5 "Signing in as a group") |
| `asGroup` | `(group, method, { params, input }?)` | `POST act`: one XRPC call as the group |
| `groupRpc` | `(method, { group, input, params }?)` | `POST rpc`: one of the person's own calls to a group's host |
| `uploadGroupBlob` | `(group, bytes, encoding) => { blob }` | `POST upload` |
| `groupBlobUrl` | `(space, repo, cid) => object URL` | `GET blob`; the answer is the picture, a refusal JSON ("Image failed (<status>)") |
| `groupInviteNotify` | `() => { registered, reason }` | `POST notify`: **not ported** (00 C-295) |
| `_buildAgent` | `() => agent` | an object shaped like `@atproto/api`'s Agent (below) |

The agent (`_buildAgent`), every method resolves `{ data }`:

| Path | HTTP | NSID |
|---|---|---|
| `com.atproto.repo.createRecord(params)` | POST | `com.atproto.repo.createRecord` |
| `com.atproto.repo.putRecord(params)` | POST | `com.atproto.repo.putRecord` |
| `com.atproto.repo.deleteRecord(params)` | POST | `com.atproto.repo.deleteRecord` |
| `com.atproto.repo.getRecord(params)` | GET | `com.atproto.repo.getRecord` |
| `com.atproto.repo.listRecords(params)` | GET | `com.atproto.repo.listRecords` |
| `com.atproto.repo.describeRepo(params)` | GET | `com.atproto.repo.describeRepo` |
| `com.atproto.space.{createRecord,putRecord,deleteRecord,createSpace,updateSpace,deleteSpace}` | POST | `com.atproto.space.*` |
| `com.atproto.space.{getRecord,listRecords,getSpace,listSpaces}` | GET | `com.atproto.space.*` |
| `com.atproto.memberspace.{putMembers,removeMembers}` | POST | `com.atproto.memberspace.*` |
| `com.atproto.memberspace.listMembers(params)` | GET | `com.atproto.memberspace.listMembers` |
| `app.bsky.actor.getProfile(params)` | GET + `X-Atproto-Proxy: did:web:api.bsky.app#bsky_appview` | `app.bsky.actor.getProfile`: unused, and since #166 it cannot work (an authenticated AppView call needs an `rpc:` grant sign-in never asks for); not ported (§3.5) |
| `uploadBlob(bytes, { encoding })` | `POST /oauth/upload-blob` JSON `{ blob: base64, encoding }` | returns `{ data: { blob } }` |

### 1.2 `src/utils/appViewService.js`

| Name | Signature | Purpose |
|---|---|---|
| `DEFAULT_APPVIEW` | `'https://public.api.bsky.app'` | public Bluesky AppView |
| `APPVIEW_KEY` | `'tracker-appview-url'` | user override (localStorage) |
| `getAppViewUrl` | `() => string` | override with trailing `/` stripped, else default |
| `setAppViewUrl` | `(url) => void` | store (trailing `/` stripped) or remove when falsy |
| `peopleSearchHosts` | `() => string[]` | whom a search for people asks, in order: `['https://typeahead.waow.tech', DEFAULT_APPVIEW]`, or the override alone |
| `buildXrpcUrl` | `(method, params = {}, base = getAppViewUrl()) => string` | `${base}/xrpc/${method}?${URLSearchParams(non-null params)}`; no `?` when empty |
| `getAppViewProxyHeader` | `() => 'did:web:api.bsky.app#bsky_appview'` | constant, NOT derived from the override |

### 1.3 `src/utils/plcDirectoryService.js`

| Name | Signature | Purpose |
|---|---|---|
| `DEFAULT_PLC_DIRECTORY_URL` | `'https://plc.directory'` | |
| `PLC_KEY` | `'tracker-plc-directory-url'` | user override |
| `getPlcDirectoryUrl` / `setPlcDirectoryUrl` | as appViewService | |
| `buildPlcDirectoryUrl` | `(did, subPath = '') => string` | `${base}/${encodeURIComponent(did)}` + (`/` + subPath without leading slashes, when subPath) |
| `fetchFromPlcDirectory` | `(did, { subPath, signal }) => Promise<json>` | GET; `!ok` throws `PLC directory lookup failed: HTTP ${status}` |

### 1.4 `src/utils/didResolver.js`

| Name | Signature | Purpose |
|---|---|---|
| `_handleCache` | `Map<did, handle\|null>` | module-lifetime cache, never expires, caches failures as `null` |
| `resolveDidToHandle` | `(did) => Promise<string\|null>` | public AppView `app.bsky.actor.getProfile?actor=did`; `'handle.invalid'` → null; never throws |
| `resolveHandleToDid` | `(handle) => Promise<string>` | AppView `com.atproto.identity.resolveHandle?handle=`; `!ok` throws `Failed to resolve handle ${handle}: HTTP ${status}`; returns `data.did` (may be undefined) |
| `fetchDidDocument` | `(did) => Promise<doc>` | `did:plc:` → PLC; `did:web:` → `https://${rest}/.well-known/did.json`; else throws `Unsupported DID method: ${did}` |
| `extractPdsEndpoint` | `(doc) => string\|null` | first service with `id === '#atproto_pds' \|\| type === 'AtprotoPersonalDataServer'` → `serviceEndpoint` |
| `resolvePdsEndpoint` | `(handleOrDid) => Promise<{ did, pdsEndpoint, didDoc }>` | handle→DID (when not `did:`), doc, PDS; throws `No PDS endpoint found for ${input} (${did})` |
| `getRecordFromPds` | `(handleOrDid, collection, rkey) => Promise<{ did, pdsEndpoint, uri, cid, value }>` | public unauthenticated getRecord on the owner's PDS |
| `listRecordsFromPds` | `(pdsEndpoint, did, collection, { cursor, limit = 100 }) => Promise<json>` | one public listRecords page (raw `{ records, cursor }`) |

### 1.5 `src/utils/versionService.js` (PWA update applier)

`APP_VERSION` (a build-time global, default `'0.0.0'`),
`CHECK_INTERVAL_MS = 10 * 60 * 1000`, `onUpdate(fn)`,
`getVersionInfo() => { version, commit, buildTime: Date|null }` (commit and
buildTime from index.html's `<meta name="app-build">`, the commit and Unix
seconds; defaults `'dev'` and null), `hasPendingReload()`, `reloadForUpdate()`,
`applyPendingReload()`, `setBusy(busy)`, `deferNextUpdate()` (the launch gate
gave up waiting, so the next worker to take control waits like a busy one),
`checkForUpdates() => true|false|null`, `init()`. Everything except
`getVersionInfo` is service-worker machinery with no iOS equivalent (§2.10).

`src/utils/updateGate.js` (new since the first pass) is the launch update
gate: it asks for a new service worker while the boot screen is up, holds the
boot screen while one installs and reloads behind it, and after 1.5 s says
"Updating the app" where the sync words go. It is web/PWA only and is not
ported: the App Store installs a new build before the app launches, so there
is no stale cache to hold the boot screen over. Since `2ac5180` (#172) its
reload leaves a mark for the build it loads (sessionStorage
`tracker-update-reveal`, `{ at, words }`; `CARRY_MS = 4000`,
`wantsUpdateReveal()`), so that build's boot screen keeps the words and
dissolves into the app (`app/useBootReveal.js`); none of it is ported
either (11 §2.1).

### 1.6 `src/services/supabase.js`

`supabase = createClient(VITE_SUPABASE_URL, VITE_SUPABASE_ANON_KEY, { db: { schema: 'trackerapp' } })`
or `null` when either is missing. `requireSupabase()` throws
`'Supabase is not configured (set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY).'`
(unused). Hooks only ever test `!!supabase` ("the AppView is configured"); every
query lives in a service.

### 1.7 `src/services/trackerService.js`

| Name | Signature | Purpose |
|---|---|---|
| `NS` | `'app.ethogram'` | the namespace |
| `TRACKER_COLLECTIONS` | object (§2.8.1) | the one NSID map |
| `TRACKER_SUBSTRATES` (= `TRACKER_KINDS`) | `['number','time','list','dataset','game','project']` | substrates with their own collection |
| `todayLocalDate` | `(d = new Date()) => 'YYYY-MM-DD'` | LOCAL calendar day, zero-padded |
| `buildAtUri` | `(did, collection, rkey) => 'at://did/collection/rkey'` | |
| `createTracker` | `(agent, did, substrate, fields) => { substrate, rkey, uri, cid, value }` | TID rkey, putRecord (direct path; store uses the outbox) |
| `loadTrackersOfKind` | `(agent, did, substrate) => [{ substrate, uri, cid, rkey, value }]` | paged listRecords (100) |
| `loadAllTrackers` | `(agent, did, { onError }) => tracker[]` | all six substrates in parallel, newest first |
| `loadFolders` | `(agent, did) => record[]` | paged, newest first |
| `loadChallenges` / `loadParticipations` / `loadFollows` / `loadLikes` / `loadBlocks` / `loadDashboards` / `loadDashboardWidgets` | `(agent, did) => record[]` | paged own collection, `byNewest` |
| `loadPreferences` / `loadCheckins` / `loadRunningTimer` / `loadProgress` / `loadReferral` / `loadProfile` | `(agent, did) => record\|null` | `rkey: 'self'` singletons; null = absent, other failures throw |
| `byOccurrence` | `(a, b) => number` | date, startedAt, rkey ascending |
| `loadCheckinRecords` | `(agent, did) => record[]` | every `…checkin` record, `byOccurrence` |
| `loadBskyProfileRecord` | `(agent, did) => value\|null` | own `app.bsky.actor.profile/self`; null: there is none; a failed read throws |
| `updateTracker` | `(agent, did, substrate, rkey, fields) => tracker` | read-merge-write (direct path) |
| `deleteTracker` | `(agent, did, substrate, rkey) => void` | deleteRecord (direct path) |
| `logNumber` | `(agent, did, { trackerUri, date, value, note, visibility = 'unlisted' }) => entry` | deterministic day rkey upsert (direct path) |
| `appendEntry` | `(agent, did, { trackerUri, substrate, date, note, title, choice, fields, images, visibility = 'unlisted' }) => entry` | TID rkey (list/dataset; direct path) |
| `loadEntries` | `(agent, did, trackerUri) => entry[]` | every entry, filtered client-side, `byEntryTime` |
| `byEntryTime` | `(a, b) => number` | date, createdAt ascending |
| `loadEntriesByTracker` | `(agent, did) => { [trackerUri]: entry[] }` | one pass over `…entry`, grouped, each `byEntryTime` |
| `deleteEntry` / `deleteEntryForDate` | `(agent, did, rkey)` / `(agent, did, trackerUri, date)` | direct path |
| `stripLinkedDone` (private) | `(milestones) => milestones` | drop `done`/`doneAt` on rows with `trackerUri` |
| `mutateProject` | `(agent, did, rkey, mutator, { space })` | serialized (module-global chain) read-merge-write |
| `toggleMilestone` | `(agent, did, rkey, milestoneId, opts)` | flip a MANUAL milestone, refuse linked |
| `projectPercent` | `(project, { resolveDone }) => number in [0,1]` | weighted completion fraction |

### 1.8 `src/services/spaceService.js`

| Name | Signature | Purpose |
|---|---|---|
| `supportKey` (private) | `(did) => 'tracker-spaces-support-<did>'` | cached probe `{ v: bool, at: ms }`, one per account: one host may serve spaces and the next one's not |
| `UNKNOWN_METHOD_CODES` (private) | `{'MethodNotImplemented','XRPCNotSupported','NotImplemented'}` | |
| `doesntKnowSpaces` (private) | `(err) => bool` | a code above, or message `/(unknown\|unsupported) (xrpc )?method\|not implemented\|no service configured for/i`; never the status alone (00 C-264) |
| `NO_TTL_MS` | `24 * 60 * 60 * 1000` | a cached "no" expires; a "yes" never does |
| `resetSupportCache` | `(did) => void` | forget that account's memory + stored probe, and the one key builds before kept for the whole device |
| `probeSupport` | `(oauthClient, did, { force }) => { supported, reason: 'backend'\|'pds'\|null, error? }` | two gates: backend capability, PDS `listSpaces` |
| `listSpaces` | `(agent, { type, authority }) => string[]` | paged URIs of one type; the personal space's names its authority too |
| `getSpace` | `(agent, space) => { space, policy }\|null` | for its authority |
| `createSpace` | `(agent, type, { skey, policy }) => uri\|null` | default `POLICY.member()` (01 §3.15) |
| `updateSpace` | `(agent, space, policy)` | the policy whole |
| `deleteSpace` | `(agent, space)` | |
| `ensurePersonalSpace` | `(agent, did) => uri` | create-or-name the `self` personal space; no member is put in it |
| `createGroupSpace` | gone from the web since 25 December 2026 (never in the port) | `createGroupSteps` (02 §2.23) does its steps one at a time |
| `writeSpaceDescriptor` | `(agent, did, space, { name, description, rkey }) => { rkey, value }` | the folder record that names a group |
| `loadSpaceLabel` | `(oauthClient, space) => string\|null` | folder name, else challenge name |
| `listMembers` / `putMembers` / `putMember` / `removeMember` | | membership of a memberspace, for its authority |
| `readPublishedMembers` | `(oauthClient, space) => [{ did, read, write }]\|null` | the list a group publishes, for anyone in it |
| `putSpaceRecord` / `deleteSpaceRecord` / `getSpaceRecord` | | own repo in a space |
| `listSpaceRecords` | `(agent, space, did, collection) => [{ uri, cid, rkey, did, space, collection, value }]` | paged |
| `readAcrossMembers` | `(oauthClient, space, collections, opts) => oauthClient.readSpace(...)` | throws `'Space reads are not available'` without `readSpace` |
| `isOwnSpace` | `(spaceUri, did) => bool` | authority === did |
| `loadSpaceTrackers` / `loadSpaceEntriesByTracker` / `loadSpaceFolders` / `loadOwnSpaceCollection` | | the app's data out of one space |
| `loadSpaceBundle` | `(agent, did, space) => { space, trackers, entriesByTracker, folders, challenges, participations, parts, folderParts, failed }` | never throws; `parts`/`folderParts` (P8.3, P8.4) only from a space whose type declares them, the personal one (§2.8.2) |
| `loadSpaceChallengeField` | `(oauthClient, space, substrate) => { participants, trackers, entriesByTracker, partial, members }` | the private league's data |

### 1.9 `src/services/connectionService.js`

`PAGE = 100`, `DEFAULT_MAX_PAGES = 40`. `listForeignRecords(agent, did, collection, { maxPages }) => { records: value[], capped }`;
`listRepoCollections(agent, did) => string[] | null` (never throws; null = couldn't list);
`previewConnection(agent, did, connection, scale = 0) => { records: count, entries, capped }`;
`fetchSampleFields(agent, did, collection) => { sample, fields: [{ path, preview }], count }` (never throws; on error `{ sample: null, fields: [] }` WITHOUT `count`).
Every read here is a world-readable `listRecords`/`describeRepo`: it needs no
OAuth scope, so connecting another app's collection never asks for one (#166).

### 1.10 `src/services/postService.js`

`BSKY_POST = 'app.bsky.feed.post'`, `MAX_THUMB_BYTES = 976 * 1024`,
`THUMB_WAIT_MS = 5000`. `uploadImageFromUrl(agent, url) => blob|null` (private,
never throws); `createBskyPost(agent, did, { text, facets, embed, langs }) => { uri, cid, rkey }`;
`sendComposedPost(agent, did, { message, mentions, embed, ogImageUrl, langs }) => { uri, cid, rkey }`.
Since #166 the base scope grants `repo:app.bsky.feed.post?action=create&action=update`
(a `putRecord` needs both); the app never deletes a post, and a delete would
answer 403 `SCOPE_MISSING` (§2.4.5).

### 1.11 `src/services/bskyService.js`

`searchActorsTypeahead(query, limit = 8, { onError }) => [{ did, handle, displayName, avatar }]` (never throws; asks `peopleSearchHosts()` in turn, §2.8.5; `onError` hears a search no host answered);
`getProfiles(dids) => Map<did, { did, handle, displayName, avatar, description }>` (never throws).

### 1.12 `src/services/friendsService.js`

`IN_CHUNK = 50`. `loadBskyFollows(did, { max = 200 }) => { follows: [{ did, handle, displayName, avatar }], answered }`;
`loadPublicTrackerNames(dids) => { byDid: Map<did, [{ name, createdAt }]>, answered }`.

### 1.13 `src/services/feedService.js`

Tables: `FEED_VIEW='trackerapp_feed_entries'` (`sql/033`, web D-38: the public
entries of trackers that are public now, which every feed read asks in place of
`trackerapp_entry_records`), `TRACKER_TABLE='trackerapp_tracker_records'`,
`FOLLOW_TABLE='trackerapp_follow_records'`, `LIKE_TABLE='trackerapp_like_records'`,
`COMMENT_TABLE='trackerapp_comment_records'`, `SUPPORTER_TABLE='trackerapp_supporters'`,
`BLOCK_TABLE='trackerapp_block_records'`.

Every read below that takes `onError` still answers its empty value on a
failure; `onError` hears it, so a screen can say "didn't load" instead of
"none" (§2.8.7).

| Name | Signature | Purpose |
|---|---|---|
| `loadBlockEdges` | `(viewerDid, { onError }) => { outgoing: Set<did>, incoming: Set<did> }` | the AppView's block rows on either side of the viewer; never throws |
| `loadBlockExclusion` | `(viewerDid, extra = [], { localOutgoing = false, onError }) => Set<did>` | both-direction block set over `loadBlockEdges`; never throws |
| `loadRelationship` | `(viewerDid, ownerDid) => { viewerFollowsOwner, ownerFollowsViewer }` (each bool\|null) | engagement gate input |
| `excludeAuthors` (private) | `(query, set) => query` | `did NOT IN (...)` |
| `loadGlobalFeed` | `({ viewerDid, blockedDids, localOutgoing = false, limit = 40, before, onError }) => item[]` | everyone's public activity |
| `loadFollowingFeed` | `({ did, followees, blockedDids, localOutgoing = false, limit = 40, before, onError }) => { items, followingCount }` | |
| `loadUserFeed` | `({ did, viewerDid, blockedDids, localOutgoing = false, limit = 30, before, onError }) => item[]` | one actor's public activity |
| `loadSupporterSet` | `(dids) => Set<did>` | lenient (empty Set on any failure) |
| `enrichEntries` (private) | `(rows, viewerDid, excludeSet) => item[]` | rows → feed items; since Phase 8 a row's public columns only, the record's `dimension`/`unitOverride`, a workout's `entryMode`/`sport` and a public `route` (§2.8.7) |
| `routeOfRow` (private) | `(t, tr, e) => { route } \| {}` | the polyline when 08 `fieldPrivacy.broadcastRoute` passes |
| `loadFollowingDids` | `(did, { onError }) => did[]` | |
| `loadFollowerDids` | `(did, limit = 200, { onError }) => did[]` | newest first |
| `loadPublicTrackers` | `(did, limit = 30, { onError }) => discoveryRow[]` | |
| `loadFollowCounts` | `(did, { onError }) => { followers, following }` | |
| `loadEngagement` | `(subjectUri, viewerDid, blockedDids, { localOutgoing = false, onError }) => { likeCount, likedByMe, comments }` | one thread |
| `FEED_SUBJECT_COLLECTION` | `'app.ethogram.entry'` | |

### 1.14 `src/services/challengeService.js`

`LEADERBOARD='trackerapp_challenge_leaderboard'`, `CHALLENGES='trackerapp_challenge_records'`,
`PARTICIPANTS='trackerapp_challenge_participant_records'`,
`CHALLENGE_COLUMNS='uri,did,handle,name,start_date,end_date,visibility,record'`,
`MAX_IN_LIST = 100`. `challengeReadsConfigured() => !!supabase`; `dark(uri)`
(private) `= !supabase || !uri || isSpaceUri(uri)`;
`loadChallengeStandings(uri, { viewerDid = null, least = false, limit = 200 }) => { rows, of, place, answered, failed }` (§2.8.8; for a measured template, `total` is a base-unit integer at the dimension's scale, and a participant whose tracker measures another dimension is left out by the view, `sql/025_units.sql`, §2.6);
`countChallengePeople(uri) => { count, answered, failed }`;
`loadOpenChallenges({ exclude, blocked, viewerDid, limit = 6, page = 24, now }) => { items, answered, failed }`;
`firstFollowedIn(uri, dids) => did|null`.

### 1.15 `src/services/discoveryService.js`

`isDiscoveryConfigured() => !!supabase`;
`loadDiscoverTrackers({ kind = 'all', search = '', sort = 'popular', limit = 60 }) => { configured, items }` (THROWS on a query error);
`loadTrackerSavers(uri, limit = 12) => row[]` (THROWS on a query error).

### 1.16 `src/services/levelingService.js`

`LEVELS_VIEW='trackerapp_levels'`, `COLS='did,handle,xp,equipped_badge'`,
`toLevel(row) => { did, handle, xp, equippedBadge } | null`;
`loadLevel(did, { onError }) => level|null`; `loadLevels(dids) => Map<did, level>`;
`loadLeaderboard({ limit = 50, onError }) => level[]`.

### 1.17 `src/services/notificationService.js`

`loadNotificationsResult(did, limit = 50, blockedDids = [], { localOutgoing = ownRecordsNow() === 'known' }) => { ok, items }`;
`loadNotifications(did, limit, blockedDids) => items` (the same, `[]` on failure).

### 1.18 `src/services/referralService.js`

`REFERRALS_VIEW='trackerapp_referrals'`, `PENDING_REF_KEY='tracker-pending-ref'`,
`REFERRAL_XP = 100`, `PREMIUM_SCHEMES_AT = 3`, `SUPPORTER_AT = 10`,
`REFERRAL_TIERS = [{min:1,name:'Friend'},{min:3,name:'Advocate'},{min:10,name:'Ambassador'},{min:25,name:'Champion'}]`;
`referralTier(count = 0) => name|null`; `nextReferralReward(count = 0) => { at, reward }|null` (the legacy rungs: nothing shows it, D-23);
`referralPerks(count = 0) => { count, xp, premiumSchemes, supporter, tier }` (`premiumSchemes`/`supporter` are legacy flags nothing shows);
`loadReferralCount(did) => number` (lenient 0); `readReferralCount(did) => number|null` (strict; what the invites page reads, through `hooks/useReferralStats`);
`loadReferralStats(did) => perks` (no caller); `loadReferralLeaderboard({ limit = 25 }) => [{ did, handle, referrals }]`;
`buildInviteLink({ handle, did, path, params }) => url`; `captureRefFromUrl() => ref|null`;
`getPendingRef() => ref|null`; `clearPendingRef()`.

### 1.19 `src/services/reportService.js`

`reportingEnabled = !!BACKEND_URL`; `REPORT_REASONS` (5 entries, §2.8.13);
`REPORT_DETAILS_MAX = 1000`; `SUBJECT_LABEL = { account:'account', tracker:'tracker', entry:'entry', challenge:'challenge' }`;
`subjectLabel(type) => SUBJECT_LABEL[type] || 'content'`;
`submitReport(oauthClient, subject, reason, details = '') => { id }` (throws with `status`/`code`).

### 1.20 `src/services/supporterService.js`

`PATREON_URL = VITE_PATREON_URL || ''`; `stripeEnabled = !!BACKEND_URL`;
`postForm(action, fields)` (private hidden form POST); `startCheckout(oauthClient, plan)`
(S0.7: posts `{ plan, session_token }`, throws `'Not signed in.'` without a token);
`openBillingPortal(oauthClient)`; `fetchSupportInfo(oauthClient) => { ok, supporter, stripeConfigured }`
(`supporter` is `{ active, tier, source, sources }` since S0.7; the web reads no
`appStoreConfigured`); `readSupporterSet(dids) => Set|null` (strict twin of
`feedService.loadSupporterSet`; the public view `did` and `status`, `sql/027`).
iOS: 24 owns supporters (C-93); this file keeps `SupporterService`'s reads and
the two App Store calls (§3.8, 24 §6.6).

### 1.21 `src/services/pushService.js` (web push; replaced on iOS, §2.9)

`CONFIG_KEY='tracker-push-config'`, `SENT_KEY(did)='tracker-push-sent-${did}'`,
`READY_WAIT_MS=4000`, dev-only `?push=` preview states
(`['unsupported','ios','default','granted','denied']`).
Browser half: `pushSupport() => 'ok'|'unsupported'|'ios-home-screen'`,
`notificationPermission() => 'default'|'granted'|'denied'|'unsupported'`,
`watchPermission(onChange) => unsubscribe`, `listenToWorker({ onOpen, onResync }) => unsubscribe`,
`deviceSubscription() => PushSubscription|null`,
`subscribeDevice(publicKey) => { ok: true, subscription } | { ok: false, reason: 'denied'|'dismissed'|'no-worker'|'failed' }`,
`dropDeviceSubscription()`.
Backend half: `cachedPushConfig() => { status: 'loading'|'configured'|'unconfigured', publicKey, said? }` (no request),
`getPushConfig() => { status: 'configured'|'unconfigured'|'unknown', publicKey, said }` (a 404 reads unconfigured),
`putReminder(oauthClient, subscription, schedule) => { nextDueAt }`,
`deleteReminder(oauthClient, endpoint, checkinId = null) => { remaining }`,
`reminderStatus(oauthClient, endpoint) => { subscribed, checkins }`.
Ledger: `sentEndpoint(did)`, `sentFingerprint(did, checkinId, endpoint)`,
`rememberSent(did, checkinId, fingerprint, endpoint)`, `forgetSent(did, checkinId)`, `forgetPushAccount(did)`.

### 1.22 Backend endpoints (paths as served; `vercel.json` rewrites `/x` → `/api/x`)

| Method + path | Auth | Used by | iOS |
|---|---|---|---|
| `GET /oauth/login` | none | `signIn` | yes (the native redirect, §2.5, built in S0.5) |
| `GET /oauth/callback` | none (AS redirect) | the AS | yes (to the native redirect, §2.5) |
| `GET /oauth/session` | Bearer | `initialize`, `revalidate` | yes |
| `POST /oauth/logout` | Bearer | `signOut`, `signOutAccount` (another account's token) | yes |
| `GET\|POST /oauth/proxy` | Bearer | every XRPC call | yes |
| `POST /oauth/upload-blob` | Bearer | `agent.uploadBlob` | yes (an image MIME only, §2.4.6) |
| `POST /oauth/step-up` | Bearer | `requestAccess` (P10: the Books and Films sheet, through `useWriteAccess`) | yes (the native redirect covers it, §2.5) |
| `POST /spaces/read` | Bearer | `readSpace` | yes |
| `GET /groups/{host,resolve,login,session,blob}`, `POST /groups/{logout,act,rpc,upload}` | Bearer | Atmosphere Groups (§2.4.15) | yes |
| `POST /groups/notify` | Bearer | `groupInviteNotify` | no (00 C-295) |
| `GET /groups/callback` | none (the group host's redirect) | the group's host | yes (to the native address, §2.5) |
| `POST /account/delete` | Bearer | `deleteAccount` (Delete account; `docs/design/account-deletion.md` §9.1) | yes (the deletion's runner) |
| `POST /account/terms` | Bearer | `acceptTerms` (D-40, §2.4.16) | yes (`AuthSession.acceptTerms`) |
| `GET\|POST /account/email` | Bearer | `emailService` (D-41, §2.4.16) | yes (`EmailChoicesModel`) |
| `POST /email/newsletter`, `GET\|POST /email/notify`, `GET\|POST /email/unsubscribe` | the admin's secret, the cron's, a signed link | nobody's app | n/a |
| `POST /moderation/report` | Bearer | `submitReport` | yes |
| `GET /push/config` | none | `getPushConfig` | no (local notifications) |
| `POST /push/subscription` | Bearer | `putReminder`/`deleteReminder`/`reminderStatus` | no |
| `GET\|POST /push/send` | `Bearer CRON_SECRET` | the cron | no |
| `POST /api/stripe/create-checkout-session` | Bearer or form `session_token` (S0.7) | `startCheckout` | no (24, C-93) |
| `POST /api/stripe/create-portal-session` | Bearer or form `session_token` | `openBillingPortal` | no (24, C-93) |
| `GET /api/stripe/status` | Bearer | `fetchSupportInfo` | yes (the union of every provider since S0.7) |
| `POST /api/appstore/account-token` | Bearer | (iOS only) | yes (`SupporterService.appAccountToken`, 24 §6.6) |
| `POST /api/appstore/verify` | Bearer | (iOS only) | yes (`SupporterService.verifyAppStore`, 24 §6.6) |
| `POST /api/appstore/notifications` | Apple's signed payload | Apple | n/a |
| `POST /api/stripe/webhooks` | Stripe signature | Stripe | n/a |
| `GET /oauth-client-metadata.json` (built per request since #166: §2.4.11), `GET /jwks.json` | none | the AS | n/a |

Note the Stripe and App Store routes are NOT rewritten: the client calls
`${BACKEND_URL}/api/stripe/...` and `${BACKEND_URL}/api/appstore/...` (S0.7).

### 1.23 `src/services/identityService.js` (P9.1)

The account behind a sign-in handle, looked up before the trip to its host.
Public reads only, through the configured AppView and PLC directory.
`PROFILE_TIMEOUT_MS = 8000`, `HOST_TIMEOUT_MS = 4000`; each fetch has its own
timeout and also ends on the caller's `signal`.
`resolveSignInHost(did, { signal }) => host | null` (rejects only on abort);
`resolveSignInIdentity(input, { signal }) => { did, handle, displayName, avatar, host }`
(rejects `IdentityNotFoundError`, `IdentityLookupError` or an abort);
`loadAccountProfiles(dids, { signal }) => { [did]: { handle, displayName, avatar } }`
(never rejects). Rules: §2.2a "The sign-in lookup".

### 1.24 `src/utils/accounts.js` and `src/utils/signInIdentity.js` (P9.1, pure)

`accounts.js`: `ACCOUNTS_KEY = 'tracker-accounts'`, `KEEP = 12` (private);
`sortAccounts`, `readAccounts(storage)`, `writeAccounts(storage, list)`,
`rememberAccount(list, who, now)`, `markSignedOut`, `forgetAccountEntry`,
`refreshAccounts(list, profiles)`, `needsRefresh(entry)`,
`partitionAccounts(list, { activeDid, tokens, refused }) => { current, others, signedOut }`,
`nextAccountAfter(list, did, tokens)`; words `accountName`, `accountHandle`,
`accountLabel`, `lastHereWords(lastUsed, now)`, `accountMeta(entry, now)`,
`accountsRowValue(n)`, `pendingWords(pending, unkept, { when, back })`,
`switchPendingWords(pending, from, unkept = 0)`, `carryOnWords(next)`.

`signInIdentity.js`: `IdentityNotFoundError` (message `No account found for <input>`),
`IdentityLookupError` (`Could not look up <input>`, with `cause`);
`normalizeSignInInput`, `classifySignInInput => 'empty'|'url'|'did'|'handle'`,
`hostnameOf`, `hostLabelForPds`, `hostFromResourceMeta`, `identityFromProfile`,
`identityHandle`, `identityName`, `signInIdOf`; words `continueWords`,
`openingWords`, `hostPageWords`, `notFoundWords`, `lookupFailedWords`.

Who ports them (11's C-196, agreed here): this file ports
`accounts.js` (`Util/Auth/AccountList.swift`, §3.4) and `identityService.js`
(`Services/IdentityService.swift`, §3.7); 11 ports `signInIdentity.js`
(`Util/Auth/SignInIdentity.swift`, its errors `IdentityNotFound` and
`IdentityLookupFailed`), which the identity service uses.

### 1.25 `src/services/groupService.js` (D-34, `docs/GROUPS.md`)

Atmosphere Groups over the network, on `src/utils/atgroups.js`'s shapes (06,
Swift `AtGroups`). It keeps nothing but the pictures' object URLs. §2.8.17 has
each call; Swift is `AtGroupService`, one account's, and `AtGroupPictures`.

| Name | As | Swift |
|---|---|---|
| `groupsCapable`, `groupGrantHeld` | | `BFFCapabilities.takesGroups`, `.groupGrant` |
| `myGroupDids`, `ensureInbox`, `confirmMembership`, `removeConfirmation` | the person, at their own host | `myGroups`, `ensureInbox`, `confirmMembership`, `removeConfirmation` |
| `loadInvites`, `loadProfile`, `loadRoster`, `loadConfirmations` | the person, `/spaces/read` | `invites`, `profile`, `rosterForYou`, `roster` |
| `requestJoin`, `cancelJoinRequest`, `myJoinRequest`, `leaveGroup`, `createGroup`, `declineInvite`, `hostInvites`, `invitesSent`, `groupDetail`, `deleteGroup` | the person, `/groups/rpc` | the same names; `leave`, `detail` |
| `groupSession`, `signOutOfGroup`, `signInAsGroup` | the person | `session`, `signOut`; `AuthSession.signInAsGroup` (§2.5) |
| `saveAbout`, `saveJoinPolicy`, `uploadGroupAvatar`, `listJoinRequests`, `denyJoinRequest`, `putMembership`, `removeMembership`, `sendInvite`, `revokeInvite`, `putRole`, `deleteRole`, `putRule`, `deleteRule`, `createTrackerSpace`, `getSpacePolicy`, `setSpacePolicy`, `getDeclaration`, `setDeclaration` | the group, `/groups/act` and `/groups/upload` | the same names; `uploadAvatar`, `joinRequests`, `policy`, `setPolicy`, `isListed`, `setListed` |
| `groupAvatarUrl` | the person, `/groups/blob` | `AtGroupPictures.picture(of:cid:as:)` |
| `loadDeclaredGroups` | nobody, the AppView | `declaredGroups` |
| `registerInviteNotify` | | not ported (00 C-295) |

---

## 2. Semantics and gotchas the port must preserve

### 2.1 Transport and URL encoding (JS-exact)

1. **Query strings are `URLSearchParams` form encoding** everywhere the JS uses
   `URLSearchParams` (`buildXrpcUrl`, `proxyCall` GET, `listRecordsFromPds`,
   and every supabase-js filter): unreserved set is `A–Z a–z 0–9 * - . _`;
   space → `+`; everything else UTF-8 percent-encoded (uppercase hex). In
   particular `+` → `%2B`, `:` → `%3A`, `,` → `%2C`, `(`/`)` → `%28`/`%29`.
   **`URLComponents.queryItems` must not be used**: it leaves `+` unencoded,
   which Node and PostgREST decode as a space. This breaks the feed cursor
   (`indexed_at` values look like `2026-10-18T19:20:00.123456+00:00`) and any
   search with `+`.
2. **`encodeURIComponent`** where the JS uses it (`buildPlcDirectoryUrl`,
   `getRecordFromPds`, `getProfiles`' `actors=`, `resolveImageUrl`):
   unreserved `A–Z a–z 0–9 - _ . ! ~ * ' ( )`; space → `%20`.
   `encodeURIComponent("did:plc:abc!*'()~ +")` = `did%3Aplc%3Aabc!*'()~%20%2B`.
3. **Null filtering.** `buildXrpcUrl` and `proxyCall` drop params whose value
   is `null` or `undefined` (`v != null`). `0`, `false` and `''` are KEPT
   (`''` encodes as `key=`). Insertion order of the params object is the order
   of the query string (irrelevant to servers, but keep it for test vectors).
4. **Value stringification** is JS `String(v)`: numbers `100` → `"100"`,
   booleans → `"true"`/`"false"`, arrays → comma-joined (`['a','b']` →
   `"a,b"`). The BFF proxy splits the array params named in §2.4.5 on commas,
   so a Swift array param must be sent as one comma-joined value.
5. **JSON bodies** are `JSON.stringify(body || {})` with
   `Content-Type: application/json`. Integers must encode as integer literals
   (scaled ints; `JSONValue.int`). Key order is irrelevant.
6. **Fetch failures** (no response, abort, DNS) surface as errors with no
   `status`. Every consumer treats "no status" as transient. In Swift that is
   `XRPCError(status: nil, …)`.
7. **String lengths**: JS `.length` / `.slice` count UTF-16 code units;
   `Array.from(s)` / `[...s]` count Unicode code points. Swift must use
   `s.utf16.count` and `unicodeScalars` respectively, never `Character`
   (grapheme) counts. Where noted (`writeSpaceDescriptor` name ≤ 200,
   description ≤ 3000, report details ≤ 1000) the cut is UTF-16; if the cut
   would split a surrogate pair, drop the lone high surrogate (JS would keep a
   lone surrogate, which Swift `String` cannot hold; this is the only
   tolerated deviation).
8. **`trim()`** is JS `String.prototype.trim` (WhiteSpace + LineTerminator:
   TAB, VT, FF, SP, NBSP U+00A0, ZWNBSP U+FEFF, any Zs, LF, CR, U+2028, U+2029).
   Use the shared `JSText.trim` (06's `Util/Core/JSText.swift`, built; 00 §5), not
   `.whitespacesAndNewlines` (that set adds U+0085 and misses U+FEFF).
9. **Sorting is stable** in JS (ES2019+). Swift's `sort(by:)`/`sorted(by:)`
   is documented as stable too (the Swift 6.4.1 stdlib doc comment: "The
   sorting algorithm is guaranteed to be stable"), so a plain `sorted(by:)`
   with a STRICT `areInIncreasingOrder` (`<`, never `<=`; `>` for the
   descending loaders) reproduces JS order, ties included. (The built
   `Array.stableSorted(by:)`, 01's, may still decorate with the index; it is harmless.) `localeCompare` on the
   app's own values (ISO timestamps from `toISOString()`, `YYYY-MM-DD` days,
   lowercase rkeys/TIDs, check-in ids `[a-z0-9-]`) agrees with Swift's
   ordinal `<` on `String`; port `String(x || '').localeCompare(String(y || ''))`
   as ordinal compare of the two strings with missing → `""`. This holds only
   for same-format values: ICU collation is case-insensitive at the primary
   level and orders ASCII punctuation differently from code points (`'.'`
   before `'+'`, `'_'` before `'.'`, `"a"` before `"A"`, `"subjectid"` before
   `"subjectURI"`), so a foreign timestamp `…00.000Z` vs `…00+00:00` may
   diverge (tolerated), and any sort of USER/foreign strings (the
   `fetchSampleFields` dot-paths, §2.8.3) must use
   `a.compare(b, locale: Locale(identifier: "en")) == .orderedAscending`, which
   matched node's `localeCompare` on all seven probe pairs tried (case,
   `_` vs `.`, `$`, digits; swiftc 6.4.1 on Linux).

### 2.2 The BFF session lifecycle (state machine)

**Token storage.** One token per DID under `tracker-backend-session-<did>`,
plus the active pointer `tracker-backend-did`. `_setToken(did, token)` writes
both. `_clearToken(did)` removes that DID's token (when `did`) AND the active
pointer. The per-DID profile cache `tracker-backend-profile-<did>` holds
`{ session, capabilities, grants, issuer, terms, email }` as last confirmed (`grants`
since #166: an older cache without it reads as `grants: null`; `issuer`,
`terms: { accepted }` and `email: { held }`, never an address, since a launch opens on
them, "Opening ahead" below), and `ended: true` beside them from a refusal until the
session is confirmed again. On iOS: tokens in the Keychain
(§3.4), the pointer and profile cache in `KeyValueStore`. Tokens are 64
lowercase hex chars (32 random bytes) and live 30 days from creation on the
server (fixed, not sliding; §2.4.12).

**`initialize()`** (launch; on iOS also after the web auth session returns):

1. No `backendUrl` → `authError = 'VITE_BACKEND_URL is not set.'`, return
   `{ authenticated: false, session: null }`.
2. Callback consumption. Web: `trip = readCallbackQuery(location.search)`
   (below). `trip.error` → `authError = trip.error` (read whether or not a
   nonce came back). `ours = !!trip.signin && _claimSignIn(trip.signin)`
   (the nonce is spent here, good once). `ours && trip.session && trip.did` →
   `_setToken(trip.did, trip.session)`, adopt as `sessionToken`/`userDid`.
   Without a good nonce (none, unknown, spent, or 15 minutes old or more) the
   token is dropped unread and step 3's saved session, if any, stands: a
   shared link carrying `?session=&did=` signs nobody in. `trip.found` →
   `history.replaceState` to `pathname + trip.search + hash`, so the four
   params come off and the page's own query stays. A repeat of the same
   return (a reload) carries a spent nonce, so its token is dropped too, and
   it lands signed in on the token the first return stored.
   iOS: `completeSignIn(callbackURL:)` reads the callback URL that only the
   `ASWebAuthenticationSession` completion hands it, with
   `CallbackQuery.read`: `error` → `authError`; `session` AND `did` both
   non-empty → `setToken`, adopt. There is no nonce to check (`signin` is
   never present and is ignored): the protection is structural (§2.5). No
   other URL the app receives ever reaches this step. **Two checks more, as
   built (2026-12-25):** the address must be the callback's own, scheme, host
   and path; and `/oauth/session` is asked with the new token BEFORE it is
   filed, and a token whose `user.did` isn't the callback's `did` is refused.

   `readCallbackQuery(search)`: strip one leading `?`; the text up to the
   next `?` is parsed with `URLSearchParams`, and the text after it is parsed
   the same way and `set` over it (so `?signin=n1?error=x`, an address joined
   as text, reads `signin: 'n1'`, `error: 'x'`; only the first extra `?`
   splits). For each of `session, did, signin, error`: `found ||= has(k)`,
   the value `get(k) || ''` (the first occurrence), then `delete(k)` (every
   occurrence). `search` = the remaining params re-serialized by
   `URLSearchParams#toString` (form encoding: `~` → `%7E`, a raw space → `+`)
   with a leading `?`, or `''` when none remain. `found` is true when any of
   the four was present, even empty (`?session=`).
3. No token yet → restore the active DID's token (`ACTIVE_DID_KEY` →
   `SESSION_PREFIX + did`).
4. Still no token → `{ authenticated: false, session: null }` (authError kept).
5. Known offline (`navigator.onLine === false`; iOS: the path monitor says
   unsatisfied) → `_enterOffline()`.
6. `_checkSession()` throws (network/timeout 8 s) → `_enterOffline()`.
7. `isTransientStatus(res.status)` → `_enterOffline()`.
8. `!res.ok || !data.authenticated` → the session is over: `_clearToken(userDid)`,
   `_clearProfile(userDid)`, the account listed signed out (§2.2a),
   `sessionToken = null`, `session = null`, return `{ authenticated: false, session: null }`.
   (`userDid` is NOT cleared; queued outbox ops stay keyed by DID.)
9. Else `_applySession(data)`; then `authError = null` (a stale `?error=` is
   dropped when signed in anyway); return `{ authenticated: true, session, offline: false }`.

**`_enterOffline()`**: profile from cache; `session = cached.session` only if
`cached.session.did === userDid`, else `{ did: userDid, sub: userDid }`;
`capabilities = cached.capabilities || { spaces: false }`;
`grants = cached.grants || null`; `offline = true`;
`agent` built; returns `{ authenticated: true, session, offline: true }`.
`needsSignIn`/`signInReason` are not touched.

**Opening ahead** (the web's `initialize({ ahead })` at `c8fe5884`; C-332). A launch of an
account this device knows doesn't wait for step 6's answer: the check is sent
first, and the app opens on the saved session while it is out. Only where no
answer could have drawn another page than the account's own, which
`Util/Shell/LaunchAhead.swift` decides (pure, `LaunchAheadTests`), all of:

- the saved token's account has a saved profile, its own, that wasn't refused
  last time (`ended`);
- that profile says the account has accepted these terms: a whole number that
  `Terms.isDue` doesn't call due. A profile that doesn't say (one from before
  this) waits, once;
- no deletion is known of here: no note, nothing stuck, no flag of any account;
- this device's copy of the account reads, and isn't one first run may come up
  over (`OnboardingFacts.looksFirstRun`).

A sign-in on its way back is `completeSignIn`, never a launch, and always waits.
An answer that is in before the copy is read is taken the ordinary way, steps 6
to 9. Otherwise the app gets the profile's session, capabilities, grants, issuer, terms
and `email.held`, with `offline: false`, and:

- **nothing that carries the token leaves before the answer** but a sign-out:
  every call of `BFFClient`'s waits for it in `token(for:)`, from the moment the
  check is asked, so while this device's copy is being read too, and in a launch
  that stays on its loading screen until the answer; and what would
  otherwise say or mark something first asks `settled(as:)` (the store's
  `flush`, `load` and `refresh`, and the posts that wait: 02 §2.1, §2.3; the
  spaces probe; the check of the other accounts; Delete account's
  `canDelete`). Whatever takes the token itself (Support the app, a
  report) asks `settledToken(as:)`, which waits, and is nil where the check said
  the session is over;
- **confirmed**: `_applySession` as always, and everything goes. Its `terms` are
  for the next launch: nothing comes up over a page already there (`acceptTerms`
  and a sign-in's own answer still count at once);
- **refused**: as `revalidate()` below, so the page stays with the sign-in asked
  for over it. A call that waited is refused here as the server would have,
  `XRPCError.sessionEnded` (401, `FRONTEND_SESSION_INVALID`, "This session has
  ended"), so a write stays queued. A host that wants the account signed in again
  (`OAUTH_SESSION_MISSING`) is a session that stands, and everything goes;
- **`DATA_DELETED`**: this device is cleared, as at any answer, and nothing of the
  account is sent;
- **no answer, or a transient one**: an offline launch from then on
  (`offline: true`, one yield), whose calls go and fail as they would have;
- **another account, or none, by then**: what waited for the one left is refused
  with `ACCOUNT_CHANGED` and never sent, and the late answer writes nothing.

A `revalidate()` meanwhile shares the launch's check. `isReady` comes with the app
opened ahead, so what follows it (the stores' `initialize`, the deep link
waiting, reminders, the widgets) starts then. An iPhone has one client for
every scene, so the web's rules for another tab's sign-out have nothing to do here.

**`_applySession(data)`**: `u = data.user || { did: userDid }`; `userDid = u.did`;
`capabilities = data.capabilities || { spaces: false }`; `grants = data.grants || null`;
`session = { did: u.did, sub: u.did, handle: u.handle, displayName: u.displayName, avatar: u.avatar }`
(the extra profile fields the endpoint returns are dropped); `offline = false`;
`needsSignIn = !!data.oauthSessionMissing`; `signInReason = oauthSessionMissing ? 'reauth' : null`
(set directly, NO emit; so any confirmed answer also clears `'scope'`);
`_writeProfile(u.did)`; build the agent if absent.

**`revalidate()`** (after an offline launch, on reconnect, on foreground, the
shell's Retry): no token or no backend → resolve `getStatus()`. Single-flight:
concurrent callers get the same promise. Then:
- network error/timeout → no change, resolve status;
- transient status → no change;
- `res.ok && data.authenticated` → `_applySession`, then `_emit()`;
- anything else → `offline = false`, `needsSignIn = true`,
  `signInReason = SIGN_IN_CODES[data.code] || 'expired'`, `_emit()`, and the
  saved profile gains `ended: true`, so the next launch asks before it opens.
It NEVER clears the token, the agent or the queue.

**`signIn(handle, { redirectPath })`** (web): redirect path must match
`/^\/(?!\/)/` (a same-origin path, not `//host`), else `window.location.pathname`;
`back = new URL(window.location.origin + path)` (concatenated, never
resolved, so a path is never read as another host); every `CALLBACK_PARAMS`
key deleted from `back`; `back.searchParams.set('signin', _startSignIn())`;
`redirect_uri = back.toString()` (e.g.
`https://app.test/profile/did:plc:mira/check-ins?tab=1&signin=<32 hex>`);
navigate to `${backendUrl}/oauth/login?handle=<h>&redirect_uri=<uri>`. The
backend keeps that query and adds `session` and `did` (§2.4.2). Throws
`'VITE_BACKEND_URL is not set.'` without a backend (before a nonce is
written). iOS: §2.5 (no nonce, no query on the native redirect).

**`signOut()`**: if a token, `POST /oauth/logout` with Bearer (errors
swallowed); `next = nextAccount()`; then `_clearToken(did)`,
`_clearProfile(did)`, `_setActive(next?.did)`, null token/did/
session/agent, `capabilities = { spaces: false }`, `offline = false`,
`needsSignIn = false`, `signInReason = null`, the account listed signed out
(added from the session first when it isn't listed), `_emit()`; resolves
`{ next: next?.did || null }`. The full sign-out sequence (store resets, the
running clock guard, reminder removal; the browser's push subscription kept
when `next`, since it may be that account's reminders) is the store/screens
spec's `AuthSession.logout()`; it calls this. `grants` is nulled with
`capabilities`.

**`hadSession`** (`useAuth.js`): `localStorage['tracker-had-session'] === '1'`,
written `'1'` after an authenticated initialize and removed otherwise; a
paint hint only.

**Status emission rules**: `_setSignIn` emits only when `needsSignIn` or
`signInReason` actually changes. `_applySession` does not emit (initialize's
caller reads the result; revalidate emits after it). `signOut` always emits.

**Grants (#166).** Sign-in asks for write access to the app's own
collections, image uploads and creating or updating Bluesky posts (the base
scope, §2.4.14), never `transition:generic`. `GET /oauth/session` says
what the session was actually granted (`grants`, §2.4.3), read from the
stored token without a refresh, or `null` when the backend could not read it.
The client keeps it in `grants` (and the profile cache) and answers
`hasWriteAccess(collection)` = `grantAllowsWrite(grants, collection)`:

```js
export function grantAllowsWrite(grants, collection) {
  if (!grants || !collection) return null
  if (grants.generic || grants.anyCollection) return true
  if (String(collection).startsWith('app.ethogram.')) {
    return !(grants.missingAppCollections || []).includes(collection)
  }
  return (grants.collections || []).includes(collection)
}
```

`null` means unknown (an older backend, an offline launch with nothing
cached, a token the backend could not read): try the write and handle
`SCOPE_MISSING`. Every `app.ethogram.*` NSID reads as covered unless the
grant names it missing, so `…entryPart` and `…folderPart` (written only
through the `space:` grants, never a `repo:` one) read `true`. A refused
outside collection is taken out of `grants.collections` until the next
confirmed session answer (§2.3).

**Step-up (#166).** `requestAccess(collections, { returnPath })` (web) asks
for write access to another app's collections by sending the account back
through OAuth with a wider scope:

1. No backend → throws `'VITE_BACKEND_URL is not set.'`; no token → throws
   `'Not authenticated'` (no request).
2. The return address is built as `signIn` builds it (`returnPath` when it
   matches `/^\/(?!\/)/`, else `pathname + search`; the trip's params
   deleted; a fresh `?signin=` nonce set).
3. `POST ${backend}/oauth/step-up` with `Authorization: Bearer <token>`,
   `Content-Type: application/json`, body `{ collections, redirect_uri }`
   (§2.4.13). A body that isn't JSON reads as `{}`.
4. `!res.ok || data.success === false` → `_failure(res, data, 'Couldn’t ask
   for access (<status>)')` (so a 401 session code raises needsSignIn as
   anywhere else), plus `err.retryAfter = data.retryAfter` and
   `err.collection = data.collection` when present; thrown.
5. `data.already` or no `authUrl` → `{ already: true }` (nothing to add).
6. Else `window.location.href = authUrl` and `{ redirecting: true }`. The
   account's server shows what is being added and comes back through the
   ordinary callback (§2.4.2) to the return address with a NEW `session`
   token for the same DID (the callback refuses another account,
   `expect_did`), which `initialize()` takes with the nonce (step 2).

`hooks/useWriteAccess.js` wraps it with the person's words:
`useWriteAccess(collection, { returnPath })` takes one NSID or a list (P10,
D-31), and its caller is the Books and Films sheet (`useLibrarySheet.js`:
`useWriteAccess(lib ? lib.collections : null, { returnPath: <the tracker's
page> })`, Bookhive's one collection or Popfeed's four; 14 §2.11). Its
answer is `{ allowed, asking, error, retryAfter, ask }`:

- `list` = the argument as a list (a string becomes `[string]`), falsy
  items dropped; `key = list.join(' ')`.
- `allowed` = signed in and `list` not empty ? `allowedFor(list,
  hasWriteAccess)` : `false`. `allowedFor` (private) reads each
  collection's `grantAllowsWrite` answer: `false` when any is `false`,
  else `null` when any is `null` (or undefined), else `true`. So one
  refused collection refuses the list, and a grant not yet known leaves it
  unknown.
- `ask()`: `key` empty → `false`, no request. Else `asking = true`, the
  error and `retryAfter` cleared, and ONE `requestAccess(key.split(' '),
  { returnPath })` for the whole list, in its order (duplicates kept as
  given). `{ already: true }` → `asking = false`, resolves `true`.
  `{ redirecting: true }` → stays `asking` and never resolves (the page is
  leaving). A throw → `asking = false`, `error = accessWords(e)`,
  `retryAfter = e.retryAfter` when set, resolves `false`.

The sheet's access line reads `access.error || <its own words>`, and its
button `` `Let ${APP_NAME} save to ${app}` `` (`Opening your account`
while asking) calls `ask()`; 14 owns the words. On the web a grant comes
back through the callback to the tracker's page with the sheet closed
(`returnPath`); the app has no `returnPath`: the web auth sheet returns to
the same screen, the library sheet still open, with
`RequestAccessOutcome` (§3.4), and what the sheet then does is 14's.

iOS: `AuthSession.requestAccess`
(§3.4) is the same trip through the web auth sheet, which needs the native
return the sign-in needs (§2.5) on `step-up.js` too: `step-up.js` checks
`isAllowedRedirect`, so the exact native address of either kind is accepted
(§2.5 "Step-up from the app"). No nonce (as for sign-in); the redirect is
the bare `AppConfig.oauthCallbackURL`.

### 2.2a Several accounts on one device (P9.1)

The web keeps a token per DID with one active pointer, and lists the accounts
this device has signed in with (`src/utils/accounts.js`, localStorage
`tracker-accounts`): `{ did, handle, displayName, avatar, lastUsed,
signedOut? }`, public fields only, newest first, one per DID, twelve kept
(past that the oldest signed-out one goes). `_applySession` and
`_enterOffline` remember the account (`rememberAccount`: added or refreshed,
`lastUsed` now, no longer signed out); a session that ends (initialize's
step 8, a refused switch or check, `signOut`, `signOutAccount`) keeps it
listed with `signedOut: true`, so signing back in is one press, until
`forgetAccount`. `accounts()` adds `signedIn` (a token is held and it isn't
marked signed out) and `active` (`_inSession`: `did === userDid` with a
token held, so a session refused at launch is neither), and lists a token
found with no entry from its cached profile. A session that ends marks only
a listed account: one never listed (a token found by key that a check
refuses) just drops off. `markSignedOut`, `forgetAccountEntry` and
`rememberAccount` re-sort, so the list is always newest first, one per DID.

**`switchTo(did)`**: no `did` → `{ ok: false, reason: 'signed-out' }`; the
active account → `{ ok: true, same: true }`; no
token → listed signed out, `{ ok: false, reason: 'signed-out' }`; known
offline, a network error, a timeout or a transient status → `_setActive(did)`,
`{ ok: true, offline: true }` (the app launches offline on that account's
snapshot); refused or `!authenticated` → `_dropToken`, `_clearProfile`,
listed signed out, `{ ok: false, reason: 'signed-out' }`; a user DID that
isn't `did` → `signed-out` with nothing changed (token, pointer and list
kept); else `rememberAccount`, then
`oauthSessionMissing` → `{ ok: false, reason: 'reauth' }` (the pointer stays:
sign in at its host), else `_setActive(did)`, `{ ok: true }`. The caller
(`useAuth.switchAccount`) first sends what the active account queued (at
most 4 s) and, when some is left, asks before leaving it; the ops stay keyed
to that DID (`{ ok: false, reason: 'pending', pending }`; `{ leavePending:
true }` goes anyway). Then it reloads (to `opts.to` when a same-origin path,
else `/`): every per-account cache is keyed by DID.

**`checkAccounts()`**: single-flight; `_checkSession(token)` for every token
but the active one; a transient answer or no answer leaves it; a good one
(authenticated, and its user DID, when given, is that one) refreshes its
fields keeping `lastUsed`; a refused one is dropped (`_dropToken`,
`_clearProfile`) and listed signed out. **`signOutAccount(did)`** (never the
active one): `POST /oauth/logout` with that account's token (best effort),
then `_dropToken`, `_clearProfile`, listed signed out; the caller
(`useAuth.signOutAccount`) also drops its snapshot, check-in device keys and
spaces cache (keeping the browser's push subscription), and refuses
(`reason: 'clock'`) when its snapshot holds a clock running only on this
device, every time until called with `{ discardClock: true }` (no minute's
window, as `signOutEverywhere` has). **`forgetAccount(did)`** refuses
the active account and one whose token is still held; else it clears the
cached profile and takes the entry off (true). Since 26 December 2026 the
caller takes everything the account left here first, its queued ops too, and
asks by a second press when that loses something (00 C-258).
**`nextAccount()`** =
`nextAccountAfter(accounts(), userDid, _tokenDids())`: the newest other
account with a token, not marked signed out.
**`updateProfiles(profiles)`** merges fresher public faces
(`refreshAccounts`); the Accounts sheet asks `loadAccountProfiles` for the
signed-out entries that `needsRefresh` (no handle or no avatar).
`useAuth.signOutEverywhere` (the account you're in) resolves
`{ ok, next }`; with a `next` the reload carries on as it and the browser's
push subscription stays (it may be that account's reminders).

**The sign-in lookup** (`services/identityService.js`, P9.1). The sign-in
looks the account up before it leaves, and signs in by the DID (a saved
handle can be stale):
1. `resolveSignInIdentity(input)`: `GET {appView}/xrpc/app.bsky.actor.getProfile?actor=<input>`
   (8 s). A 2xx whose body names a DID → `identityFromProfile` (a
   `handle.invalid` handle reads as the typed input, or none for a DID).
   Anything else: a DID input stands as `{ did, handle: null, … }`; a
   handle asks `com.atproto.identity.resolveHandle?handle=<input>` (8 s): a
   throw → `IdentityLookupError`; a 400 or a 404 whose answer says no account
   has it (`signInIdentity.js#saysNoAccount`: the name `HandleNotFound`, or
   `/unable to resolve handle|handle not found|valid handle/i` in `message`;
   00 C-265) → `IdentityNotFoundError`; a 2xx
   with a `did` → `{ did, handle: input }`; anything else →
   `IdentityLookupError`. Then `host = resolveSignInHost(did)`.
2. `resolveSignInHost(did)`: the DID document (did:plc through the PLC
   directory, `{plc}/<encodeURIComponent(did)>`, no timeout of its own but
   the caller's signal; did:web
   `https://<domain>/.well-known/did.json`, 4 s; another method → no host),
   its `#atproto_pds`; then `GET new URL('/.well-known/oauth-protected-resource', pds)`
   (4 s): `hostFromResourceMeta` (the first `authorization_servers` entry
   with a hostname); else `hostLabelForPds(pds)` (`bsky.network` and
   `*.bsky.network` read `bsky.social`); no document or no PDS → null.
3. `loadAccountProfiles(dids)`: the DIDs de-duplicated, `did:` only, at most
   25, one `getProfiles` with repeated `actors=` (form encoded); a non-2xx
   or a throw → `{}`; each profile through `identityFromProfile(p, null)`.
The words on the button and under it (`continueWords`, `hostPageWords`, …)
are §1.24's; 11 §11.1 quotes them.

iOS: the same model. Tokens in the Keychain, one item per DID, plus the
active pointer (§3.4 `SessionTokenStore`, which gains `dropToken`,
`setActive` and `tokenDids`); the list in the app's `KeyValueStore` under
`tracker-accounts` (public fields only, the web's JSON). The active pointer
is the one answer to "which account": the store, the widget snapshot, the
intents and the Health pass act as `tokens.activeDid()` (the Keychain item
shared through the App Group, 00 §2). Every module that keeps anything per
account hears of a change only through 02's account-change hub (02 §3.10,
C-129: `leaving` for the account left, `arrived` for the next), and
its owner's spec states its handler. The switch is an in-process swap
rather than a reload: `AuthSession.switchAccount` asks `switchTo`, then the
coordinator rebinds the same per-account stores to the new DID
(`SignOutCoordinator.switchStores(to:)`, §3.4; 02 C-127); nothing
is settled first but the left account's snapshot, written before the
reset (02 §3.10), since every per-account cache is keyed by DID, as on
the web. Signing out with another account signed in carries on
as it the same way (no landing). With no reload, a drain of the account
left can still be sending after the swap, so every write goes out with the
token of the DID it names, never the active one (02 C-128, §3.4).
11 §11.1 (the sign-in) and §11.3 (the Accounts sheet) have the screens;
the shell asks each tab's top screen `canLeave()` before a switch, a trip
to a host or a sign-out runs (11 §2.1, I-79).

### 2.3 The error model

`_failure(res, data, fallback)`:

```js
let code = data?.code
if (res.status === 401 && !SIGN_IN_CODES[code] && data?.authenticated === false) code = 'FRONTEND_SESSION_INVALID'
if (res.status === 401 && SIGN_IN_CODES[code]) this._setSignIn(SIGN_IN_CODES[code])
const err = new Error(data?.error || fallback); err.code = code; err.status = res.status
if (code === 'SCOPE_MISSING') {                       // #166
  err.collection = data?.collection || null
  err.actions = data?.actions || []
  err.base = data?.base === true
  if (err.base) this._setSignIn('scope')
  else if (err.collection && this.grants)
    this.grants = { ...this.grants, collections: (this.grants.collections || []).filter((n) => n !== err.collection) }
}
```

`SCOPE_MISSING` (403, §2.4.5, §2.4.6) has two kinds. `base: true`: the
session's grant predates the app's current scope and lacks one of its own
collections; an ordinary sign-in of the same account fixes it, so the client
raises `needsSignIn` with `'scope'` (11's SignInPrompt words) and the store
keeps the op (below). `base: false`: an outside collection the session was
never granted (a step-up, §2.2, would add it), or a refusal with no
collection (the PDS's own `rpc:` refusal, an upload of a non-image MIME): the
call fails, nothing about the session changes, and a refused collection is
taken out of `grants.collections`. `_noteSuccess` clears only `'reauth'`, so
`'scope'` stays up through later successful calls until a confirmed session
answer (`initialize`, `revalidate`) or a sign-in replaces it (§5.2 row 23).

So: only a 401 that names one of the two session codes, or a 401 body with
`authenticated: false` (e.g. `/spaces/read`'s session check, which has no
code), ends the session. Any other 401 (a space credential refused, the
upload endpoint's `SESSION_EXPIRED`, the upload endpoint's code-less
`Invalid or expired session`) is about that call only.

Fallback messages: proxy `Proxy call failed (${status})`, space read
`Space read failed (${status})`, upload `'uploadBlob failed'`, step-up
`Couldn’t ask for access (${status})` (U+2019). A body that
isn't JSON reads as `{}` (status still set). A thrown fetch propagates as is
(no `status`). `proxyCall`/`readSpace` without a token throw
`new Error('Not authenticated')` (no status, no code). `uploadBlob` does not
check: without a token it sends `Bearer null` and gets the endpoint's
code-less 401. Swift: throw `XRPCError.notAuthenticated` before sending (same
outcome for every caller: uploads are not outbox ops).

`proxyCall` also treats `res.ok` with `data.success === false` as a failure.
On success it calls `_noteSuccess()` (only proxyCall does; `readSpace` and
`uploadBlob` don't) and resolves `data.data`.

**What the store depends on** (`trackerStore.js#retryable`, 02 `retryable`):
an op stays queued when offline, when `code ∈ {FRONTEND_SESSION_INVALID,
OAUTH_SESSION_MISSING, VALIDATION_TRANSIENT_ERROR}`, when `code ==
'SCOPE_MISSING' && base` (#166: the drain stops with every op kept, and
signing in again drains them), when `status == null`, when
`status >= 500 || 408 || 429`, or when the answer isn't the host's word
(02 §2.4's `isUnclear`: a 404 without a name a host gives one, any other
4xx without any that isn't about the request itself, `HOST_UNCLEAR`); any other error drops the op, so a
`SCOPE_MISSING` with `base: false` (an outside collection) is dropped like
any 403 with a name. So the Swift error MUST carry the backend `code` verbatim, the HTTP
status and `base`, and transport failures MUST have `status == nil`.

**Record-not-found** (`utils/recordNotFound.js#isRecordNotFound`, one for the
services and the store): `code` or `error` is `RecordNotFound`, or the message
matches `/could not locate record|record not found/i`. Never the status alone:
a server in front of a host that is away says 404 too, and an absence is
written over (00 C-250). A 404 in any other words is settled by one more
question to the same host (`isRecordMissing(e, rkey, list)`, 00 C-263): one
page of the collection, whole and without the record, says it is missing; the
record in it, a cursor or a list that fails is a read that failed. The
backend's proxy gives a host's answer that says so in words the code
(`backend/lib/record-not-found.js`).
A PDS answers a missing record with HTTP 400 `{ error: 'RecordNotFound', message: 'Could not locate record: at://…' }`;
the proxy forwards status 400 and `code: 'RecordNotFound'`. Public PDS reads
(`getRecordFromPds`) see the raw 400.

### 2.4 The backend HTTP contract

JSON responses carry `success` (except the Stripe POSTs' `{ error }` bodies
and the metadata/JWKS documents). `vercel.json` adds
`Access-Control-Allow-Origin: *` to every route (`/api/*`, `/oauth/*`,
`/moderation/*`, `/spaces/*`, `/push/*`) and most handlers also set it and
answer `OPTIONS` with 200 (`/push/send` and `/api/stripe/webhooks` answer
`OPTIONS` with 405). CORS is irrelevant to a native client.
`vercel.json` gives every function `maxDuration: 30` s.

#### 2.4.1 `GET /oauth/login`

Query: `handle` (required; a handle, a DID, or a PDS/entryway URL for Create
an account), `redirect_uri` or `redirect_url` (optional), `scope` (ignored),
and ANY other query param, which a WEB redirect passes through into the
authorization request options (`client.authorize(handle, { ...otherOptions, scope, state })`;
the AS may honour e.g. `prompt`). A native redirect (§2.5) passes none of
them on. Do not send stray params.

- `400 { success:false, error:'Handle is required for OAuth flow' }`
- redirect given and `!config.isAllowedRedirect(redirect)` (S0.5: the web
  frontend, or one of the native app's exact addresses, §2.4.11) →
  `400 { success:false, error:'Invalid redirect_uri. Must be an allowed frontend URL.' }` (no code)
- a native address of the scheme kind: `oauthClient.promptValuesFor(handle)`
  (the account's authorization server's `prompt_values_supported`, `[]` when
  it names none) before any authorize call or stored state; without
  `consent` → `400 { success:false, code:'NATIVE_CONSENT_UNSUPPORTED', error:"This account's server can't be asked to show its consent page, so the app can't sign in to it this way." }`
  (also without `Accept`; nothing stored); resolution throwing → the 500
  below. The https kind reads no metadata (§2.5).
- `state = JSON.stringify({ redirect_uri: redirect || config.frontendUrl, timestamp: Date.now() })`
  becomes the library's `appState` (the library's own random state key is
  what appears in the URL).
- the authorization options beside `scope` and `state`: a scheme kind
  `{ prompt: 'consent' }`, an https kind nothing, a web redirect the
  caller's other params as before.
- `Accept` contains `application/json` →
  `200 { success:true, authUrl, handle, message:'Visit the authUrl to complete authentication' }`;
  otherwise `307 Location: authUrl` (`res.redirect`, Vercel's default; the
  spec said 302 before S0.5's checks pinned it).
- failure (handle resolution, AS metadata, authorize error) →
  `500 { success:false, error }`, the message prefixed
  `Failed to initiate OAuth flow: ` by `generateLoginUrl` (the text after
  the prefix is the library's or the backend resolver's message, e.g. its
  DoH + `public.api.bsky.app` fallback throws `Failed to resolve identity: <handle>`;
  show it as is, never parse it).
  When the OAuth client itself failed to initialize (bad client metadata or
  keys) the init error's message is sent UNprefixed (`ensureInitialized`
  throws before the try).

OAuth scope requested (#166; `transition:generic` is gone): the backend
decides it, and a caller's `scope` param is dropped. `signInScopes(handle)`:
resolve the handle to a DID (`oauthClient.resolveDid`: trimmed, a leading
`@` dropped; a DID as is, else the handle resolver on the lowercased handle;
a PDS URL or any failure resolves to nothing), read the outside collections
that account connected before (`wantedBy`, §2.4.14), and when there are any,
ask for the base scope plus those of them the published metadata declares
(`requestScope` over `declaredScope`); with none, or any lookup failing, the
base scope `config.OAUTH_SCOPE` alone. The base scope is §2.4.14's 9 words
(`atproto`, `include:app.ethogram.authFull`, `blob:image/*`,
`repo:app.bsky.feed.post?action=create&action=update`, and Bookhive's and
Popfeed's five `repo:` words), plus (only when
`ENABLE_SPACES === 'true'`, appended last)
`space:app.ethogram.personal?manage=create&manage=update&manage=delete space:app.ethogram.group?authority=*&manage=create&manage=update&manage=delete`.
When `generateLoginUrl` fails with `refused` (the account's server answered
with an OAuth error: it couldn't look up the permission set, or still holds
metadata that doesn't name a word), it is called again with the next wording
(`scopes.askInTurn`): the same with the app's 23 collections one by one, then
that without outside collections or `space:` words. A sign-in never fails on
one of ours. The token names the set's collections one by one; when it holds
the set's word and none of them (a server from before permission sets,
`scopes.setLeftUnread`), the callback asks once more word by word
(`askPlainly`, `plain: true` in the state) before it makes a session. The redirect check is
`isAllowedRedirect` (§2.5). The native app sends nothing new:
the scope is the backend's choice (§5.17), for either native kind.

#### 2.4.2 `GET /oauth/callback` (the AS redirects the browser here)

Params from the AS: `code`, `state`, `iss` on success; `error`,
`error_description`, `state` on denial.

Both error redirects go through `withError(base, message)`: `new URL(base)`,
`searchParams.set('error', message)`, `toString()`. So `error` is FORM
encoded (a space is `+`, `:` is `%3A`, `,` is `%2C`), a query already on
`base` is kept whole, and a bare origin gains its `/`
(`withError('https://app.example', 'Denied')` = `https://app.example/?error=Denied`).
The old `${frontendUrl}?error=<encodeURIComponent(…)>` string join is gone.

Every answer but the CORS preflight (`OPTIONS`, `200`) is a redirect,
`307` (`res.redirect`, Vercel's default; the spec said 302 before S0.5's
checks pinned it).

- `error` param: the library's `callback()` runs (`stateOfDenial`: it reads
  and spends the state row, then throws carrying our appState), and the answer
  comes at once, without the replay wait: `307 withError(<where the sign-in
  began> || frontendUrl, error_description || error)`, never with a session.
  Where it began is the state's own `redirect_uri` when `isAllowedRedirect`
  (`beganAt`): the app's exact native address, or since 2027-01-01 the web
  page it was started from, its `?signin=` with it. A forged JSON `state`
  picks nothing.
- success: `handleCallback(params)` (the library consumes and deletes the
  state row, exchanges the code); `appState` parsed;
  redirect = `stateData.redirect_uri` when `isAllowedRedirect` (S0.5: the
  web frontend or an exact native address), else
  `frontendUrl`; (#166) a step-up's `stateData.expect_did` (§2.4.13) that is
  not the DID that came back → `307 withError(redirect, 'You signed in as a
  different account. Nothing changed; try again with the account you use
  here.')` with no session minted and nothing recorded or remembered (the
  signed-in account's own token stands), e.g.
  `https://app.example/trackers/x/edit?signin=abc&error=You+signed+in+as+a+different+account.+Nothing+changed%3B+try+again+with+the+account+you+use+here.`;
  then (#166) the DID's cached grant is dropped (`forgetGrant`), the new
  grant read (`grantedScope`) and the outside collections it covers added to
  what the account connected (`rememberWanted(did,
  beyondBase(describeGrant(granted).collections))`, add only, so
  `app.bsky.feed.post`, which the base covers for create, is never
  remembered; any failure swallowed); `sessionToken = frontendSessionStore.create(did)` (30 days);
  the outcome is recorded for replay (`done:<stateKey>`, TTL
  `OAUTH_CALLBACK_REPLAY_TTL_MS` default 5 min, with a SHA-256 user-agent
  fingerprint); `307 <redirect with searchParams.set('session', token) and
  searchParams.set('did', did)>` (existing query params on the redirect are
  kept, so the web's `?signin=<nonce>` rides back:
  `https://app.example/profile/did:plc:mira?tab=1&signin=<nonce>&session=<token>&did=did%3Aplc%3Aalice`).
- any thrown error: first `callbackReplayStore.recall(stateKey, { userAgent })`,
  which polls every 500 ms for up to `OAUTH_CALLBACK_REPLAY_WAIT_MS` (default
  8 s) for a recorded outcome with the same UA fingerprint; found → the same
  `307 …?session=&did=` (to `done.redirect` when `isAllowedRedirect`, else
  frontendUrl). Not found → `307 withError(<where it began> || frontendUrl, msg)`
  where msg is
  `'This sign-in link has expired or was already used. Please sign in again.'`
  when the message matches `/Unknown authorization session/`, else the error
  message (`Authentication failed: …`), and where it began is the address
  named by the error's `appState` (the library's, kept by `handleCallback`,
  S0.5) or by the state already parsed (a failure after the code exchange,
  such as the session store's). An unknown or expired state has no appState,
  so it always lands on the root, without the web's nonce; the others carry it,
  on the address the sign-in began at. The web reads `error` either way
  (§2.2 step 2), and says it in a toast over a shared page only with the nonce. `handleCallback` logs only the
  library error's message (the error carries the callback's params, the code
  among them), and the callback logs a redirect as `protocol//host/path`,
  never its query.

#### 2.4.3 `GET /oauth/session`

Header `Authorization: Bearer <token>`. Only GET (else `405 { success:false, error:'Method not allowed' }`).

| Status | Body |
|---|---|
| 401 | `{ success:false, error:'Missing or invalid authorization header', authenticated:false }` (no code) |
| 503 | `{ success:false, error:'Session validation temporarily unavailable, please retry', authenticated:false, code:'VALIDATION_TRANSIENT_ERROR' }` |
| 401 | `{ success:false, error:'Invalid or expired session', authenticated:false, code:'FRONTEND_SESSION_INVALID' }` |
| 401 | the same with `code:'DATA_DELETED'`: the account's data was deleted, from any device, up to a year ago. The app empties this device of it (`AuthSession.letGo(of:)`), at launch, at `revalidate`, at a switch and at `checkAccounts`; any 401 elsewhere is asked about once here |
| 200 | `{ success:true, authenticated:true, oauthSessionMissing: bool, issuer?: <the sign-in's host>, pds: <the https origin the account's writes go to> \| null, capabilities: { spaces: bool, accountDeletion: bool, groups: bool, groupHost: string \| null, groupGrant: bool, groupNotify: bool, terms: bool, email: bool }, terms: { accepted } \| null, email: { held }, grants: { scope, generic, anyCollection, collections, missingAppCollections, images } \| null, user: { did, handle?, displayName?, avatar?, description?, followersCount?, followsCount?, postsCount?, banner? } }` |
| 500 | `{ success:false, error, authenticated:false }` |

An answer with no boolean `authenticated` (a page in front of the server) is no
answer: nobody is signed out by it. `accountDeletion` is true once `sql/028` is
applied, and Delete account asks for it afresh at its confirmation.
`terms` and `email` are §2.4.16's. `pds` is for the web, which reads the account's own public records there; the
app doesn't read it (`SessionResponse` ignores a key it doesn't name).

Of Atmosphere Groups (D-34): `groups` is whether this server has them on,
`groupHost` the host New group starts groups on (null: none, joining only), and
`groupGrant` whether this sign-in may use them: false for one from before they
were on, which needs signing out and in again. The client takes them as the web
does: `groups` is on only as `true`, an empty `groupHost` is none, and
`groupGrant` is off only as `false`, since an older server that doesn't say
isn't a no. `groupNotify` isn't read (00 C-295). `takesGroups` is `spaces &&
groups` (`groupsCapable`): groups live in spaces, so neither alone will do.

`oauthSessionMissing: true` (with 200) means the token is good but the PDS
grant behind it could not be restored after 3 attempts (delays 800 ms, 1600 ms):
the client sets `needsSignIn` with `'reauth'`. Since #166 the profile comes
from the public AppView (`${PUBLIC_APPVIEW_URL || 'https://public.api.bsky.app'}/xrpc/app.bsky.actor.getProfile?actor=<encodeURIComponent(did)>`,
5 s timeout, no retry), fetched even when the OAuth session is missing (a
sign-in no longer carries the `rpc:` grant an authenticated `getProfile`
needs); `!ok` or a throw → `user` is `{ did }` only. `grants` (#166) is
`{ scope: <the granted scope string>, ...describeGrant(scope) }` (§2.4.14)
read from the stored token without a refresh (`grantedScope`, cached per
instance for `OAUTH_SESSION_CACHE_TTL_MS`, default 60 s, and dropped by
`forgetGrant`, `evictSession` and `revokeSession`; a null read is not
cached), and `null` when there is no OAuth session or the token can't
be read (treat as unknown). The fixed waits alone add up to 3.3 s in the
worst case (token validation 300 + 600 ms, restore 800 + 1600 ms) before any
I/O, then the profile read may take its whole 5 s, and each restore can also
wait up to 6 s on the cross-instance refresh lock (§2.4.12), so a slow answer
CAN exceed the client's 8 s timeout; the client then launches offline and
`revalidate()` asks again (harmless, by design).

#### 2.4.4 `POST /oauth/logout`

Header Bearer (optional). Always `200`:
`{ success:true, message:'No session to logout' }` without a header;
`{ success:true, message:'Logged out successfully' }`; or on an internal
error `{ success:true, message:'Logged out (with errors)', error }`.
Effects for a valid token: revoke the OAuth tokens with the PDS
(`session.signOut()`, falling back to `client.revoke`), force-delete the
OAuth session row, **delete every frontend session of the DID** (every
device and the web app are signed out), delete every push subscription of
the DID. An invalid token: that single token row is deleted. Non-POST → 405.
At `2ac5180`, `logout.js` (line 48) logged the first 20 characters of the
session token, a fault older than this port. #175 removed that line
(merged on main at `42a9fe7`); the DID line beside it stays. A Swift
client never logs any part of a token (only its DID).

#### 2.4.5 `GET|POST /oauth/proxy`

Headers: `Authorization: Bearer <token>`, `X-XRPC-Method: <nsid>` (a
`?method=` query param also works but is then forwarded as an XRPC param:
never use it), optional `X-Atproto-Proxy: <did>#<serviceId>`. GET carries the
XRPC params in the query string; POST carries the JSON input as the body
(`Content-Type: application/json`).

Query coercion on the server (strings in, typed out):
- booleans `reverse, validate, includeTakedowns, includeItemCount, includePins, excludeValues` → `=== 'true'`;
- numbers `limit, depth, parentHeight` → `Number()`;
- arrays `feeds, uris, actors, dids, handles, members, labelers` → split on `,`, trimmed, empties dropped.

Steps and answers:

| Condition | Status | Body |
|---|---|---|
| no/invalid Authorization header | 401 | `{ success:false, error:'Missing or invalid authorization header' }` (no code) |
| session store transient failure | 503 | `{ …, code:'VALIDATION_TRANSIENT_ERROR' }` |
| token unknown/expired | 401 | `{ success:false, error:'Invalid or expired session', code:'FRONTEND_SESSION_INVALID' }` |
| no method | 400 | `{ success:false, error:'Missing X-XRPC-Method header or method query parameter' }` |
| OAuth session not restorable (3 tries: 800/1600 ms) | 401 | `{ success:false, error:'OAuth session missing. Automatic re-authentication required.', code:'OAUTH_SESSION_MISSING' }` |
| (#166) a POST whose body is a repo write (`repoWritesOf`: `createRecord` → create, `putRecord` → create + update, `deleteRecord` → delete, each `applyWrites` op by its `$type`) that the session's grant does not cover (`firstMissingWrite`; skipped when the grant can't be read) | 403 | `{ success:false, error:"This sign-in can't write <collection> records yet.", code:'SCOPE_MISSING', collection, actions, base }`, `base` = one of the app's 23 own collections (`isAppCollection`); nothing reaches the PDS |
| upstream "Invalid token" twice (1.2 s re-restore between) | 401 | `{ success:false, error:'OAuth session expired. Automatic re-authentication required.', code:'OAUTH_SESSION_MISSING' }` |
| (#166) upstream error whose message matches `Missing required scope "<token>"` | 403 | a `repo:` token → the same `SCOPE_MISSING` body with the token's collection (positional, else its `collection` param) and `action`s; any other token (`rpc:`, `blob:`, `space:`, or one `parseToken` can't read) → `{ success:false, error: <the PDS message>, code:'SCOPE_MISSING' }` (no collection); the DID's cached grant is forgotten either way |
| a write the host's side answered with a 4xx that names no XRPC error and isn't 400, 413, 414, 415, 422, 429 or 431 (`backend/lib/unclear-answer.js`, 00 C-259) | that status | `{ success:false, error:'No clear answer from the host (HTTP <status>)', code:'HOST_UNCLEAR' }`; a space write passes as the host answered it |
| no answer from the host, or one that can't be read (`backend/lib/xrpc-status.js`) | 502 | `{ success:false, error }`; the app keeps the write |
| upstream XRPC error (a name that is one of the backend's own codes goes on as `HOST_ERROR`) | upstream status, or 500 | `{ success:false, error: message, code: <upstream error name, e.g. RecordNotFound, InvalidRequest, InvalidSwap, MethodNotImplemented> }` |
| method not on the pinned Agent | 500 | `{ success:false, error:'Unknown XRPC method: <nsid>' }` (no code) |
| success | 200 | `{ success:true, data: <the XRPC output> }` |

`com.atproto.space.*` and a policy's own methods (`com.atproto.memberspace.*`,
`personalspace`, `managedspace`; regex
`/^com\.atproto\.(space|memberspace|personalspace|managedspace)\.[a-zA-Z][a-zA-Z0-9]*$/`) bypass the
Agent and go out raw through the OAuth session's fetch handler (GET params:
array values are appended as repeated params there). A GET with a custom,
non-Bluesky `X-Atproto-Proxy` that fails with a 5xx or a network error is
retried once against `did:web:api.bsky.app#bsky_appview`. Writes are never
retried by the proxy except on the "Invalid token" race. Space calls are
never scope-checked by the proxy (they ride the `space:` grants, and a write
there is a `com.atproto.space.*` call, which `repoWritesOf` reads as no repo
write).

Outputs the app reads (`data`):
- `putRecord` / `createRecord` → `{ uri, cid, commit?, validationStatus? }`
- `deleteRecord` → `{ commit? }` (may be `{}`)
- `getRecord` → `{ uri, cid?, value }`
- `listRecords` → `{ records: [{ uri, cid, value }], cursor? }`
- `describeRepo` → `{ handle, did, didDoc, collections: [nsid], handleIsCorrect }`
- `com.atproto.space.listRecords` → `{ records: [{ collection?, rkey, cid, value }], cursor? }`
- `com.atproto.space.listSpaces` → `{ spaces: [{ space, … }], cursor? }`
- `com.atproto.space.createSpace` → `{ space }`; `getSpace` → `{ space, policy }`
- `com.atproto.memberspace.listMembers` → `{ members: [{ did, read, write }], cursor? }`

A `listSpaces` that names no `spaceType`, or lists the personal space without
your own `spaceDid`, is refused (403 `ScopeMissingError`): the sign-in's
`space:` grants cover one type each, and the personal one only your own.
- `app.bsky.actor.getProfile` → the profile view (no caller; it needs an `rpc:` grant the base scope lacks, §1.1).

#### 2.4.6 `POST /oauth/upload-blob`

Header Bearer. Body JSON `{ blob: <standard base64 with padding>, encoding: <mime> }`
(the client sends `opts.encoding || 'application/octet-stream'`; since #166
the grant covers `image/*` only, so every caller passes an image MIME:
`utils/images.js#prepareImage`'s type (a picked file at most 950,000 bytes
and not HEIC/HEIF passes through with its own `image/*` type, so a GIF or
PNG stays one; anything else is re-encoded `image/jpeg`; an empty type
sends `image/jpeg`), an OG card's own `image/*` type).
Vercel's
request-body limit (4.5 MB) caps the raw blob at ~3.3 MB; the app sends at
most 976 KB (post thumbs) / 950 KB (entry images).

| Condition | Status | Body |
|---|---|---|
| non-POST | 405 | `{ success:false, error:'Method not allowed' }` |
| no header | 401 | `{ success:false, error:'Missing or invalid authorization header' }` |
| invalid token, OR a transient session-store failure (this endpoint uses `validate()`, which collapses `validateWithDetails`' transient errors into "no DID") | 401 | `{ success:false, error:'Invalid or expired session' }` (NO code: does not raise needsSignIn) |
| missing blob / encoding | 400 | `'Missing blob data'` / `'Missing encoding/content-type'` |
| OAuth session not restorable (single try, no retry loop) | 401 | `{ success:false, error:'OAuth session not found or expired. Please re-authenticate.', code:'OAUTH_SESSION_MISSING' }` |
| (#166) the grant can be read and does not allow `encoding` (`allowsBlob`: the base grants `image/*`) | 403 | `{ success:false, error:"This sign-in can't upload <encoding> files.", code:'SCOPE_MISSING', blob: <encoding> }` (no `collection`, so `base` reads false) |
| (#166) upload error message matching `Missing required scope` (checked before the next row) | 403 | `{ success:false, error: <message>, code:'SCOPE_MISSING' }` |
| upload error message containing `expired`/`invalid`/`unauthorized` (lowercased) | 401 | `{ success:false, error:'Session expired. Please re-authenticate.', code:'SESSION_EXPIRED' }` |
| other upload error | error.status or 500 | `{ success:false, error }` |
| success | 200 | `{ success:true, data: { blob: { $type:'blob', ref: { $link: <cid> }, mimeType, size } } }` |

The server retries the PDS upload up to 3 times on `!status || >=500 || 408 || 429`
(waits 1 s, 2 s). Blob uploads are content-addressed, so a client retry is safe.

#### 2.4.7 `POST /spaces/read`

Header Bearer. Body `{ space: <space URI>, collections: [nsid] | collection: nsid, dids?: [did] }`.
Server rules: `space` trimmed and parsed (`at:space/{authority}/{type}/{skey}[…]`,
whole and strict, as 01 §3.4); collections: strings containing `.`, at
most 8 (extra silently dropped); `dids`: strings starting `did:`, at most 500.

| Condition | Status | Body |
|---|---|---|
| no header | 401 | `{ success:false, error:'Missing authorization' }` |
| invalid token / transient | 401 / 503 | `{ success:false, authenticated:false }` (no code; the client tags the 401 as FRONTEND_SESSION_INVALID) |
| bad space | 400 | `{ success:false, error:'A valid space URI is required' }` |
| no collections | 400 | `{ success:false, error:'At least one collection is required' }` |
| OAuth session missing | 401 | `{ …, code:'OAUTH_SESSION_MISSING' }` |
| a host error | its status or 500 | `{ success:false, error, code }` (on 401/403 the cached credential is evicted first) |
| success | 200 | `{ success:true, data: { space, records: [{ did, collection, rkey, cid, uri, value }], members: [did], partial: bool, failures: [{ did, collection, error }] } }` |

The hosts it reads are strangers': each address comes out of a member's DID
document, so `backend/lib/hosts.js` asks only over https, on port 443, at an
address the whole internet can reach (checked as it connects), follows no
redirect and stops at 10 MB; a host outside that is a member who couldn't be
read. `PRIVATE_HOST_ORIGINS` (unset by default) names the origins let past for
a PDS on your own machine. A host has 8 s a list and the whole read 25 s: what
hasn't come by then is in `failures`.

`members` is everyone who has written there: the authority first, then each
repo the space host's `listWriters` names whose latest entry is a write, or the
`dids` given, in which case it isn't asked. It is not the member list, which a
group publishes (`readPublishedMembers`, §2.8.2). What the authority took down
is left out of `records` and `members`: a live `!takedown` label
(`com.atproto.label.record`) in its own repo there, on a record or on its
author.

Record order: member by member, in that order; within one, the collections as
asked for, in page order. Caps: 20 pages of 1000 writers, 5000 records per
member per collection, 8 reads in parallel. `uri` is
`${spaceUri}/${did}/${collection}/${rkey}`. `partial: true` when any read of a
member failed; the caller must say so.

#### 2.4.8 `POST /moderation/report`

Header Bearer. Body `{ subjectType, reason, subjectUri?, subjectDid?, subjectCollection?, details? }`.
Constants: `SUBJECT_TYPES = ['account','tracker','entry','comment','challenge']`,
`REASONS = ['spam','harassment','inappropriate','misleading','other']`,
`MAX_DETAILS = 1000`, `MAX_URI = 512`, `MAX_DID = 256`, `MAX_NSID = 256`,
`RATE_MAX = 20` per `RATE_WINDOW_MS = 1 h`, `DUPE_WINDOW_MS = 24 h`,
`DID_RE = /^did:[a-z]+:[a-zA-Z0-9._:%-]+$/`,
`NSID_RE = /^[a-zA-Z][a-zA-Z0-9-]*(\.[a-zA-Z0-9-]+){2,}$/`,
`AT_URI_RE = /^at:\/\/[^\s/]+(\/[^\s/]+)+$/`.

Order of checks: no Supabase → `503 { success:false, code:'not_configured', error:'Reporting is not set up here' }`
(before the session); no header → `401 { success:false, authenticated:false, error:'Missing authorization' }`;
token invalid/transient → `401`/`503 { success:false, authenticated:false }`;
`validateReport` error → `400 { success:false, error }`; the same open report
(reporter, type, reason, and `subject_uri`, or `subject_did` with null uri)
within 24 h → `200 { success:true, duplicate:true, report:{ id } }`;
≥ 20 in the last hour → `429 { success:false, code:'rate_limited', error:'Too many reports. Try again later.' }`;
insert → `200 { success:true, report:{ id } }`; missing table (`42P01`/`PGRST205`)
at any step → 503 not_configured; other DB errors → `500 { success:false, error:'Could not save report' }`.
Validation (`validateReport`): every field a trimmed string; blank details →
null; details not a string → error; account reports need `subjectDid`, take
no `subjectUri`, and can't be yourself; content reports need an at-uri of 3
parts (`did/nsid/rkey`) or 7 (`authority/space/type/skey/did/nsid/rkey`), a
valid DID and NSID in the repo/collection slots, and `subjectDid`/
`subjectCollection` (when sent) equal to them. The reporter is the session DID
only (`reporter_handle` always null).

`validateReport` error strings (the 400 `error`, checked in this order):
`'Invalid subject type'`, `'Invalid reason'`, `'Invalid details'` (details
present but not a string), `'Details are too long'` (trimmed details >
1000 UTF-16 units), `'Invalid subject DID'`, `'Invalid subject collection'`,
`'Invalid subject URI'` (length > 512, regex, wrong part count, or a bad
DID/NSID slot), then for accounts `'Account report requires subjectDid'`,
`'Account report takes no subjectUri'`, `'You cannot report yourself'`; for
content `'Content report requires subjectUri'`, `'Subject DID does not match the URI'`,
`'Subject collection does not match the URI'`. The stored row:
`subject_did = subjectDid || <the URI's repo DID>`, `subject_collection` = the
URI's NSID (null for accounts), `status: 'open'`. A duplicate's
`report.id` may be `null`. Non-POST → `405 { success:false, error:'Method not allowed' }`;
any thrown error → `500 { success:false, error:'Could not save report' }`.

#### 2.4.9 `/push/*` (web push; not used by iOS, documented for completeness)

`GET /push/config` → `200 { success:true, configured, publicKey|null }`
(configured needs VAPID keys, `VAPID_SUBJECT` mailto:/https:, `CRON_SECRET`,
Supabase, the `web-push` package); 404 on a backend without the route.
`POST /push/subscription` (Bearer) with `action: 'put' | 'delete' | 'status'`:
`put { subscription:{ endpoint, keys:{ p256dh, auth } }, schedule }` →
`{ success, nextDueAt }`; `delete { endpoint, checkinId? }` → `{ success, remaining }`;
`status { endpoint }` → `{ success, subscribed, checkins:[{ checkinId, nextDueAt }] }`;
errors 400 (bad subscription/endpoint/check-in id/schedule), 401/503
`{ success:false, authenticated:false }`, 409 (20 devices per DID, 32
check-ins per device), 503 `{ configured:false }` (except `delete`). Endpoints
must be https on `fcm.googleapis.com`, `android.googleapis.com`,
`updates.push.services.mozilla.com`, `push.services.mozilla.com`,
`web.push.apple.com`, `push.apple.com`, `notify.windows.com` (host suffix) or
`PUSH_ENDPOINT_HOSTS`. `/push/send` is the cron (Bearer `CRON_SECRET`).

#### 2.4.10 Stripe

- `POST /api/stripe/create-checkout-session` — body (form-urlencoded from the
  web's hidden form, JSON also parsed) `{ plan: 'monthly'|'yearly', session_token? }`.
  Session-bound since S0.7: the token from `Authorization: Bearer` or the
  form's `session_token`; the subscription is for the session's DID, never
  one from the form. `503 { error:'Stripe is not configured on this backend.' }`
  (checked first); `401 { error:'Missing session token' }`;
  `401`/`503 { error:'Invalid or expired session' }` (503 when the store
  failed); `400 { error:'Unknown or missing plan.' }`;
  `303 Location: <Stripe Checkout URL>`; `500 { success:false, error }`.
  `success_url = ${FRONTEND_URL}/settings?support=success&session_id={CHECKOUT_SESSION_ID}`,
  `cancel_url = ${FRONTEND_URL}/settings?support=cancelled` (always the WEB app).
  Metadata `{ user_did, plan, source:'tracker-app' }` on the session and subscription.
- `POST /api/stripe/create-portal-session` — token from `Authorization: Bearer`
  or body `session_token`. `503 { error:'Stripe is not configured on this backend.' }`
  (checked first); `401 { error:'Missing session token' }`;
  `401 { error:'Invalid or expired session' }` (a transient validation failure
  also lands here); `503 { error:'Supporter status unavailable. Try again.' }`;
  `404 { error:'No Stripe customer on file for this account.' }` (also for
  one who supports only through the App Store or Patreon);
  `303 Location: <portal URL>` (`return_url = ${FRONTEND_URL}/settings`);
  `500 { success:false, error }`. Both Stripe POSTs answer a non-POST with
  `405 { error:'Method not allowed' }`.
- `GET /api/stripe/status` — Bearer.
  `401 { success:false, authenticated:false, error:'Missing authorization' }`;
  `401`/`503 { success:false, authenticated:false }`;
  `503 { success:false, authenticated:true, error:'Supporter status unavailable' }`;
  `200 { success:true, authenticated:true, stripeConfigured: bool, appStoreConfigured: bool, supporter: { active, tier: 'monthly'|'yearly'|null, source: 'stripe'|'apple'|'patreon', sources: [...] } | null }`
  (S0.7: the union of every provider, `sql/027`; `sources` the providers
  active now, in `apple`, `patreon`, `stripe` order, `[]` when none is;
  `source` and `tier` the most recently updated active entitlement's, else
  the latest one's);
  `500 { success:false, error }`. `supporter: null` with 200 means "not a
  supporter" (no row at all); rows with none active read
  `{ active: false, tier, source, sources: [] }`.
- `POST /api/stripe/webhooks` — Stripe only. Active statuses
  `active, trialing, past_due`. Applies nothing without
  `STRIPE_WEBHOOK_SECRET` (503; only `NODE_ENV=development` skips the
  signature check).
- `POST /api/appstore/account-token` (S0.7; the iOS app only; 24 §5.7) —
  Bearer. `200 { success:true, appAccountToken }` (a lower-case UUID the
  backend issues once per DID); `401`/`503 { success:false, authenticated:false }`
  (no or refused token / the session store failed);
  `503 { success:false, code:'not_configured' }` (no `APPSTORE_BUNDLE_ID`
  and `APPSTORE_APP_APPLE_ID`, or no Supabase client; checked first, as in
  `verify` and `notifications`; the status's `appStoreConfigured` reads
  the two settings alone);
  `503 { success:false, code:'retry' }`; non-POST → 405.
- `POST /api/appstore/verify` (S0.7; 24 §5.7) — Bearer, JSON
  `{ signedTransaction, signedRenewalInfo? }` (each JWS ≤ 16 KB).
  `200 { success:true, supporter }` (the status's `supporter` after this
  purchase); `400 { code:'invalid' }`; `401`/`503` as above;
  `409 { code:'other_account' }`; `422 { code: 'not_ours' | 'family_shared' | 'not_purchased' | 'no_transaction' }`;
  `503 { code: 'not_configured' | 'retry' }`; `500 { success:false }`.
  Every failure body carries `success:false`. 24 §6.6 maps them to
  `SupportVerifyAnswer`.
- `POST /api/appstore/notifications` — Apple's App Store Server
  Notifications V2 only (24 §5.7).

#### 2.4.11 `backend/lib/config.js`

- `FRONTEND_URL` default `http://localhost:5173`; `allowedFrontendUrls = [frontendUrl]`.
- `isAllowedFrontend(url)` (S0.5's guards): parse failure → false; an opaque
  origin (`"null"`: a custom scheme, `data:`, `file:`, `javascript:`,
  `about:blank`, `blob:null/…`) → false; a protocol other than `http:` or
  `https:` → false (so `blob:https://app.example/1234`, which carries its
  creator's origin, is refused); else `new URL(url).origin === new URL(allowed).origin`
  for some allowed entry, skipping any entry whose own origin is `"null"`
  (so `FRONTEND_URL=tracker://x` admits nothing). Case and default ports
  normalise (`HTTPS://APP.EXAMPLE/x` passes); `https://app.example.evil.test/`,
  `https://app.example@evil.test/`, `http://app.example/`, another port,
  `//app.example/x`, `/profile` and `''` do not.
- (S0.5) The native addresses: `NATIVE_HTTPS_REDIRECTS` and
  `NATIVE_REDIRECT_URIS`, each comma-separated, trimmed, de-duplicated and
  checked once at start (a bad entry is ignored with a warning naming the
  variable; §2.5 has the rules). `nativeHttpsRedirectUris`,
  `nativeSchemeRedirectUris`, `nativeRedirectUris` (https first),
  `refusedNativeRedirects`, the getter `allowedNativeRedirects`;
  `nativeRedirectKind(url)` → `'https'`, `'scheme'` or null by EXACT string
  match (no parsing, no normalising; a non-string → null);
  `isAllowedNativeRedirect(url)` = either kind;
  `isAllowedRedirect(url)` = `isAllowedFrontend(url) || isAllowedNativeRedirect(url)`.
  Both variables unset: `isAllowedRedirect` is `isAllowedFrontend`, and the
  web's answers are byte for byte as before. `parseNativeRedirects` and
  `parseNativeHttpsRedirects` are exported for the checks.
- Client metadata: `client_id = OAUTH_CLIENT_ID || https://${VERCEL_URL}/oauth-client-metadata.json`,
  `client_name: 'Ethogram'` (the name an account's host may show at sign-in,
  in the sheet the native app presents too; a copy of
  `src/constants/app.js#APP_NAME`, which the backend cannot import, so another
  name is an edit here as well),
  `redirect_uris = [OAUTH_REDIRECT_URI || https://${VERCEL_URL}/oauth/callback]`,
  `grant_types ['authorization_code','refresh_token']`, `response_types ['code']`,
  `application_type 'web'`, `dpop_bound_access_tokens: true`,
  `token_endpoint_auth_method 'private_key_jwt'` (ES256, `jwks_uri ${baseUrl}/jwks.json`)
  when keys exist, else `'none'`. The AS only ever redirects to the BFF's https
  callback, so a native app needs NO change here (§2.5).
- (#166) The metadata is `clientMetadataWith(registered)`, built PER REQUEST
  by `api/client-metadata.js` from the scope registry (§2.4.14; fails soft
  to `[]`), served with `Cache-Control: no-store, no-cache, must-revalidate`.
  Its `scope` is `declaredScope`: the base scope's words (Bookhive's and
  Popfeed's among them), its plain form's, then `repo:app.bsky.feed.post`
  (Bluesky, declared whole so a step-up may widen it); then `repo:<nsid>` for each registered
  outside collection (a refused one, e.g. `com.atproto.*`, never; one
  already declared not twice). An authorization
  server accepts only words this published document lists, and the
  reference PDS caches it for 10 minutes (hence `SCOPE_PENDING`). The OAuth
  client itself is built with `clientMetadata` (= `clientMetadataWith([])`).
  `OAUTH_SCOPE` (the base) and `EXTRA_SCOPE_TOKENS` (the two `space:` words
  when `ENABLE_SPACES === 'true'`, else none) are exported beside the config.
- (#168) `legalUris`: `{ policy_uri: <origin>/privacy, tos_uri: <origin>/terms }`
  from `FRONTEND_URL` (a scheme-less value read as https) only when it is
  https, its hostname contains a dot and does not end `.local`; else `{}`, so
  a local frontend never makes the metadata invalid. They sit after
  `client_uri`. An account's host may link them on its sign-in page, the
  sheet the native app shows too; they are the web's legal pages
  (`src/constants/legal.js`); the app's own links are 24's
  `AppConfig.termsURL`/`privacyPolicyURL`, unchanged by this. Computed: `https://app.example`
  and `app.example.com` → both set; `http://app.example`,
  `https://localhost:5173`, `https://tracker.local`, `not a url`, unset →
  neither (§5.17).

#### 2.4.12 `backend/lib/oauth-storage.js` (frontend sessions)

- `FrontendSessionStore.create(did, expiresInDays = 30)`: token
  `crypto.randomBytes(32).toString('hex')`, row `{ token, user_did, expires_at }`
  in `trackerapp_frontend_sessions`. Fixed expiry, no renewal endpoint: after
  30 days every call answers `FRONTEND_SESSION_INVALID` and the user signs in
  again.
- `validateWithDetails(token)`: per-instance cache (`FRONTEND_SESSION_CACHE_TTL_MS`,
  default 60 s, max 10 000) → `{ userDid, error: null }`; else up to 3 DB tries
  (waits 300 ms, 600 ms); `PGRST116` (no row) → definitive `{ userDid: null, error: null }`;
  expired → the row is deleted, definitive; failures → `{ userDid: null, error: 'SUPABASE_UNAVAILABLE' | 'QUERY_ERROR' | 'EXCEPTION' | 'MAX_RETRIES_EXCEEDED' }`
  (which endpoints answer as 503). A logout on another instance is honoured
  within the 60 s cache window.
- `deleteAllForUser(did)` (logout), `delete(token)`.
- `SupabaseSessionStore.del` is a deliberate no-op (library-triggered deletes
  are ignored), `forceDelete` is used by logout.
- `CallbackReplayStore` (§2.4.2) and the two-tier refresh lock
  (`requestLock` = in-memory + `trackerapp_acquire_oauth_lock` RPC, TTL 20 s,
  wait ≤ 6 s, fail-open).

#### 2.4.13 `POST /oauth/step-up` (#166)

Header Bearer. Body JSON (a string body is parsed; unparsable reads `{}`)
`{ collections: [nsid], redirect_uri | redirect_url }`. Answers `OPTIONS`
with 200; any other non-POST → `405 { success:false, error:'Method not allowed' }`.
Checks, in order:

| Condition | Status | Body |
|---|---|---|
| no/invalid Authorization header | 401 | `{ success:false, error:'Missing or invalid authorization header' }` (no code) |
| session store transient failure | 503 | `{ success:false, error:'Session validation temporarily unavailable, please retry', code:'VALIDATION_TRANSIENT_ERROR' }` |
| token unknown/expired | 401 | `{ success:false, error:'Invalid or expired session', code:'FRONTEND_SESSION_INVALID' }` |
| no redirect, or `!config.isAllowedRedirect(redirect)` (the web frontend or an exact native address of either kind) | 400 | `{ success:false, error:'Invalid redirect_uri. Must be an allowed frontend URL.', code:'BAD_REDIRECT' }` |
| `collections` empty after de-duplication (a non-array reads as empty) | 400 | `{ success:false, error:'Name at least one collection.', code:'NO_COLLECTIONS' }` |
| more than 10 (`MAX_PER_REQUEST`) | 400 | `{ success:false, error:'Ask for at most 10 collections at a time.', code:'TOO_MANY' }` |
| an outside NSID `connectRefusal` refuses (the app's 23 own collections are dropped quietly first) | 400 | `{ success:false, error:"Can't connect <nsid>.", code:'COLLECTION_REFUSED', collection, reason: 'not-an-nsid' \| 'app-namespace' \| 'reserved' }` |
| the grant can be read, covers every asked outside collection (`allowsRepo`, every action) and misses none of the app's own | 200 | `{ success:true, already:true, collections:[] }` |
| registering a new one fails (`ensureRegistered`) | 429 / 503 / 503 | `{ success:false, error, code:'TOO_MANY_NEW' \| 'REGISTRY_FULL' \| 'REGISTRY_UNAVAILABLE' }` (words in §2.4.14) |
| a newly asked collection not yet readable back as declared, or `generateLoginUrl` failing with `undeclaredScope` | 409 + `Retry-After: <s>` | `{ success:false, code:'SCOPE_PENDING', error:'Your account’s server hasn’t picked up this connection yet. Try again in a few minutes.', collections, retryAfter }`, `retryAfter = max(30, pendingFor(created_at) of each)` seconds (600 for one registered just now, and 600 for one with no registration date, such as an integration's collection, `app.bsky.feed.post`, Bookhive's or Popfeed's: `pendingFor` waits the whole window for an unknown date) |
| success | 200 | `{ success:true, authUrl, collections: <the missing outside ones> }` |
| anything else thrown | 500 | `{ success:false, error }` (a `generateLoginUrl` failure other than `undeclaredScope` carries its `Failed to initiate OAuth flow: ` prefix, §2.4.1) |

The scope asked for is the base, plus every outside collection the account's
grant already covers or the account connected before (`wantedBy`), plus the
missing ones, each only where the published metadata declares it
(`requestScope`). The kept ones are `beyondBase([...grant.collections,
...wantedBy])`: a collection the base already lets the session create is
dropped from that list, so the step-up keeps every outside grant except a
wider grant on `app.bsky.feed.post` (an earlier step-up's whole
`repo:app.bsky.feed.post`, delete included), which falls back to the base's
create and update (computed: grant `BASE + repo:app.bsky.feed.post`, asking
`[fm]` → 200, scope ending `blob:image/*,
repo:app.bsky.feed.post?action=create&action=update,
repo:fm.teal.alpha.feed.play`). A kept collection (granted or wanted) the
metadata doesn't declare (never registered, or refused) is dropped quietly;
a missing one that isn't declared yet answers `SCOPE_PENDING`. The authorization
request is `generateLoginUrl(did, { scope, state })` with
`state = JSON.stringify({ redirect_uri, timestamp: Date.now(), expect_did: did, add: missing })`;
it comes back through `GET /oauth/callback` (§2.4.2), which refuses another
account (`expect_did`) and records the new grant. A native address adds
nothing here: no prompt, no consent check (§2.5 "Step-up from the app"). A grant that couldn't be
read (`null`) never answers `already`: the account is sent through again with
whatever it asked (an app-only ask re-asks for the base scope, `collections: []`).
Asking for `app.bsky.feed.post` on the base grant is not `already` (the base
grants create and update; `allowsRepo` with no actions checks all three), so
it re-asks with the integration's whole `repo:app.bsky.feed.post`. Computed
answers: §5.17.

#### 2.4.14 The scope model (`backend/lib/scopes.js`, `scope-registry.js`, `sql/025_oauth_scopes.sql`; #166)

Backend only; the app reads none of it directly, only its outputs (`grants`,
`SCOPE_MISSING`, the step-up answers). `scripts/check-oauth-scopes.mjs` (9
groups, 62 checks, all passing at `7ad3c23`; 52 at `ddecb23`) asserts it,
and fails when `APP_COLLECTIONS` drifts from `lexicons/`.

- `INTEGRATIONS` (frozen, in this order): `bluesky` `['app.bsky.feed.post']`;
  for Books and films (P10, D-31) `bookhive` `['buzz.bookhive.book']` (the Books
  tracker's shelf) and `popfeed` `['social.popfeed.feed.log',
  'social.popfeed.feed.review', 'social.popfeed.feed.listItem',
  'social.popfeed.feed.list']` (the Films tracker's diary, its reviews, and
  the Watched Movies and Movie Watchlist lists; the same lists as 14's
  `LIBRARIES`). `integrationCollections()` flattens them;
  `isIntegrationCollection(nsid)` is membership. An integration's
  collections are always declared in the client metadata (§2.4.11) and
  never registered (`ensureRegistered` drops them before it reads the
  registry), so they count against no cap, and a step-up to them waits
  only on a server still holding the metadata from before they were
  declared (then `SCOPE_PENDING` with 600, §2.4.13). None is in the base
  scope: sign-in never asks for them, a step-up does (`beyondBase` keeps
  each, since the base can't create in them). `connectRefusal` is null for
  all six.

- `APP_COLLECTIONS`: the 23 record lexicons the app writes in the public repo
  (`block, challenge, challengeParticipant, checkin, checkins, comment,
  dashboard, dashboard.widget, dataset, entry, folder, follow, game, like,
  list, number, preferences, profile, progress, project, referral, time,
  timer`, each under `app.ethogram.`, in that order).
  `SPACE_ONLY_COLLECTIONS`: `entryPart`, `folderPart` (never a `repo:` word:
  they are written only into the personal space under the `space:` grants).
- The base scope (`baseScopeTokens`), word order exact: `atproto`,
  `include:app.ethogram.authFull` (`APP_SET_SCOPE`, the published permission
  set of `APP_COLLECTIONS`), `blob:image/*`,
  `repo:app.bsky.feed.post?action=create&action=update`, `repo:<nsid>` for
  each of `SIGN_IN_COLLECTIONS` (Bookhive's and Popfeed's, D-33), then
  `EXTRA_SCOPE_TOKENS`. 9 words without spaces. `plain: true` names
  `APP_COLLECTIONS` one by one in the set's place: 31 words.
- `describeGrant(scope)` → `{ generic, anyCollection, collections,
  missingAppCollections, images }`: `generic` = `transition:generic` present
  (it allows every write and every blob); `anyCollection` = generic or a
  `repo:*`; `collections` = the sorted outside NSIDs the grant lets the
  session create; `missingAppCollections` = the app's own it can't write;
  `images` = `image/*` uploads allowed. Computed: the base →
  `{ false, false, ['app.bsky.feed.post', …the five of SIGN_IN_COLLECTIONS], [], true }`; `atproto
  transition:generic` → `{ true, true, [], [], true }`; `atproto
  repo:app.ethogram.entry` (an old narrow grant) → 22 missing, no
  images; `atproto` → all 23 missing.
- `connectRefusal(nsid)`: `'not-an-nsid'` (fails the NSID shape, or longer
  than 317), `'app-namespace'` (`app.ethogram` or under it),
  `'reserved'` (`com.atproto.`, `chat.bsky.`, `tools.ozone.`), else null.
- The registry (fails soft to "none" when the tables are missing or
  Supabase is down): `trackerapp_oauth_collections` (every outside NSID
  anyone asked for; it becomes a `repo:<nsid>` word in the metadata) and
  `trackerapp_oauth_wanted` (per DID, the outside NSIDs it connected; only
  ever added to). The list of registered NSIDs is read ordered by `nsid`, at
most 400 rows, and cached 30 s per instance (a registration clears that
instance's copy; another instance, the metadata's included, can serve the
old list for up to 30 s more, inside `pendingFor`'s 600 s; a failed read is
`[]` and not cached).
Caps (env-tunable: `OAUTH_MAX_NEW_COLLECTIONS_PER_DAY`,
`OAUTH_MAX_REGISTERED_COLLECTIONS`): 10 new per account per day (`TOO_MANY_NEW`, 'You’ve
  connected a lot of new kinds of records today. Try again tomorrow.'), 400
  in all (`REGISTRY_FULL`, 'The app can’t connect any more kinds of records
  right now.'); no Supabase or a write error → `REGISTRY_UNAVAILABLE` ('The
  app can’t record new connections right now.'). `pendingFor(createdAt)` =
  seconds until `createdAt + 600 s` (`OAUTH_METADATA_CACHE_MS`), at least 0.
  Both tables are private (RLS on, revoked from anon and authenticated).

#### 2.4.15 `/groups/*` (Atmosphere Groups, `backend/api/groups/[action].js`; D-34)

`docs/GROUPS.md` says what they are. Every one but `callback` takes the Bearer
of the person's own session. A 200 is `{ success: true, data }`; a refusal
`{ success: false, error, code? }`, with `authenticated: false` only when the
Bearer itself was refused (`blob` leaves that word out). With groups off, 503
`GroupsDisabled` to all.

| Route | Sent | `data` |
|---|---|---|
| `GET host` | | `{ url, host, did, domains }`; all null and `[]` where the server has no group host |
| `GET resolve?group=` | a handle (with or without `@`) or a DID | `{ did, handle, host, hostDid }`; `hostDid` null when the host didn't say |
| `GET login?group=&redirect_uri=` | | `{ authUrl, group, redirect_uri }`: where the trip will end, which is the address sent, or the website where it isn't one the server lists (§2.5) |
| `GET session?group=<did>` | | `{ signedIn, scope }` |
| `POST logout` | `{ group }` | `{ signedIn: false }` |
| `POST act` | `{ group, method, params?, input? }` | the method's own output, null when it has none |
| `POST rpc` | `{ method, group?, input?, params? }` | the same |
| `POST upload` | `{ group, blob: base64, encoding }`: a PNG, JPEG or WebP, 2,000,000 bytes at most (413) | `{ blob }` |
| `GET blob?space=&repo=&cid=` | | not JSON: the picture, a PNG, JPEG, WebP or GIF up to 5 MB, with its `content-type` |

**Two sessions, never mixed.** `act` and `upload` go through this person's
session **as the group**, kept on the server for each person and group. Without
one: 401 `GROUP_SESSION_MISSING`, "Sign in as the group to do this". That is
about the group, and says nothing of the person's own session, so it never sets
`needsSignIn`. `rpc` and `blob` go through the person's own session, `rpc` by
their own host with `atproto-proxy: <the group host's DID>#atgrp`; those can
answer 401 `OAUTH_SESSION_MISSING`, which does. The server narrows neither to
what someone's roles allow: the group's host decides every one.

`act` lets through 16 methods and `rpc` 10, anything else 400: the Swift
`GroupActMethod` and `GroupRPCMethod`, which `BFFGroupsTests` reads against the
route's own two lists. As the group a call may name only the group's own spaces,
and an `org.atgrp.invite` made or deleted in someone's inbox (403 otherwise);
of its public repo only `org.atgrp.declaration/self`. Two of `rpc`'s are asked
of the server's own group host and name no group: `createGroup` and
`getActorInvites` (503 `NoGroupHost` without one).

A 5xx, a host that took too long and one that couldn't be reached are the
group's host not answering, never an answer.

#### 2.4.16 The terms and the account's email (D-40, D-41; `docs/EMAIL.md`)

`GET /oauth/session` says three things of them, and never the address:

- `capabilities.terms`: the server has somewhere to keep an acceptance
  (`sql/034`). `capabilities.email`: it keeps addresses (`ENABLE_EMAIL`).
- `terms: { accepted }`: the newest version of the terms this account has
  accepted, 0 for none; null where the server can't say. The client reads it only
  with `capabilities.terms`, and keeps what the session's OPENING check said
  (this launch's, a sign-in's or a change of account's): a later check never
  moves it, so the step never comes up over a page already drawn. Nothing of it
  is kept on the device: an offline launch knows nothing, and nobody is asked
  (C-311).
- `email: { held }`: an address is kept for the account.

`POST /account/terms`, `{ version, policyDate, client: "ios", news?: true }` →
`{ success: true, accepted }`. `news` is the newsletter's tick, sent only when it
was on. `GET /account/email` → `{ success: true, email, confirmed, news,
notifications }` (`email: null`: none kept), and `POST /account/email` with one
of `{ news }` or `{ notifications }` answers the same. The first refuses with a
`code` (401 `FRONTEND_SESSION_INVALID` or `DATA_DELETED`, 503 `not_configured`
or `STORE_FAILED`), the second with an `error` (400 `BAD_CHOICE`, 409 `NO_EMAIL`,
503 `UNAVAILABLE`, a plain 401); the app goes by the status alone. Each gets 20 s. An account on its way out asks none of them
(`AccountMarks.isFlagged`, asked again after every answer).

Swift: `BFFClient.acceptTerms(version:policyDate:news:as:)`, `emailChoices(as:)`
and `setEmailChoice(_:_:as:)`, each naming its account; `AuthSession`'s
`termsAccepted`, `contact` (`EmailContact`) and `acceptTerms(news:)`, which
answers nil once it is kept, `.offline` or `.failed`; `EmailChoicesModel`
(Settings' two rows, 13 §11.2), the address in memory only.

### 2.5 Native sign-in: the backend change (built in S0.5)

**Why a change was needed.** Before S0.5, `login.js` and `callback.js`
accepted a redirect only when `isAllowedFrontend`, i.e. same origin as
FRONTEND_URL. A native callback such as `app.ethogram://oauth/callback`
has origin `"null"` and was refused (400 at login). The origin comparison
could not simply be extended to custom schemes: every custom-scheme URL
shares the origin `"null"`, so an origin allowlist entry for one scheme
would admit all of them.

**What the AS sees does not change.** The authorization server still redirects
to the BFF's https `/oauth/callback` (the client's only registered
`redirect_uri`); the native address is only the BFF's own post-login redirect.
Client metadata, keys, `application_type: 'web'` and the confidential client
all stay as they are (`check-native-auth.mjs` pins it: no native address in
the metadata).

**Two kinds of native address (`backend/lib/config.js`).** Both env vars are
comma-separated, trimmed and de-duplicated, read once at start, and unset by
default. An entry that breaks a rule below is ignored with a warning naming
its env var (a non-canonical one is told how to write it); an entry in the
other kind's list is ignored too.
- **`NATIVE_HTTPS_REDIRECTS`, the one to use**, e.g.
  `https://<frontend>/oauth/native`. The app holds that host as an associated
  domain and its `ASWebAuthenticationSession` intercepts the address
  (`callback: .https(host:path:)`). No other app can claim the host, so a
  session sent there reaches the app that started the sign-in, or the
  person's own browser, never a third app. An entry must be https and
  canonical (`new URL(e).href === e`), on a public domain (the host has a
  dot; no IP, `[…]`, `localhost` or `.local`), with a path other than `/`,
  no port, user, password, query or fragment (not even a bare `?` or `#`),
  and at most 512 characters.
- **`NATIVE_REDIRECT_URIS`, the fallback**, off unless set:
  `app.ethogram://oauth/callback` (00 C-15's address). Any app on a
  device can register a scheme, and the session goes to whichever app claims
  it, so a sign-in someone else started (a link to `/oauth/login` naming the
  victim's handle) could end in their app. The login forces the account's
  consent page for it (below), and the backend warns at start whenever it is
  set. An entry must have a scheme with a dot (reverse-DNS, RFC 8252 §7.1,
  which rules out http, https, javascript, data, file and blob), be
  canonical, carry no user, query or fragment, and be at most 512
  characters: `tracker://oauth/callback` and an upper-case scheme are
  refused.

**The match is exact.** `nativeRedirectKind(url)` answers `'https'`, `'scheme'`
or null by the string, character for character: no parsing, no normalising
(a parser reads `APP.ETHOGRAM://oauth/callback`, `…/oauth/./callback`,
`…/oauth/x/../callback`, a trailing `/`, `?` or space as the same address;
each is refused). `isAllowedNativeRedirect` is either kind, and
`isAllowedRedirect(url)` is `isAllowedFrontend(url) ||
isAllowedNativeRedirect(url)`. `isAllowedFrontend` never matches an opaque
origin on either side and needs http or https (§2.4.11). Both lists unset:
`isAllowedRedirect` is `isAllowedFrontend`, and the web flow is exactly as
before. `config.js` also exports `parseNativeRedirects` and
`parseNativeHttpsRedirects`.

**Login (§2.4.1).** In order: no handle → 400; a redirect that isn't
`isAllowedRedirect` → 400 (before the account's server is asked). For the
scheme kind only, `oauthClient.promptValuesFor(handle)` reads the account
server's `prompt_values_supported`; without `consent` in it the answer is
`400 { success:false, code:'NATIVE_CONSENT_UNSUPPORTED', error:"This
account's server can't be asked to show its consent page, so the app can't
sign in to it this way." }`, with nothing sent to the server and no state
stored; a server that can't be resolved → 500 (fails closed). State is
`{ redirect_uri, timestamp }` as the web's. What else goes to authorize,
beside `scope` and `state`: `prompt: 'consent'` for the scheme kind, nothing
for the https kind, the caller's other query params for the web as before;
the caller's own `scope` is always ignored. The consent page is forced
because `@atproto/oauth-provider` approves a returning account silently, and
`login.js` used to pass a caller's `prompt=none` on. Its cost: the consent
page shows on every scheme sign-in. bsky.social lists `consent`.

**Callback (§2.4.2).** Every redirect is a 307.
1. Success: the target is the state's `redirect_uri` when `isAllowedRedirect`,
   else FRONTEND_URL. `searchParams.set` adds the session, so a native
   sign-in lands at `app.ethogram://oauth/callback?session=<64 hex>&did=did%3Aplc%3Aalice`
   (or `https://<host>/oauth/native?session=…&did=…`), and the web keeps its
   `signin` nonce. The answer is remembered for replay (same state key and
   user agent within 5 minutes → the same Location).
2. The `error` param, with a native list set: `stateOfDenial` lets the
   library's `callback()` read and spend the state row; it throws
   `OAuthCallbackError` carrying our appState, and the denial goes at once
   (no replay wait) to the native address it names
   (`…?error=Denied`, or `…?error=access_denied` without a description),
   else to FRONTEND_URL's root. Never with a session. A web denial now
   spends its state row, and a `state` param written as our JSON no longer
   picks a target. Both lists unset: the old branch runs unchanged.
3. A failure after the state was read (the code exchange, the issuer check,
   or the session store: `…?error=Supabase+client+not+available`) goes back
   to the native address named by `error.appState ?? appState`, never with
   a session. `handleCallback` keeps the library's appState on the error it
   rethrows, and logs only the message (the library's error carries the
   callback's params, the code among them). An unknown or expired state
   lands on FRONTEND_URL's root with the expired-link sentence: nothing says
   it was native.
4. Logs show a redirect as `protocol//host/path`, never its query.

`ASWebAuthenticationSession` intercepts the redirect to its callback. A user
who closes the sheet never reaches the callback: the session reports
`canceledLogin` to the app, and the state row expires after 1 h.

**Step-up from the app (#166).** `POST /oauth/step-up` (§2.4.13) takes an
exact native address of either kind as `redirect_uri`; state is
`{ redirect_uri, timestamp, expect_did, add }`, and the callback hands the
new session back to that address, or
`…?error=You+signed+in+as+a+different+account.+Nothing+changed%3B+try+again+with+the+account+you+use+here.`
with no session when another account comes back. A step-up adds no prompt
and no consent check for either kind, and needs none: it takes the
account's own Bearer session, and the callback refuses any other DID
(`expect_did`). Its other answers are unchanged. The app opens its
`authUrl` in the same sheet with the same callback (§3.4 `requestAccess`).

**Signing in as a group (D-34, C-291).** The same sheet and the same callback
address, for a different thing: the group's host asks the person to approve this
app running the group, and the session is made and **stays on the server**, under
the account that asked. `GET /groups/login` takes an exact native address of
either kind as `redirect_uri` and answers with the one it will use, so the app
refuses an answer naming any other **before a sheet opens**: a server that
doesn't list the address would leave the person on the website. No consent page
is asked for on the scheme kind, unlike a sign-in's: an app that claims the
scheme reads only that someone signed in as a group.

The return is `<address>?group-signin=done&group=<did>`, or
`?group-signin=failed&error=<words>` for a denial, an approval by someone else
or by nobody the host names (`nobody_named`), and any other failure once the
sign-in's state was read. One whose state is unknown, expired or used lands on
the website's root, where the person closes the sheet. **It is a hint**: any
page or app can open such an address. So it is read only from the sheet the app
itself opened; `GET /groups/session`, asked as the account the trip was for,
decides; and the return's own `error` is shown only when that says no, as one
line of a stranger's words (C-240). It never passes `completeSignIn`, so one
carrying `session` and `did` signs nobody in. A sheet the person closed is asked
about all the same: they may have approved, and closed the page after.

**The callback address (owner decisions, I-61).** The https kind needs
a host the app claims, a path on it, an `apple-app-site-association` file
there and the Team ID; none exists yet. The backend's notes say an `.https`
callback needs a `webcredentials:<host>` associated domain plus that file:
this comes from Apple's error text, not its docs, and is unverified (check
it on a Mac before 23 states it). Never list the path under `applinks`, so
a session someone else's sign-in sends there opens in the person's own
browser, not the app. On FRONTEND_URL's own host (e.g.
`https://<frontend>/oauth/native`) only the exact string is native: a
variant (`…/oauth/native?x=1`, `…?signin=n1`, `https://APP.example/oauth/native`)
still passes `isAllowedFrontend` as a web redirect, so the login passes
the caller's params on (`prompt=none` included) and the session is sent
there. That is harmless only while (1) the path is never an `applinks`
path and (2) the web page there never takes `?session=` without the nonce
(`initialize()` already requires it). On another host
(`https://login.example/oauth/native` in the check script) nothing else on
that host is a redirect. Release builds set `TrackerOAuthCallbackURL` to
the https address; the scheme default (§3.2) is the fallback.

**Not built:** the optional one-time `code` exchange (`POST
/oauth/native/exchange`, 00 I-10): the callback could append `code=<random>`
(stored as `native:<code>` → `{ token, did }`, 2 min) for the app to
exchange, so the token rides no redirect log. With
`ASWebAuthenticationSession` the callback URL is handed to the app only
(never to Safari's history), so `?session=&did=` is acceptable for v1.

**Recommended native flow** (TrackerKit `AuthSession` + app `WebAuthenticator`):
1. `GET ${backend}/oauth/login?handle=<h>&redirect_uri=<encoded callback>`
   with `Accept: application/json`. 200 → `authUrl`; 4xx/5xx → show `error`
   in-app without opening a web sheet (bad handle, backend down, the
   account's server can't show a consent page: C-137).
2. Present `ASWebAuthenticationSession(url: authUrl, callback: .https(host:path:))`,
   or `callback: .customScheme("app.ethogram")` for the fallback
   (`AppConfig.nativeCallback`, §3.2), with
   `prefersEphemeralWebBrowserSession = false` (reuse the PDS's login
   cookies, like the web). User cancel → `authError = 'access_denied'`
   (the screens spec maps it to "Sign-in was cancelled…").
3. Callback URL → `completeSignIn(callbackURL)` = §2.2 `initialize()` steps
   2–9 with the URL's `session`, `did`, `error`, read by `CallbackQuery.read`
   (§3.4, the port of `readCallbackQuery`). The backend builds every one of
   them with `URLSearchParams` (`searchParams.set`, the error redirects
   through `withError` too), so decode as form data: `+` → space, then
   percent-decode (`URLComponents.queryItems` leaves `+` as is). Form
   decoding also reads a `%20` from an older backend's
   `encodeURIComponent` join.
4. The web's `redirectPath` (return to the deep link the visitor came from) is
   kept in the app's router across the sheet; nothing round-trips.

**The sign-in nonce, and why the port has none.** Since P6.19 the web takes a
returned session only with the one-time `?signin=` nonce its browser wrote
before it left (§2.2 step 2), because a shared link carrying
`?session=&did=` used to sign its visitor into someone else's account. The
native redirect cannot carry one: a native address matches exactly, so any
query on it is refused (`app.ethogram://oauth/callback?signin=n1` →
false, §5.15) and `login.js` answers 400. (On FRONTEND_URL's host the
same `?signin=n1` variant is a web redirect instead, above.) The port needs
none for the same protection, because it is structural:
- the app registers no URL type (00 C-15: no `CFBundleURLTypes`), so its
  callback opens nothing else in the app; only the
  `ASWebAuthenticationSession` that started the sign-in intercepts it, and
  only its completion handler hands `completeSignIn` a URL. For the https
  kind, no other app can claim the host; for the scheme kind, the forced
  consent page means a sign-in nobody started is never approved unseen;
- every other URL the app receives (a universal link through
  `onOpenURL`/`onContinueUserActivity`, I-7; a `/s` destination the app
  routes itself) goes through `CallbackQuery.read` first: `session`, `did`,
  `signin` and `error` are stripped and never read, not even `error` (the
  web, unlike this, reads `error` without a nonce; 00 C-96). The router (11)
  routes the remaining path and query; `?ref=` capture (§2.8.12) reads the
  same stripped URL.
- as built, the callback's exact address is checked and the server is asked
  whose session it is before it is kept (§2.2 step 2). A hostile host can
  still end its own sign-in with a session of an account the person didn't
  mean, shown under that account's own name: I-117.

What this protects against: a link carrying someone's `session` and `did`
signing a visitor into that account, on the web or in the app. What it does
not: (1) for the scheme kind, a person who approves the consent page of a
sign-in someone else started, then lets the browser open the other app,
hands that app their session (only the https kind closes it; don't set
`NATIVE_REDIRECT_URIS` in production where the https kind works); (2) the
token itself riding the 307's `Location` to the app, where anything that
records that response (a logging proxy, hosting logs) can keep it. That is
still the `code` exchange above (00 I-10).

`signOut` from iOS still calls `/oauth/logout`, which signs out EVERY session
of the DID including the web app (open question).

### 2.6 The Supabase AppView (PostgREST) contract

**Configuration.** `VITE_SUPABASE_URL` + `VITE_SUPABASE_ANON_KEY`; either
missing → the AppView is "not configured" (`supabase === null`) and every
service answers its dark value without a request. Schema `trackerapp`.

**Request shape** (postgrest-js 2.108.2, verified at source):
- URL `${SUPABASE_URL}/rest/v1/<table>?<query>`.
- Headers on every request: `apikey: <anonKey>`, `Authorization: Bearer <anonKey>`
  (the same key, whatever its format), `Accept-Profile: trackerapp` (GET/HEAD).
  Nothing else: the web made its client with supabase-js until 2027-01-01,
  which also sent `X-Client-Info`.
- `.select(cols)` → `select=<cols with whitespace removed outside double quotes>`.
- `.select(cols, { count: 'exact', head: true })` → method `HEAD`, header
  `Prefer: count=exact`; the count is `parseInt` of the part after `/` in the
  `Content-Range` response header (`0-24/214` or `*/214`); `data` is null.
- `.eq(c, v)` → `c=eq.<v>`; `.gt/.gte/.lt/.lte` likewise; `.ilike(c, p)` →
  `c=ilike.<p>` (`%` and `*` are wildcards; user input is NOT escaped).
- `.in(c, values)` → `c=in.(<v1>,<v2>)` with the values DE-DUPLICATED
  (`new Set`, first occurrence order) and a value wrapped in double quotes
  when it contains `,`, `(` or `)`.
- `.not(c, op, v)` → `c=not.<op>.<v>` (verbatim; feedService passes
  `(${[...set].join(',')})` unquoted).
- `.or(filters)` → `or=(<filters>)` verbatim.
- `.order(c, { ascending })` → `order=c.asc|c.desc`; a second `.order` APPENDS
  with a comma: `order=save_count.desc,created_at.desc`.
- `.limit(n)` → `limit=n`.
- `.maybeSingle()` (GET): the response array is post-processed: length 0 →
  `data: null`; 1 → the row; >1 → `error { code:'PGRST116', message:'JSON object requested, multiple (or no) rows returned' }`, status 406.
- `.single()` is not used by the frontend.

**Response handling** (never throws in the app's usage; re-verified against
`postgrest-js@2.108.2` `processResponse`): 2xx → `data` = parsed JSON (empty
body → null; a non-JSON 2xx body → `error = { message: <body> }`), `count` as
above (only when the request carried `Prefer: count=…` AND the response has a
`Content-Range` with a `/`; otherwise `count` stays null even with no error).
(A refusal whose JSON body is `null` gives `error: null` and `data: null` in
supabase-js, which a service reads as empty; iOS reads it as an error, code
and message empty.)
Non-2xx → `error` = the parsed JSON body (`{ code, message, details, hint }`),
`data: null`; a non-JSON error body → `error = { message: <body> }` (no code);
two 404 special cases are NOT errors: a 404 whose body is a JSON ARRAY →
`data: []`, `status: 200`; a 404 with an EMPTY body → `error: null`,
`data: null`, `status: 204`. A thrown fetch → `error = { message: '<name>: <message>', code: '', details, hint }`,
`status: 0`. GET/HEAD are retried up to 3 times (`DEFAULT_MAX_RETRIES`) on a
fetch error (not an abort) or status 520/503: delay `min(1000 * 2^attempt, 30000)` ms
(1 s, 2 s, 4 s), or for a STATUS retry `max(0, parseInt(Retry-After) || 0)`
seconds when that header is present; header `X-Retry-Count: <n>` on retries.
Every service checks `error` and maps to its own empty/failed answer.

**Numbers.** `bigint` columns (`value`, `id`, counts) arrive as JSON numbers;
`numeric` (`SUM(value)` → `total`) arrives as a JSON number; decode
leniently (integer, double, or numeric string). `date` → `"YYYY-MM-DD"`.
`timestamptz` → `"2026-10-18T19:20:00.123456+00:00"` (microseconds, offset,
not `Z`): parse with a tolerant ISO parser (1–6 fractional digits, `Z` or
`±hh:mm`), and pass cursors back verbatim (encoded per §2.1.1).

**Row limits.** Queries without `.limit` (likes/comments in enrichment, the
follow set, block rows) are capped by the project's PostgREST max-rows
(Supabase default 1000). Keep the behaviour.

**Tables, views and RPCs the frontend reads** (all anon SELECT; no RPC is
called by the frontend):

| Object | Kind (sql) | Columns read | Filters / order / limit | Service |
|---|---|---|---|---|
| `trackerapp_feed_entries` | view (033, `security_invoker`; web D-38) over `trackerapp_entry_records`: public entries whose tracker is public now, or isn't indexed. The table: (010, +015 `auto`,`backfill`, +017 `title`, +019 `choice`,`fields`, +022 `started_at`,`ended_at`, +023 `rounds`,`opponent`,`result`, +026 `route`) | `*` (so `route` arrives too; the app reads the route from `record.route` instead, §2.8.7) | `visibility=eq.public`, `or=(backfill.is.null,backfill.eq.false)`, `did=not.in.(…)` / `did=in.(…)` / `did=eq.`, `indexed_at=lt.<cursor>`, `order=indexed_at.desc`, `limit=40` (user feed `30`) | feed |
| `trackerapp_tracker_records` | table (010, +014 `source_uri`,`source_did`, +019 `input_method`,`goal`,`rating`,`vocabulary`,`fields`,`rollups`, +021 `engagement`, +022 `categories`, +023 `format`,`round_fields`,`scoring`, +025 `dimension`,`unit_override`) | enrich: `uri,name,icon,kind,input_method,unit,scale,color,fields,engagement,record` (unchanged: never names 025's columns, which would fail `42703` where 025 isn't applied; `dimension`, `unitOverride`, `entryMode`, `sport`, `routes` are read from `record`); savers: `did,handle,created_at` | enrich: `uri=in.(…)`; savers: `source_uri=eq.`, `order=created_at.desc`, `limit=12` | feed, discovery |
| `trackerapp_like_records` | table (014) | `subject,did` / `did` | `subject=in.(…)` / `subject=eq.` | feed |
| `trackerapp_comment_records` | table (013) | `subject,did` / `uri,did,handle,text,created_at,indexed_at` | `visibility=eq.public`, `subject=in.(…)` / `subject=eq.`, `order=indexed_at.asc` | feed |
| `trackerapp_follow_records` | table (014) | `subject_did` / `did` / HEAD count | `did=eq.` / `subject_did=eq.`, `order=indexed_at.desc`, `limit=200`; counts: `did=eq.&subject_did=eq.` | feed |
| `trackerapp_block_records` | table (021) | `did,subject_did` | `or=(did.eq.<viewer>,subject_did.eq.<viewer>)` (now the only form; `localOutgoing` drops the outgoing half after the read) | feed |
| `trackerapp_supporters` | view since 027 (a table in 016) | `did` (the view has `did` and `status` alone; still never `*`) | `status=eq.active`, `did=in.(…)` (it lists only current supporters, `status` always `active`; no reader may expect `inactive`) | feed, supporter |
| `trackerapp_tracker_discovery` | view (014): public, non-archived trackers + `save_count` | `uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record` / `did,name,created_at` | `kind=eq.`, `name=ilike.%t%`, `did=eq.` / `did=in.(…)`, orders below | discovery, feed, friends |
| `trackerapp_levels` | view (017→018→019→022→023→035) | `did,handle,xp,equipped_badge` | `did=eq.` (maybeSingle) / `did=in.(…)` / `order=xp.desc&limit=50` | leveling |
| `trackerapp_notifications` | table (013) | `*` (`id,key,recipient_did,type,actor_did,actor_handle,subject_uri,subject_collection,reason_uri,created_at,indexed_at,record`) | `recipient_did=eq.`, `order=indexed_at.desc`, `limit=50` | notifications |
| `trackerapp_referrals` | view (018): `referrer_did, handle, referrals` | `referrals` / `referrer_did,handle,referrals` | `referrer_did=eq.` (maybeSingle) / `order=referrals.desc&limit=25` | referral |
| `trackerapp_challenge_leaderboard` | MATERIALIZED view (022, rebuilt by `025_units.sql`): `challenge_uri, participant_did, participant_handle, total, days_logged, rank_by, score` | `participant_did,participant_handle,total,days_logged,rank_by`, with `count=exact`; the viewer's own row adds `score` | `challenge_uri=eq.`, `order=score.desc.nullslast,participant_did.asc` (`score.asc` where the least wins), `limit=200`; then, on a longer board without them, `participant_did=eq.&limit=1` and a HEAD count of `score=gt.` (`lt.`) theirs | challenge |
| `trackerapp_challenge_records` | table (010, +012 `visibility`,`allowlist`, +020 `substrate`,`goal`,`template`, +025 `dimension`) | `uri,did,handle,name,start_date,end_date,visibility,record` | upcoming: `visibility=eq.public&start_date=gt.<now>&order=start_date.asc&limit=24`; running: `…&start_date=lte.<now>&end_date=gte.<now>&order=start_date.desc&limit=24` | challenge |
| `trackerapp_challenge_participant_records` | table (010) | HEAD count / `did,created_at` | `challenge_uri=eq.`; `did=in.(…)`, `order=created_at.asc`, `limit=1` | challenge |

Notification `type` values: `challenge_invite | challenge_join | comment | follow | like | referral`.
`rank_by` is `'days_logged'` when the challenge goal type is `streak`, else
`'total'`; SUM-scorable substrates on the board: `number`, `time`, `list`.
Since `025_units.sql` (D-25): one row per (challenge, DID) from the newest
participant record only; a non-array `allowlist` reads as no list; a
participant counts only when its tracker's `dimension` IS NOT DISTINCT FROM
the challenge's (NULL on both sides for free text, time and list), so a
measured board sums base-unit integers of one dimension (metres at scale 3
for a distance) and the app converts them for each reader (07 `figures`);
`score` = `days_logged` or `total` by `rank_by`, which the app doesn't read
(it still ranks by `rank_by` itself). Apply `025_units.sql` before the
consumer (CLAUDE.md "Units"; `docs/SETUP.md`).
The materialized view is stale until refreshed (`REFRESH MATERIALIZED VIEW CONCURRENTLY`).

Backend-only (service role; never from the app): `trackerapp_oauth_sessions`,
`trackerapp_oauth_state`, `trackerapp_frontend_sessions`, `trackerapp_oauth_locks`
+ RPCs `trackerapp_acquire_oauth_lock(p_key, p_holder, p_ttl_seconds) → bool`,
`trackerapp_release_oauth_lock(p_key, p_holder)`, `trackerapp_reports`,
`trackerapp_push_subscriptions`, `trackerapp_push_schedules`, supporter writes,
and (#166, `025_oauth_scopes.sql`) `trackerapp_oauth_collections`,
`trackerapp_oauth_wanted` (§2.4.14). `026_routes.sql` also re-creates the
view `trackerapp_feed_entries` where a project has it; `033_feed_view.sql`
makes it everywhere, and the feeds read it since web D-38.

### 2.7 Public hosts (no auth)

| Call | URL | Answer | Failure |
|---|---|---|---|
| typeahead | `https://typeahead.waow.tech/xrpc/app.bsky.actor.searchActorsTypeahead?q=<q>&limit=<n>` (2 s), then the same on `${appView}` (§2.8.5) | `{ actors: [profileViewBasic] }` | the next host, then `[]` |
| profiles | `${appView}/xrpc/app.bsky.actor.getProfiles?actors=<enc>&actors=<enc>…` (≤ 25 per call; repeated param, `encodeURIComponent`) | `{ profiles: [profileViewDetailed] }` | that chunk skipped |
| follows | `${appView}/xrpc/app.bsky.graph.getFollows?actor=<did>&limit=<≤100>[&cursor=]` | `{ subject, follows: [profileView], cursor? }` | stop, keep what came |
| profile (handle) | `${appView}/xrpc/app.bsky.actor.getProfile?actor=<did>` | `{ handle, … }` | null (cached) |
| resolve handle | `${appView}/xrpc/com.atproto.identity.resolveHandle?handle=<h>` | `{ did }` | throws (400 for unknown) |
| PLC doc | `${plc}/<encodeURIComponent(did)>[/<subPath>]` | DID doc | throws `PLC directory lookup failed: HTTP <s>` |
| did:web doc | `https://<did minus 'did:web:'>/.well-known/did.json` | DID doc | throws `did:web document fetch failed: HTTP <s>` |
| record | `${pds}/xrpc/com.atproto.repo.getRecord?repo=&collection=&rkey=` (`encodeURIComponent` each) | `{ uri, cid, value }` | throws `{ status }` (`getRecord <s> for <did>/<c>/<rkey>`) |
| records page | `${pds}/xrpc/com.atproto.repo.listRecords?repo=&collection=&limit=[&cursor=]` (URLSearchParams) | `{ records, cursor? }` | throws `{ status }` (`listRecords <s> for <did>/<c>`) |
| blob (images.js) | `${pds}/xrpc/com.atproto.sync.getBlob?did=<enc>&cid=<enc>` | bytes | display fallback |
| OG card (postService) | `ogImageUrl` = `${webAppOrigin}/api/og?…` | PNG | no thumb |
| Bookhive search (P10; `catalogService`, 14 §3.7) | `${bookhive}/xrpc/buzz.bookhive.searchBooks?q=<q>&limit=<n>` (URLSearchParams; `q` trimmed, under 2 characters nothing is sent and the answer is `[]`) | `{ books: [...] }` (14 §3.7 reads each) | throws `Search failed (<s>)` with `status` |
| Wikidata SPARQL (P10; `catalogService`, 14 §3.7) | `${wikidataSparql}?query=<the film query>&format=json` (URLSearchParams; header `Accept: application/sparql-results+json`; under 2 characters as above) | `{ results: { bindings: [...] } }` (14 §3.7 reads each) | throws `Search failed (<s>)` with `status` |
| a book's cover (P10; `libraryService.uploadCover`, 14 §3.8) | the catalogue's cover URL as given, `https://` only (anything else: nothing sent) | bytes, kept only as `image/png` or `image/jpeg` of at most 950 000 bytes, then uploaded through `/oauth/upload-blob` (§2.4.6) | null (a failed fetch, another type, too big, a failed upload): the save goes on without a cover |

`appView` = `getAppViewUrl()` (default `https://public.api.bsky.app`, user
override). `plc` = `getPlcDirectoryUrl()` (default `https://plc.directory`).
Never hardcode either at a call site (CLAUDE.md "Identity"). P10's two
search hosts are build settings, not user settings: `bookhive` =
`catalogService.BOOKHIVE_URL`, `String(VITE_BOOKHIVE_URL ||
'https://bookhive.buzz')` with trailing `/`s stripped; `wikidataSparql` =
`WIKIDATA_SPARQL_URL`, `String(VITE_WIKIDATA_SPARQL_URL ||
'https://query.wikidata.org/sparql')` as given. iOS: `AppConfig.bookhiveURL`
and `wikidataSparqlURL` (§3.2). How each answer is read into a book or a
film, and the query itself, are 14's (§3.7, §3.8); the Books and Films
records themselves are read and written through the BFF agent
(`/oauth/proxy`, §1.1's agent), as every repo call is.

did:web note: the JS takes everything after `did:web:` as the host with no
`%3A` decoding and no path segments; atproto only allows hostname did:web, so
this is correct for every valid atproto DID. Port as is.

`extractPdsEndpoint` matches `id === '#atproto_pds'` (relative id) or
`type === 'AtprotoPersonalDataServer'`; a full-form id
(`did:plc:x#atproto_pds`) is matched through its type. Port as is. The
endpoint string is used verbatim (no trailing-slash trim) and concatenated
with `/xrpc/...`.

### 2.8 Per-service rules

#### 2.8.1 `trackerService`

`TRACKER_COLLECTIONS` verbatim (the only place NSIDs are built; `NS = 'app.ethogram'`):

```
number: app.ethogram.number        time: app.ethogram.time
list: app.ethogram.list            dataset: app.ethogram.dataset
game: app.ethogram.game            project: app.ethogram.project
entry: app.ethogram.entry          entryPart: app.ethogram.entryPart
folder: app.ethogram.folder        folderPart: app.ethogram.folderPart
challenge: app.ethogram.challenge  challengeParticipant: app.ethogram.challengeParticipant
comment: app.ethogram.comment      follow: app.ethogram.follow
like: app.ethogram.like            block: app.ethogram.block
dashboard: app.ethogram.dashboard  dashboardWidget: app.ethogram.dashboard.widget
preferences: app.ethogram.preferences  progress: app.ethogram.progress
referral: app.ethogram.referral    profile: app.ethogram.profile
timer: app.ethogram.timer          checkins: app.ethogram.checkins
checkin: app.ethogram.checkin
```

(`checkins` is the setup singleton, rkey `self`; `checkin` is one record per
occurrence. They differ by one letter: always use the keys.) `entryPart` and
`folderPart` (P8.3, P8.4; in the JS object right after `entry` and `folder`)
are the private parts of a public form row and of an area, only ever written
into the owner's personal space with the SAME rkey as their entry or folder,
which never names them (08 `fieldPrivacy`, `areas`). The Swift registry is
01's `TrackerCollection` (`Model/Collections.swift`, 00 §5), which carries
both cases.

- `todayLocalDate(d)`: the device's LOCAL year/month/day of `d`, zero-padded
  (`2026-03-07`). Never UTC.
- Every paged loader: `listRecords({ repo: did, collection, limit: 100, cursor })`,
  first call without `cursor`, loop while the answer has a `cursor`. `rkey` =
  last `/` segment of `r.uri`. Shape `{ uri, cid, rkey, value }` (+ `substrate`
  for trackers). One failed page throws out of the whole loader.
- The two long lists, entries and occurrences, are cut for `listInRanges`
  (§3.5a): `OwnReadCuts.entries(now:)`, the JS's `entryCuts` (`v r n j f b 5` for
  the numbers' hashed days, a TID at 60, 180, 365 and 730 days ago for the rest),
  and `OwnReadCuts.occurrences(setup:now:)`, its `occurrenceCuts` (the first four
  check-ins of the setup, each at tomorrow and at 180, 365 and 730 days ago in
  UTC). Everything else is read a page at a time.
- `loadAllTrackers`: six substrate loads in parallel; a rejected one becomes
  `onError(substrate, error)`'s answer (the store passes "what I already hold
  for that substrate") or `[]`; flattened in `TRACKER_SUBSTRATES` order, then
  stable-sorted newest first by `String(updatedAt || createdAt || '')`
  descending (missing dates last).
- `byNewest` (folders, challenges, participations, follows, likes, blocks,
  dashboards, widgets): the same key, descending.
- `byOccurrence(a, b)`: ascending by `value.date`, then `value.startedAt`,
  then `rkey`, each `String(x || '')`.
- `byEntryTime(a, b)`: ascending by `value.date`, then `value.createdAt`.
- Singletons: `getRecord({ repo, collection, rkey: 'self' })` →
  `{ uri, cid: cid || null, rkey: 'self', value: value || {} }`; not found
  (§2.3 rule) → `null`; any other error THROWS (the store keeps what it had,
  so a failed read never rebuilds a merge-written singleton from `{}`).
- `loadBskyProfileRecord`: a singleton read of `app.bsky.actor.profile/self` →
  its value; `null` when the host has none; any other error THROWS, so an
  import never reads a host in trouble as "nothing to import".
- `createTracker` record: `{ $type: collection, visibility: 'unlisted', ...fields, createdAt: now, updatedAt: now }`
  (fields override `visibility`; createdAt/updatedAt always win). Unknown
  substrate throws `Unknown tracker substrate: ${s}`. Result uri =
  `res.data.uri || buildAtUri(...)`, cid `|| null`. (Swift: one `now` for both
  timestamps; JS may differ by 1 ms.)
- `updateTracker`: getRecord, `{ ...existing, ...fields, $type, updatedAt: now }`, putRecord.
- `logNumber` record key order: `$type, tracker, trackerKind:'number', date, value, visibility, createdAt` (+ `note` only when truthy);
  rkey `deterministicEntryRkey(trackerUri, date)`.
- `appendEntry`: `trackerKind = substrate`; `value: 1` ONLY for `list`;
  dataset carries NO `value` key; `title`, `note`, `choice` only when truthy;
  `fields` / `images` only when non-empty arrays; TID rkey.
- `loadEntries` filters `r.value?.tracker === trackerUri` client-side.
  `loadEntriesByTracker` skips entries with no `tracker`.
- `deleteEntryForDate` recomputes the deterministic rkey.
- `stripLinkedDone`: for each milestone with a truthy `trackerUri`, remove
  `done` and `doneAt`; others untouched; non-array input returned as is.
- `mutateProject`: ONE module-global promise chain for all projects (a failed
  run does not break the chain). Impl: `ns = space ? space.* : repo.*`;
  `where = space ? { space, repo, collection, rkey } : { repo, collection, rkey }`;
  read, `next = mutator({ ...value }) || value`, strip linked done when
  `milestones` is an array, `$type`, `updatedAt = now`, putRecord. uri =
  `buildSpaceRecordUri(space, did, collection, rkey)` in a space, else
  `res.data.uri || buildAtUri`. Result includes `space` only in a space.
- `toggleMilestone`: only the row with `m.id === milestoneId`; linked rows
  untouched; manual rows `{ ...m, done: !m.done, doneAt: !m.done ? now : undefined }`
  (the `undefined` key disappears in JSON: Swift removes the key).
- `projectPercent`: no milestones → `0`. `weight = m.weight || 1` (a weight of
  `0` counts as 1). Done: linked → `resolveDone(m) === true` (absent resolver
  → false; `null` = indeterminate: in the denominator, never the numerator);
  manual → `!!m.done`. Returns `done / total` (a FRACTION, 0…1).

#### 2.8.2 `spaceService`

- `probeSupport`: in Swift, after `client.settled(as:)`; a launch whose session turned out to
  be over gets `{ supported: false, error: .sessionEnded }`, no request and nothing cached.
  No agent or `capabilities.spaces !== true` →
  `{ supported: false, reason: 'backend' }` (no request). Unless `force`, this
  account's cached answer: memory, else stored `{ v: true }` (forever) or
  `{ v: false, at }` younger than 24 h → `{ supported: cached, reason: cached ? null : 'pds' }`.
  The in-memory value, once set (by a read of the stored probe or a probe),
  has NO expiry for the process lifetime; only `resetSupportCache(did)` or
  `force` clears or bypasses it. Both answers are stored as `{ v, at: Date.now() }`,
  unless one was forgotten while the probe was out: it would outlive its
  account here.
  Else `space.listSpaces({ limit: 1, spaceType: <group> })`: ok → cache true; `doesntKnowSpaces`
  → cache false, `reason: 'pds'`; any other error (offline, 5xx, a bare 404, session) →
  `{ supported: false, reason: null, error }` and NOTHING cached.
- `listSpaces(agent, { type, authority })`: paged `{ limit: 100, cursor,
  spaceType?: type, spaceDid?: authority }` → each row's `space`, one without
  it left out. A host answers only a listing the sign-in's grants cover whole
  (§2.4.5), so the app never asks for every type at once: an account's spaces
  are two listings, `{ personal, authority: did }` and `{ group }`, and one
  that fails fails both, or its spaces would look gone. In Swift the type is
  `SpaceType` and required, and the two are `ownSpaces(did:)`.
- `createSpace` body: `{ spaceType, skey?, policy: policy || POLICY.member() }` → `data.space || null`.
- `updateSpace` body: `{ space, policy }`, the policy whole: one of another
  `$type` drops what the old one kept, its member list included.
- `ensurePersonalSpace(agent, did)`: `uri = at:space/${did}/app.ethogram.personal/self`;
  try create (skey `self`, `POLICY.personal()`); return `created || uri`; error
  code `SpaceAlreadyExists` → `uri`; other errors throw. It has no member
  list: its authority is its only reader.
- A group's steps (`createGroupSpace` until 25 December 2026, one call then; `createGroupSteps` now, 02 §2.23): skey = TID; `uri = created || buildSpaceUri(did, group, skey)`;
  members = `[did, ...members not equal to did and truthy]`, each `putMember`
  SEQUENTIALLY (an error aborts); descriptor only when `name`.
- `writeSpaceDescriptor` record:
  `{ $type: folder, name: String(name || '').slice(0, 200), description?: String(description).slice(0, 3000), members: [], visibility: 'unlisted', createdAt: now, updatedAt: now }`
  via `space.putRecord({ space, repo: did, collection: folder, rkey, record })`.
- `loadSpaceLabel`: `readSpace(space, [challenge, folder])`; first folder
  record with a truthy `value.name` wins; else first challenge with a name;
  else `null`. Swift throws in place of the last two when the answer is
  `partial`: the host that didn't answer may be the one with the name.
- `listMembers`: paged `{ space, limit: 100, cursor }` → `{ did, read: !!read, write: !!write }`;
  for the space's authority only.
- `putMembers(agent, space, members)`: those with a `did`, `{ did, read: read
  !== false, write: write !== false }`, in one `{ space, members }`; none → no
  request. `putMember` is one of them. `removeMember` sends `{ space, dids: [did] }`.
- `readPublishedMembers(oauthClient, space)`: a member who isn't the authority
  reads the list the host writes into the authority's repo there
  (`publishMembers`): `readSpace(space, ['com.atproto.memberspace.member'],
  { dids: [authority] })`, the rows of the authority's own whose rkey starts
  `did:`, as `{ did: rkey, read: read !== false, write: write !== false }`. An
  address that isn't a space's → null. Swift also answers nil when no such row
  came back (the group publishes none): whoever reads it is in it, so an empty
  one is never a list. It throws when the answer is `partial`, since the
  authority's host didn't answer. The web gives `[]` for both.
- `readAcrossMembers`: the other members' values go through `foreign` (C-240);
  the reader's own come whole.
- `listSpaceRecords`: paged `{ space, repo: did, collection, limit: 100, cursor }`;
  each `{ uri: \`${space}/${did}/${r.collection || collection}/${r.rkey}\`, cid, rkey, did, space, collection: r.collection || collection, value: r.value ?? null }`.
- `loadSpaceTrackers`: per substrate, shape `{ substrate, uri, cid, rkey, space, value }`;
  NOT sorted (unlike the public loader); a failed substrate → `onError(substrate, e)` or `[]`.
- `loadSpaceEntriesByTracker`: group by `value.tracker`, each `byEntryTime`.
- `loadSpaceBundle`: never throws; `failed` = NSIDs whose read failed
  (de-duplicated, in the order the reads failed); a failed tracker substrate
  adds that substrate's NSID. All its reads run in parallel: the six
  substrates, `entry`, `folder`, `challenge`, `challengeParticipant` and,
  since P8.3/P8.4, `entryPart` and `folderPart` as `parts` and `folderParts`
  (rows `{ uri, cid, rkey, space, value }`, the `loadOwnSpaceCollection`
  shape, page order). Those two are read only when the space's type declares
  them (`spaceAcceptsCollection(parseSpaceUri(space)?.type, …)`: the personal
  type only, `constants/spaces.js#SPACE_COLLECTIONS`); a group space, or a
  URI that doesn't parse, makes no request for them and answers `[]` for
  both, never naming them in `failed`. A failed part read answers `[]` and
  names its NSID in `failed`, so the store keeps the parts it already holds
  rather than read the gap as "no private values" (02; 08 `fieldPrivacy`,
  `areas`). The bundle type is 02's `SpaceBundle`, which gains `parts` and
  `folderParts`, both `[RepoRecord]` like `folders` (C-131). Computed: §5.6.
- `loadSpaceChallengeField(oauthClient, space, substrate)`: reads
  `[challengeParticipant, entry, trackerCollection?]` (the tracker collection
  only for a known substrate); participants / trackers by `collection`;
  entries grouped by `value.tracker` and `byEntryTime`; `partial: !!out.partial`,
  `members: out.members || []`.

#### 2.8.3 `connectionService`

- `listForeignRecords`: empty collection → `{ records: [], capped: false }`;
  pages of 100 while a cursor exists and `pages < maxPages` (40, ≈ 4000
  records); `records` are the raw `value`s; `capped = !!cursor` after the loop.
- `listRepoCollections`: `describeRepo({ repo: did })` → `collections || []`; error → `null`.
- `previewConnection(agent, did, connection, scale)`: no `connection.collection`
  → `{ records: 0, entries: [], capped: false }`; else read (capped) and
  `deriveEntries(records, connection, scale)`; `records` is the COUNT.
- `fetchSampleFields`: no `collection` → `{ sample: null, fields: [] }`
  without a request (no `count`). Else one page of 100; union of
  `flattenPaths(rec)` per path keeping the first non-empty `preview` (a later
  record replaces an entry only when the stored preview is falsy and the new
  one truthy; Map insertion order is irrelevant because of the sort); sorted
  by `path` with `localeCompare`, which is NOT ordinal even for ASCII
  dot-paths (case-insensitive primary level: `subjectid` < `subjectURI`;
  `track_id` < `track.id`): sort with `a.path.compare(b.path, locale: Locale(identifier: "en")) == .orderedAscending`
  (§2.1.9); `{ sample: records[0] || null, fields, count: records.length }`.

#### 2.8.4 `postService`

- `createBskyPost`: `!agent || !did` throws `'not signed in'`;
  `text = String(text || '').trim()`; empty throws `'empty post'`; rkey = the
  one given, else a TID (auto-share keeps one to try again with, 02 §2.12);
  record `{ $type: 'app.bsky.feed.post', text, createdAt: now ISO, langs: langs?.length ? langs : ['en'] }`
  + `facets` when non-empty + `embed` when truthy; `repo.putRecord` (NOT
  createRecord and NOT the outbox: a retry with the same rkey overwrites
  instead of double-posting). Returns `{ uri: data.uri || at://did/app.bsky.feed.post/rkey, cid: data.cid || null, rkey }`.
- `sendComposedPost`: `clean = mentions with did AND handle`;
  `reserve = clean.length ? 2 + Σ(handle.length + 2) : 0` (UTF-16 lengths;
  handles are ASCII); `body = clampPostText(String(message || '').trim(), Math.max(60, 300 - reserve))`.
  Segments: with mentions `[{ text: body ? body + '\n\n' : '' }, '@h1' (mention), ' ', '@h2' (mention), …]`;
  without `[{ text: body }]`. `buildRichText(segments)` → `{ text, facets }`
  with UTF-8 BYTE offsets (empty segments are skipped). Thumb: only when
  `ogImageUrl && embed?.external && !embed.external.thumb`:
  `race(uploadImageFromUrl, 5000 ms → null)`; a thumb → `embed.external.thumb`.
- `uploadImageFromUrl`: GET; `!ok` → null; content-type default `image/png`,
  must match `/^image\//`; bytes `0` or `> 976 * 1024` → null;
  `agent.uploadBlob(bytes, { encoding: type })` → `data.blob`; any error → null.
  On iOS the OG URL is built from the configured web-app origin (`AppConfig.webAppURL`;
  there is no `window.location.origin`).

#### 2.8.5 `bskyService`

- `searchActorsTypeahead(query, limit, { onError })`: `q = (query || '').trim()`,
  empty → `[]` without a request and without `onError`. The hosts of
  `appViewService.js#peopleSearchHosts` in turn: `https://typeahead.waow.tech`
  (an index of every Atmosphere account), then the AppView; an AppView chosen
  on the device is the only one. Somebody found → them, and nobody else is
  asked; nobody → the next host. A host with another behind it has 2 s, and
  one that failed (`!ok`, a throw, too late) is left out for 60 s, in memory;
  the last is asked with no limit and never left out. `onError` hears the last
  failure (`new Error('HTTP <status>')` or the throw) only when no host
  answered, then `[]`. On iOS a search whose task was cancelled stops there
  and leaves nobody out. Actors mapped to `{ did, handle, displayName: displayName || '', avatar: avatar || '' }`.
  (`hooks/useActorSearch.js` passes `onError` so a picker can tell "nobody
  matches" from "the search didn't answer".)
- `getProfiles`: unique truthy DIDs (first-occurrence order); chunks of 25,
  awaited ONE AFTER ANOTHER; a `!ok` or thrown chunk is skipped; Map in
  response order: `{ did, handle, displayName || '', avatar || '', description || '' }`.

#### 2.8.6 `friendsService`

- `loadBskyFollows(did, { max = 200 })`: no did → `{ follows: [], answered: false }`.
  Loop while `out.length < max`: `getFollows` with `limit = min(100, max - out.length)`
  and the cursor (omitted when undefined); `!ok` → stop; parsed → `answered = true`;
  push follows that have a `did` as `{ did, handle || '', displayName || '', avatar || '' }`;
  stop when no cursor or an empty page. A throw keeps what came.
- `loadPublicTrackerNames(dids)`: unique strings starting `did:`; no AppView
  or none → `{ byDid: empty, answered: false }`. Chunks of 50 (sequential):
  discovery view `select=did,name,created_at`, `did=in.(chunk)`,
  `order=created_at.asc`, `limit = chunk.length * 8`; an error or non-array
  skips the chunk; any answered chunk → `answered = true`; rows without
  `did` or `name` skipped; `{ name: String(name), createdAt: created_at || null }`
  appended per DID in row order.

#### 2.8.7 `feedService`

- **A failed read is never read as none** (since #158). Every read here that
  takes `onError` still returns its empty value on an error answer or a
  throw, and calls `onError(error)` once first, so the screen can say it
  didn't load (13 owns the words) instead of "nobody" or "nothing yet". A
  block read that failed fails the read built on it (it cannot say whom to
  leave out): blocks fail closed.
- `loadBlockEdges(viewer, { onError })`: `{ outgoing: Set, incoming: Set }`,
  both empty with no AppView or viewer (no request). One query,
  `select=did,subject_did&or=(did.eq.<viewer>,subject_did.eq.<viewer>)`.
  Each row: `did === viewer && subject_did` → `outgoing.add(subject_did)`
  (you blocked them); else `subject_did === viewer && did` →
  `incoming.add(did)` (they blocked you). Error answer or throw →
  `onError(e)`, both sets empty. Also read directly by
  `hooks/useChallengeBlocks.js` (once per session per account, a failure
  not kept).
- `loadBlockExclusion(viewer, extra, { localOutgoing = false, onError })`:
  start from the truthy `extra`; no AppView or viewer → that set, no request.
  Else `loadBlockEdges(viewer, { onError })`; add `outgoing` ONLY when not
  `localOutgoing`; add `incoming`. A failed read → `onError` and just the
  `extra` set. The `localOutgoing: true` form no longer narrows the query to
  `subject_did=eq.<viewer>`: it reads both halves and drops the outgoing one.
- **Which `localOutgoing` the callers pass** (`hooks/useOwnRecords.js#ownBlockRead`):
  `blockedDids` = the store's own blocks, and `localOutgoing` = "the store's
  own records are known" (`ownRecordsState(store, online) === 'known'`, owner
  05). Once known, the store is authoritative for your blocks (an AppView row
  can be stale after an Unblock); until then (a failed first load holds
  none) the AppView's rows of who you blocked count too, so a failed first
  load never brings back someone you blocked. Every feed, engagement and
  notification read passes it (it used to be a hard-coded `true`; the
  services now default to `false`); the challenge surfaces and a profile's
  "blocked you" check apply the same rule over `loadBlockEdges` in
  `hooks/useChallengeBlocks.js` (`useChallengeBlocks`, `useBlockedBy`).
- `loadRelationship(viewer, owner)`: `{ null, null }` when no AppView, a DID
  missing, or `viewer === owner`. Two HEAD counts in parallel
  (`did=viewer&subject_did=owner`, `did=owner&subject_did=viewer`):
  `(count || 0) > 0` each. NOTE: an error ANSWER has `count: null` → reads
  `false`, not unknown; only a thrown request returns the nulls.
- `excludeAuthors`: only when the set is non-empty:
  `did=not.in.(<dids joined by ','>)` (no quoting).
- `loadGlobalFeed`: no AppView → `[]`. Exclusion first
  (`loadBlockExclusion(viewer, blockedDids, { localOutgoing, onError })`); a
  failed block read → `onError(thatError)`, `[]`, and NO entry query. Query
  `select=*`, `visibility=eq.public`, `or=(backfill.is.null,backfill.eq.false)`,
  `order=indexed_at.desc`, `limit`, exclusion, `indexed_at=lt.<before>` when
  `before`. Error → `onError?.(error)`, `[]`. Throw → `onError?.(e)`, `[]`.
- `loadFollowingFeed`: no AppView → `{ items: [], followingCount: followees.filter(Boolean).length }`
  (not de-duplicated; null followees → 0). Exclusion first, as global; a
  failed block read → `onError`, `{ items: [], followingCount: followees.filter(Boolean).length }`
  (the same not-de-duplicated count). Targets = unique truthy `followees`
  when non-empty, else `loadFollowingDids(did)` (called WITHOUT `onError`: a
  failed followee read reads as following nobody, `{ items: [], followingCount: 0 }`,
  with no `onError`; keep it); minus the exclusion set.
  None → `{ items: [], followingCount: 0 }`. Query as global but `did=in.(targets)`
  (no exclusion clause). Error → `onError`, `{ items: [], followingCount: targets.length }`.
  Throw → `onError`, `{ items: [], followingCount: 0 }`.
- `loadUserFeed({ did, viewerDid, blockedDids, localOutgoing, limit, before, onError })`:
  no AppView or did → `[]`, no `onError`. Exclusion first; a failed block
  read → `onError`, `[]`; the profile on either side of a block → `[]` (no
  `onError`: that is an answer); `did=eq.<did>` + the global filters; error
  or throw → `onError`, `[]`. Signed out (`viewerDid` null) the exclusion is
  just `blockedDids` with no block query.
- `loadSupporterSet`: unique truthy; none or no AppView → empty Set;
  `select=did&status=eq.active&did=in.(…)`; failure → empty Set.
- `enrichEntries(entries, viewer, exclude)`: drop rows by excluded `did`;
  none → `[]`. In parallel: trackers (`uri=in.` the unique truthy `tracker_uri`s,
  skipped when none), likes (`select=subject,did&subject=in.(entry uris)`),
  public comments (`select=subject,did&visibility=eq.public&subject=in.(…)`),
  `getProfiles(actorDids)`, `loadLevels(actorDids)`, `loadSupporterSet(actorDids)`.
  `primeUserLevels(levels)` (a module-wide DID→level cache other chips read).
  Likes/comments by an excluded DID are not counted; `likedByMe` when the
  liker is the viewer. Item (keys exact; `t` = tracker row or `{}`, `tr = t.record || {}`,
  `p` = profile or `{}`, `lvl` = level or null):

  ```
  id: e.uri, uri: e.uri, actorDid: e.did,
  actorHandle: p.handle || e.handle || null,
  actorName: p.displayName || p.handle || e.handle || null,
  actorAvatar: p.avatar || '',
  actorXp: lvl ? lvl.xp : null, actorFlair: lvl ? lvl.equippedBadge : '',
  actorSupporter: supporters.has(e.did),
  trackerUri: e.tracker_uri, engagement: t.engagement || null,
  substrate: e.tracker_kind || t.kind || 'number', inputMethod: t.input_method || null,
  fieldSchema: t.fields || null,
  fields: broadcastItemFields(t.fields || tr.fields, e.fields || e.record?.fields) || null,
  name: t.name || 'a tracker', icon: t.icon || '', color: t.color || tr.color || '',
  unit: t.unit || tr.unit || '', scale: t.scale || tr.scale || 0,
  ...(tr.dimension && !tr.connection ? { dimension: tr.dimension } : {}),
  ...(tr.unitOverride && !tr.connection ? { unitOverride: tr.unitOverride } : {}),
  ...(tr.entryMode === 'workout' ? { entryMode: 'workout', ...(tr.sport ? { sport: tr.sport } : {}) } : {}),
  goal: tr.goal || null, rating: tr.rating || null,
  date: e.entry_date, value: e.value, title: e.title || '', note: e.note || '', choice: e.choice || '',
  startedAt: e.started_at || e.record?.startedAt || null, endedAt: e.ended_at || e.record?.endedAt || null,
  images: e.record?.images || [], createdAt: e.created_at || e.indexed_at, indexedAt: e.indexed_at,
  likeCount: likeCount[e.uri] || 0, likedByMe: !!likedByMe[e.uri], commentCount: commentCount[e.uri] || 0,
  ...(t.uri && e.record?.route && broadcastRoute({ uri: t.uri, value: tr }, { value: e.record }) ? { route: <its polyline> } : {})
  ```
  Order = the query's order (newest `indexed_at` first); the three spread
  keys sit after `scale` and `route` comes last (they are absent, not null,
  when they don't apply). `||` is JS truthiness: `0`, `''`, `false`, `null`
  all fall through (so a stored `scale: 0` falls to `tr.scale`). Since Phase 8:
  - `fields` (P8.3): 06 `feedItem.broadcastItemFields(schema, fields)` over
    08 `fieldPrivacy.broadcastFields`: the row's values less every column the
    schema (`t.fields`, else the record's `fields`) marks `unlisted` or
    `private`; a key the schema doesn't know is kept; a non-array passes
    through. A missing tracker row (no schema) keeps every value: the
    AppView only ever holds public entries, so a private value can't be
    there, but an off-your-profile one can.
  - `dimension`, `unitOverride` (P8.1, D-24): from the tracker RECORD, never
    a column (`025_units.sql` adds `dimension`/`unit_override`, but a select
    naming them fails `42703` until it is applied, which would cost every
    card its tracker's name and colour); dropped for a connected tracker
    (`tr.connection`), which never measures. A form's columns carry their
    own dimensions in `fieldSchema`/the record, not here.
  - `entryMode`, `sport` (P8.5, D-28): only for a workout
    (`entryMode === 'workout'`; `sport` only when set), so its card reads in
    its sport's words (06, 09 `workout.rowFigure`).
  - `route` (P8.6, D-28): the PUBLIC polyline, from the entry's whole record
    (never the `route` column, and never a part, which no AppView row can
    hold), only when 08 `fieldPrivacy.broadcastRoute` passes: the tracker's
    routes are Public in effect (08 `fieldPrivacy.routeVisibility`: null for
    a tracker whose `t.uri` is in a space or whose record says
    `visibility: 'space'`, both read as private by
    `fieldPrivacy.trackerVisibility`, else 09 `workout.routesOf`, which
    is null for anything but a workout) and the route is a trimmed public route (09
    `route.isPublicRoute`: `trimmed >= 500`). A route kept after routes went
    private or off, an untrimmed one, one on a form that is not a workout,
    or a row whose tracker row is missing → no `route` key.
- Pagination: the next page passes the last item's `indexedAt` as `before`.
- The profile reads below take `{ onError }`; no AppView or no did → their
  empty value with no request and no `onError`
  (`hooks/useUserProfile.js` and `hooks/useYouFollows.js` pass it, per part).
- `loadFollowingDids(did, { onError })`: `select=subject_did&did=eq.` → unique truthy; error/throw → `onError`, `[]`.
- `loadFollowerDids(did, limit, { onError })`: `select=did&subject_did=eq.&order=indexed_at.desc&limit=200` → unique truthy; error/throw → `onError`, `[]`.
- `loadPublicTrackers(did, limit, { onError })`: discovery view, `did=eq.`, `order=created_at.desc`, `limit=30`; error/throw → `onError`, `[]`.
- `loadFollowCounts(did, { onError })`: two HEAD counts in parallel;
  `{ followers: count || 0, following: count || 0 }` always; when either
  answer carries an error, `onError(followers.error || following.error)`
  once (the other count is still returned); a throw → `onError`, zeros.
- `loadEngagement(subject, viewer, blocked, { localOutgoing = false, onError })`:
  no AppView/subject → `{ likeCount: 0, likedByMe: false, comments: [] }`, no
  `onError`. Exclusion and the two reads in parallel: likes
  `select=did&subject=eq.`; comments
  `select=uri,did,handle,text,created_at,indexed_at&visibility=eq.public&subject=eq.&order=indexed_at.asc`.
  Any of the three failing → `onError` once with the block read's error,
  else the likes', else the comments', and the zero answer, so a
  thread says it couldn't load rather than that nobody answered. Else
  excluded DIDs dropped from both; `comments: [{ uri, did, handle, text, createdAt: created_at || indexed_at }]`.
  A throw → `onError`, the zero answer.

#### 2.8.8 `challengeService`

Every call returns, never throws. `answered` = the AppView replied; `failed` = it errored.

- `loadChallengeStandings(uri, { viewerDid, least = false, limit = 200 })`: dark →
  `{ rows: [], of: 0, place: null, answered: false, failed: false }`; error or
  non-array → the same with `failed: true`; else the raw rows
  `{ participant_did, participant_handle, total, days_logged, rank_by }`
  (scaled ints for number; seconds for time), the first `limit` by the view's
  `score`, best first (`least`: the lowest), ties by DID, so a board longer than
  one read never loses its leaders. `of` is how many the whole board ranks (the
  larger of the count and the rows read). When `of` is more than was read and
  `viewerDid` isn't among them, their own row is read, then how many stand
  before it: the row goes last and `place` is that count plus one (ties share
  one). Either of those two reads failing leaves the row off and `place` null;
  the top still stands. The caller ranks by `rank_by` (06, `Groups.rankPage`).
- `countChallengePeople(uri)`: dark → `{ count: null, answered: false, failed: false }`
  (no request). HEAD count on participants (`select=challenge_uri`,
  `Prefer: count=exact`, `challenge_uri=eq.<uri>`); `n = Number(res.count)`;
  `res.error` or not finite → `{ count: null, answered: false, failed: true }`;
  else `{ count: Math.max(0, Math.trunc(n)), answered: true, failed: false }`.
  NOTE `Number(null) === 0`: a successful answer WITHOUT a parsable
  `Content-Range` (count null, no error) reads `{ count: 0, answered: true }`,
  not a failure. Swift: `res.error != nil → failed; else count ?? 0`.
- `loadOpenChallenges({ exclude = [], blocked = null, viewerDid = null, limit = 6, page = 24, now = new Date() })`:
  no AppView → `{ items: [], answered: false, failed: false }`.
  `nowIso = new Date(now).toISOString()`. `open(rows)` keeps a row when it has
  a `uri`, is not in `exclude`, its `did` is not in `blocked`, its
  `record.substrate ∈ CHALLENGE_SUBSTRATES` (`['number','time','list','dataset','project']`:
  game is excluded), and its `record.allowlist` (when a non-empty array)
  includes `viewerDid`. Upcoming query error → `{ items: [], answered: false, failed: true }`.
  `picked = open(upcoming).slice(0, limit)`; when short, the running query
  (its error is ignored) fills, skipping URIs already picked, then
  `.slice(0, limit)`. Then one participant count per pick in parallel
  (`count || 0`). Items `{ uri, did, handle: handle || '', value: record || { name }, joined }`.
  A challenge with a null `start_date` is never listed; one with a null
  `end_date` is never "running".
- `firstFollowedIn(uri, dids)`: unique strings starting `did:`, first 100
  (`MAX_IN_LIST`); dark or none → `null`;
  `select=did,created_at&challenge_uri=eq.&did=in.(list)&order=created_at.asc&limit=1`
  → `data[0].did || null`; any failure → `null`.
- A space challenge URI (`isSpaceUri`) is always dark here (its board comes
  from `readSpace`).

#### 2.8.9 `discoveryService`

- `loadDiscoverTrackers`: no AppView → `{ configured: false, items: [] }`.
  `kind` filter unless `'all'`/falsy; `search.trim()` non-empty →
  `name=ilike.%<term>%`; sort `'recent'` → `order=created_at.desc`, else
  `order=save_count.desc,created_at.desc`; `limit`. Error → THROW the
  PostgREST error. `{ configured: true, items: data || [] }`.
- `loadTrackerSavers(uri, limit = 12)`: `[]` without AppView/uri; error → THROW.

#### 2.8.10 `levelingService`

- `toLevel(row)`: `null` for no row; `{ did, handle: handle || null, xp: Number(xp) || 0, equippedBadge: equipped_badge || '' }`.
- `loadLevel(did, { onError })`: `did=eq.` maybeSingle; error/throw →
  `onError`, `null`; no row → `null` with no `onError` ("no level yet" is an
  answer). `hooks/useUserLevel.js` passes `onError`; `useLeveling` and
  `useReferralStats` do not.
- `loadLevels(dids)`: unique truthy; `did=in.(…)`; Map by `row.did`; failure → empty Map (no `onError`).
- `loadLeaderboard({ limit = 50, onError })`: `order=xp.desc&limit`; mapped,
  filtered `xp > 0`; error/throw → `onError`, `[]`, so the leaderboard can
  tell "couldn't load" from "not running yet". (The comment promises a DID
  tiebreak; the query has none. Keep the query.)
- XP weights live in the SQL view (parity with `utils/leveling.js#XP`):
  manual entries ×12, auto ×3, active days ×4, manual milestones ×30,
  trackers ×20, folders ×8, challenges created ×50, joined ×30, follows ×6,
  likes ×2, referrals ×100; time/list/dataset/game entries collapse per
  `(tracker, date)`; `backfill = true` never scores.

#### 2.8.11 `notificationService`

`loadNotificationsResult(did, limit = 50, blocked = [], { localOutgoing })`:
no AppView/did → `{ ok: false, items: [] }`. In parallel the query
(`select=*&recipient_did=eq.&order=indexed_at.desc&limit`) and the exclusion
(`loadBlockExclusion(did, blocked, { localOutgoing, onError })`). Query error
OR a failed block read → `{ ok: false, items: [] }` (it can't say whom to
leave out); else rows minus those whose `actor_did` is excluded (only
filtered when the set is non-empty). Throw → `{ ok: false, items: [] }`.
`localOutgoing` defaults to `ownRecordsNow() === 'known'` (the service reads
the store through `hooks/useOwnRecords.js`); the Swift service takes it as a
parameter and the caller passes `ownBlockRead()`'s (§3.8). Read-state is
client-side (store spec).

#### 2.8.12 `referralService`

- `referralTier(count)`: the last tier whose `min <= count` (tiers ascending), else `null`.
- `nextReferralReward(count)`: `< 3` → `{ at: 3, reward: 'all premium color schemes' }`;
  `< 10` → `{ at: 10, reward: 'supporter perks, free' }`; else `null`.
  These are the legacy rungs (`PREMIUM_SCHEMES_AT`, `SUPPORTER_AT`, now
  commented "was: …"); nothing in the app calls it, and the invites page must
  not print them (D-23, `utils/referrals.js#OMITTED_REWARDS`,
  `scripts/check-referrals.mjs` "honesty"). Port it only for parity.
- `referralPerks(count)`: `c = Math.max(0, Number(count) || 0)`;
  `{ count: c, xp: c * 100, premiumSchemes: c >= 3, supporter: c >= 10, tier: referralTier(c) }`
  (the invites page shows `xp` and `tier`; the two flags are legacy and shown nowhere).
- `loadReferralCount(did)`: `select=referrals&referrer_did=eq.` maybeSingle;
  `Number(data?.referrals) || 0`; any failure or no AppView → `0`.
- `readReferralCount(did)`: no AppView/did → `null`; error/throw → `null`;
  no row → `0`; else `Math.max(0, Number(referrals) || 0)`.
- `loadReferralLeaderboard({ limit = 25 })`: `select=referrer_did,handle,referrals&order=referrals.desc&limit`
  → `{ did, handle: handle || null, referrals: Number(referrals) || 0 }`
  filtered `referrals > 0`; failure → `[]`.
- `buildInviteLink({ handle, did, path, params })`:
  `buildAppLink({ ref: handle || did, path: path || '/', params })` =
  `${origin}${path starting '/'}?ref=<ref without leading @>&<params with non-null, non-'' values>`
  (URLSearchParams). iOS origin = `AppConfig.webAppURL` (shared links open the web app, or the iOS app via a universal link).
- `captureRefFromUrl()`: the URL's `ref` param → stored under `tracker-pending-ref`
  and stripped from the address bar; no param → the stored one. It writes
  nothing to the repo: the referral record is written only when the user
  accepts (`trackerStore.acceptReferral`, 02; the file's header comment now
  says so). iOS: the same on an
  incoming universal link with `?ref=` (before sign-in; the app registers no
  custom URL type, C-15), read from the URL AFTER `CallbackQuery.read` has
  stripped `session`, `did`, `signin` and `error` (§2.5); `getPendingRef()` /
  `clearPendingRef()` over `KeyValueStore`.
- The `/s` share page (`api/share.js`, web only) redirects a visitor to its
  `to` path with `ref` set and, since P6.19, with `session`, `did`, `signin`
  and `error` deleted from it (a share link must not carry a session into
  the app); a `to` that resolves off the origin lands on `/`, and leading
  slashes collapse to one (`to=/profile/did:plc:mira?session=TOKEN&did=did:plc:evil&signin=n1&error=e&tab=1`
  with `ref=jonas` → `/profile/did:plc:mira?tab=1&ref=jonas`; `to=/x/..//evil.example/y`
  → `/evil.example/y`). So a web share link never hands those params on; the
  app strips them anyway (§2.5).

#### 2.8.13 `reportService`

`REPORT_REASONS` verbatim:

```
{ value: 'spam',          label: 'Spam',           help: 'Ads, scams or the same thing over and over' }
{ value: 'harassment',    label: 'Harassment',     help: 'Aimed at someone, or abusive' }
{ value: 'inappropriate', label: 'Inappropriate',  help: 'Something that doesn’t belong here' }
{ value: 'misleading',    label: 'Misleading',     help: 'Pretending to be someone else, or false claims' }
{ value: 'other',         label: 'Something else', help: 'Tell us what in the note, if you can' }
```

`submitReport(oauthClient, subject, reason, details = '')`:
no backend → throw `{ message: 'Reporting is not configured.', code: 'not_configured' }` (no status);
no token → throw `{ message: 'You must be signed in to report.', status: 401 }`;
body `{ subjectType: subject?.type, reason, subjectUri: uri || null, subjectDid: did || null, subjectCollection: collection || null, details: details ? String(details).slice(0, 1000) : null }`;
`POST ${backend}/moderation/report` Bearer JSON; `!ok || success === false` →
throw `{ message: data.error || 'Report failed (<status>)', status, code? }`;
returns `data.report` (`{ id }`). Subjects (built by `utils/moderation.js#reportSubject`):
`{ type: 'account', did }` or `{ type: 'tracker'|'entry'|'comment'|'challenge', uri, did, collection }`.

#### 2.8.14 `supporterService`

- `startCheckout(oauthClient, plan)`: hidden form POST to
  `${backend}/api/stripe/create-checkout-session` with string fields
  `plan` and `session_token` (S0.7: the backend takes the account from the
  session, never from the form; a null/undefined field is omitted); throws
  `'Not signed in.'` without a token; the browser follows the 303 to Stripe.
- `openBillingPortal(oauthClient)`: form POST
  `${backend}/api/stripe/create-portal-session` with `session_token`; throws
  `'Not signed in.'` without a token; both throw
  `'Support is not configured (VITE_BACKEND_URL).'` without a backend.
- `fetchSupportInfo`: unknown = `{ ok: false, supporter: null, stripeConfigured: null }`
  for: no backend/token, a thrown fetch, `!res.ok` (incl. 503), a non-JSON or
  non-object body, `success === false`. Else
  `{ ok: true, supporter: data.supporter || null, stripeConfigured: typeof boolean ? it : null }`;
  since S0.7 `supporter` is `{ active, tier, source, sources }` (`sources`
  every active provider, apple, patreon, stripe in that order), and the
  status's `appStoreConfigured` is not passed on (the web has no App Store
  path).
- `readSupporterSet(dids)`: unique strings that are truthy; NO AppView → `null`
  (checked before the empty-list case); none → empty Set; error/throw → `null`.
  It reads the public view (`did` and `status` alone, sql/027).
- iOS: 24 owns supporters (00 C-93): the Stripe checkout, portal and
  Patreon link stay on the web; `SupporterService` (§3.8) keeps the status
  read, the set read and the two App Store calls (24 §6.6).

#### 2.8.15 `appViewService` / `plcDirectoryService`

Overrides are read on every call (no caching), trailing slashes stripped on
read and write; a falsy `set` removes the override.
`buildPlcDirectoryUrl('did:plc:abc', '/log')` → `https://plc.directory/did%3Aplc%3Aabc/log`.

#### 2.8.16 `didResolver`

`resolveDidToHandle` caches every answer including failures (`null`) for the
process lifetime; a non-string or empty DID → `null` without a request.
`resolvePdsEndpoint` treats any input not starting `did:` as a handle.
`getRecordFromPds` resolves the PDS on every call (images.js keeps its own
DID→PDS promise cache; port both behaviours).

#### 2.8.17 `groupService` (D-34)

Swift: `AtGroupService`, one account's; every request goes out as it (C-128).
"Me" is that account, `<g>` a group's DID, `meta` `at:space/<g>/org.atgrp.meta/self`,
`members` `at:space/<g>/org.atgrp.members/self`. An address built from what isn't
a DID is refused before anything is sent. `capabilities()` is what the server
says it can do for this account, nil once the client is in another one.

**As the person.**

- `myGroups`: `listSpaces({ spaceType: org.atgrp.members })` at their own host,
  paged; the DIDs the spaces are under. A listing that failed throws: it isn't
  an account in no groups.
- `ensureInbox`: `createSpace` `{ spaceType: org.atgrp.inbox, skey: 'self', policy }`
  under `SpacePolicy.member(publicWrite: true, publishPolicy: false,
  publishMembers: false)`: any group may write in it, only its owner reads it.
  `SpaceAlreadyExists` is success, whatever its policy; anything else throws.
- `invites`: `/spaces/read` of the inbox for `org.atgrp.invite`. `partial`:
  someone's host didn't answer, so there may be more.
- `profile`: `meta`, `[about, config]`, `dids: [<g>]`.
- `roster`: two reads of `members` at once, `[role, membership, space, rule,
  confirmation]` with `dids: [<g>, <my DID>]` and `[confirmation]` of everyone.
  Mine is asked for by name because everyone's is asked of those the group's host
  has heard from, and it may not have heard from me yet. `partial` when the second
  is: some members' own side wasn't read, and those whose host didn't answer are
  not known rather than not confirmed. One that throws, throws: 403 is
  "closed to you", which the store tells apart. The group's own half cut short,
  here or in `profile`, throws too, with no status: it has one writer, so its
  host didn't answer (`../web-faults.md` AB); my own host's silence alone doesn't,
  and leaves whether I confirmed not known. `rosterForYou` is the first of the two
  alone, what a launch reads (00 C-331). `ownRoster` is the group's own repo
  alone, for a write that reads again first (00 C-299): it says nothing of who
  confirmed.
- `confirmMembership`, `removeConfirmation`: `space.putRecord` and
  `deleteRecord` of `org.atgrp.confirmation/self` in `members`, in my own repo.
- By `rpc`: `requestJoin` `{ group, message?, invite? }`, the message trimmed
  and left out when empty; `admitted` or `pending`, and anything else is
  `unknown`. `cancelJoinRequest`, `leave`, `declineInvite`, `deleteGroup`
  `{ group }`. `leave` lets go of the confirmation after, where `mayGoOn` still
  says so (02 §2.23a), and a failure there is nobody's to say. `createGroup` `{ handle, displayName, description?,
  joinPolicy?, metaPublicRead }`, answering the new group's DID.
- `myJoinRequest`: `getJoinRequest` `{ group }`. An answer is waiting; null, a
  404 or `JoinRequestNotFound` is gone; every other failure is **unknown**, since
  a host without the method, or one that is away, says nothing.
- `invitesSent`: `listInvites` `{ group, limit: 100 }`, one page; throws, so the
  screen can say the host has no list. A row naming no record is left out: it
  couldn't be taken back.
- `detail` (`getGroup`) and `hostInvites` (`getActorInvites`, no group) answer
  nil for any failure: not known, never none. `detail.grantable` is nil when the
  host doesn't say, and its scopes come whole (they are written back into roles).

**As the group**, each to the group's own repo in one of its spaces, or an
invite in someone's inbox. The records are 06's builders'. A record written over
one that is there takes what the app doesn't know in it (`others:`, or `prev`'s),
and it goes back as it was (00 C-299); the web drops it (`../web-faults.md` AN).

- `saveAbout`, `saveJoinPolicy`: `putRecord` of `about/self` and `config/self`
  in `meta`. `saveAbout` answers the record as written.
- `uploadAvatar`: a picture `ImageService` made ready, by `/groups/upload`;
  "Upload failed." when the answer has no `blob`.
- `joinRequests`: `{ limit: 100, cursor? }`, at most five pages, stopping at a
  cursor that comes back the same, or where `mayGoOn`, asked before each further
  one, says no. A page with no list **throws** (the web reads it as none).
  `denyJoinRequest` `{ member }`.
- `putMembership`, `removeMembership`: `membership/<their DID>` in `members`;
  the roles tidied by `membershipRecord` (`member` first, no key that isn't
  one), `createdAt` kept when given.
- `sendInvite`: `createRecord` of `org.atgrp.invite` in the invitee's inbox,
  answering its address; `revokeInvite` deletes that record, and does nothing
  with an address that names none.
- `putRole`, `deleteRole`, `putRule` (a TID for a new one), `deleteRule`:
  `role/<id>` and `rule/<rkey>` in `members`.
- `createTrackerSpace`: `createSpace` `{ spaceType: app.ethogram.group, skey:
  <tid>, policy }` (`AtGroupPolicy.trackerSpace`).
- `policy`, `setPolicy`: `getSpace` `{ space }` and `updateSpace` `{ space,
  policy }`, the policy whole, what the app doesn't know kept.
- `isListed`, `setListed`: `org.atgrp.declaration/self` in the group's public
  repo. No such record (`isRecordNotFound`) is not listed; any other failure
  throws.

**As nobody.** `declaredGroups`: `trackerapp_group_declarations`
`select=did,handle,indexed_at&order=indexed_at.desc&limit=40` on the AppView;
nil without one, and a failed read throws. Rows with no DID are left out.

**Pictures** (`AtGroupPictures`, 00 C-293): `/groups/blob` with `meta`, the group
and the picture's CID. In memory only, one read at a time for each picture,
whoever asks; one that failed is left alone for five minutes (C-53); at most 60
and 20 MB, the longest unasked for going first; kept under the account that read
it, and let go by `clear(did:)` when it goes, one still being read included.

### 2.9 Web push becomes local notifications on iOS

The web needs a server (VAPID web push, a cron, private schedule tables)
because a browser can't wake itself. iOS can: **check-in reminders become
`UNUserNotificationCenter` local notifications scheduled on the device.**
Check-in schedules are already on-device (decision D-1), so on iOS the times
never leave the device, no backend call is made, it works offline, and the
APNs path the backend lacks is not needed. (The backend has no APNs sender;
social notifications are an in-app list on the web too, so nothing is lost.)
The screens spec (11 §7.4) owns the UI states and copy; this section owns the
moment maths and the scheduler contract.

**The moment maths** is a port of `backend/lib/push-schedule.js` (itself a
parity copy of `src/utils/checkin.js`; `scripts/check-reminders.mjs` asserts
`momentsForDay(schedule, day)` equals the app's `occurrencesFor` moments for 21
days). If the check-in model port (`utils/checkin.js`) already provides
`seedFor`/`lcg`/`randomMinutes`, reuse them and keep ONE implementation.
00 C-11 settled it: the Swift planner runs on 04's `CheckinPRNG`,
`CheckinModel.occurrencesFor`/`randomMinutes`, `JSCalendar.make` and
`Reminders` (`ReminderSchedule`, `notificationTitle`, `isPausedAt`), and the
`occurrenceRkey(checkinId:date:n:)` free function (`Util/RecordKeys.swift`,
built); there is no `ReminderMath` and no `ReminderInputError` (the
server's input checks have no iOS caller). The rules below stay the
reference the vectors in §5.14 are computed from.

Constants: `MAX_COUNT = 24`, `STALE_MS = 30 min`, `LOOKAHEAD_DAYS = 9`,
`DEFAULT_RANDOM_WINDOW = { start: '10:00', end: '20:00' }`,
`CHECKIN_ID_RE = /^[a-z0-9][a-z0-9-]{0,31}$/`, `REMINDER_KINDS = ['times','random']`,
`NAME_MAX = 64` (code points), `TZ_MAX = 64`,
`CLOCK_RE = /^([01]?\d|2[0-3]):([0-5]\d)$/` (`'24:00'` parses to 1440).

- `seedFor(id, date)`: FNV-1a 32-bit over the UTF-16 code units of
  `` `${id}|${date}` ``: `h = 0x811c9dc5; for each unit: h ^= unit; h = imul(h, 0x01000193) >>> 0`.
- `lcg(seed)`: `s = seed >>> 0`; each call `s = (s * 1664525 + 1013904223) >>> 0; return s / 2^32`
  (compute in UInt32 wrapping arithmetic: `s &* 1664525 &+ 1013904223`).
- `windowMinutes(w)`: start/end from `w.start ?? w.from` / `w.end ?? w.to`;
  either missing, equal, or start ≥ 1440 → the default window; `end <= start`
  → `end += 1440`.
- `randomMinutes(id, date, count, window)`: `n = integer count ? clamp(1…24) : 1`;
  one warm-up `rand()`; `width = (end - start) / n`;
  `i → Math.floor(start + width * (i + 0.1 + 0.8 * rand()))` (Double maths, floor).
- `timeMinutes(times)`: parsed, `< 1440`, de-duplicated, ascending; a `times`
  schedule uses the earliest `count`.
- `runsOn(days, day)`: empty `days` = every day, else ISO weekday (1 = Monday) ∈ days.
- `zonedInstant(day, minutes, tz)` (the `new Date(y, m, d, 0, min)` rule):
  `t = Date.UTC(y, m, d, 0, trunc(minutes))`; `before = offsetAt(t - DAY)`,
  `after = offsetAt(t + DAY)`; candidates `[t - before, t - after]` (unique)
  kept when `offsetAt(u) === t - u`; the minimum, else `t - before`.
  `offsetAt(ms) = wallMs(floor(ms/1000)*1000) - that` (Swift:
  `TimeZone.secondsFromGMT(for:) * 1000`). Minutes past 1440 roll into the
  next day; a DST-gap time lands past the gap; an ambiguous time is the earlier instant.
- `momentsForDay(s, day)`: none unless kind ∈ times/random, `day` real,
  `runsOn`, zone valid; instants sorted ascending; slot `n` = 1-based index
  in THAT order; a random moment past midnight keeps `date = day`.
- `nextMoment(s, afterMs)`: from `localDay(afterMs) - 1` for up to 10 days
  (`i = 0…9`): the earliest moment `> afterMs`; break once a best exists,
  `i > 0` and `day > best.date`.
- `isPausedAt(s, atMs)`: `paused === true`, or `pausedUntil` parses and is `> atMs`.
- `occurrenceRkey(id, date, n)`: `${id}-${date}-${n}` when the id matches,
  the day is real and `1 <= n <= 99`, else `null`.
- `reminderText(name)`: strip a trailing `/\s*check-?in$/i`, trim; a first
  word matching `/^[A-Z][a-z]/` gets its first letter lowered;
  `{ title: said ? \`Time for your ${said} check-in\` : 'Time for your check-in', body: '' }`.
- The device's schedule (`utils/reminders.js#reminderSchedule`, other spec)
  supplies `{ checkinId, name, kind, count, days, times, window, timezone, paused, pausedUntil }`.

**The scheduler** (`LocalReminderPlanner` in TrackerKit + `ReminderCenter` in the app):
- Inputs: every check-in this device reminds about (`checkinDevice.remind === true`),
  its device times/window, `TimeZone.current.identifier`, pauses, and which
  occurrences are finished (an occurrence record with `finishedAt`, read
  from the store; the backend's PDS re-read becomes a local lookup).
- Plan: walk `nextMoment` from `now` for each schedule (each step from the
  previous moment's `at`) while `at < now + horizonDays × 86 400 000` ms
  (horizon 7 days), skip `isPausedAt(s, at)`, skip finished occurrences
  (`isFinished(occurrenceRkey(id, date, n))`), merge all schedules by `at`
  (ties by identifier), keep the earliest 60 (iOS allows 64 pending requests
  per app; leave headroom). The §5.14 planner vectors assume exactly this
  horizon rule. Re-plan on launch, foreground, a `BGAppRefreshTask`, a check-in
  save, a pause, an occurrence finishing, a time-zone change
  (`NSSystemTimeZoneDidChange`) and a permission change.
- Requests: identifier `checkin.<id>.<date>.<n>`; one-shot
  `UNCalendarNotificationTrigger` with the full components of `at` in the
  current calendar (or `UNTimeIntervalNotificationTrigger`); `threadIdentifier = "checkin-<id>"`
  (the web `tag`); `userInfo` = the web payload
  `{ v: 1, kind: 'checkin-reminder', title, body, url: '/check-in/<id>', tag: 'checkin-<id>', checkinId, date, n, at }`;
  title from `reminderText` unless the screens spec's richer copy applies;
  category `CHECKIN` (actions per 11 §7.4). Remove every pending `checkin.*`
  request not in the new plan, add the missing ones (idempotent).
- A press: `UNUserNotificationCenterDelegate.didReceive` routes to `userInfo.url`
  through the router (the web `reminder:open` path, so an unsaved form's
  guard still asks). `willPresent` in the foreground → `[.banner, .list, .sound]`.
- Sign-out: remove every pending and delivered `checkin.*` request (the
  web's `dropDeviceSubscription` + `forgetPushAccount`).
- An account change (P9.1: a switch, an added account, a sign-out that
  carries on; 11 C-197): the same removal, then the new account's plan.
  Only the active account's check-ins are planned; each account's device
  settings stay keyed by its DID (02). The web keeps one push subscription
  per browser (spec §10.32); local notifications have no endpoint, so the
  app needs no such limit, and a tap always opens a check-in of the account
  you're in.

`pushService` export → iOS:

| JS | iOS |
|---|---|
| `pushSupport()` | always `'ok'` (drop the `ios-home-screen` / `unsupported` states) |
| `notificationPermission()` | `UNAuthorizationStatus`: `.notDetermined` → `'default'`; `.authorized`, `.provisional`, `.ephemeral` → `'granted'`; `.denied` → `'denied'` |
| `watchPermission(fn)` | re-read on `scenePhase == .active` |
| `subscribeDevice()` | `requestAuthorization(options: [.alert, .sound, .badge])` → `{ ok }` or `{ ok: false, reason: 'denied' \| 'dismissed' }` |
| `deviceSubscription()` | "has any pending `checkin.*` request" |
| `dropDeviceSubscription()` | remove all `checkin.*` pending + delivered |
| `getPushConfig()` / `cachedPushConfig()` | not needed: always `{ status: 'configured' }` locally |
| `putReminder` / `deleteReminder` / `reminderStatus` | re-plan / remove `checkin.<id>.*` / list pending for the id |
| `listenToWorker({ onOpen, onResync })` | the notification delegate (`onResync` has no equivalent) |
| `sentFingerprint` / `rememberSent` / `forgetSent` / `forgetPushAccount` / `sentEndpoint` | not needed (planning is idempotent) |

The web keeps its push path; a user with both gets web push on browsers and
local notifications on the iPhone. No backend change.

### 2.10 Version / update service on iOS

`versionService` reloads a PWA when a new service worker takes control. iOS
updates arrive through the App Store; nothing reloads in place. Port only
`getVersionInfo()`: `version = CFBundleShortVersionString`, `commit` = an
Info.plist key set at build (`TrackerCommit`, default `'dev'`), `buildTime`
from `TrackerBuildTimestamp` (Unix seconds; `0` → `nil`). `checkForUpdates()`
returns `nil` ("couldn't run"); a screen that offers "Check for updates"
hides it on iOS. `onUpdate`, `setBusy`, `applyPendingReload`,
`hasPendingReload`, `reloadForUpdate`, `deferNextUpdate`, `init` have no
port, and neither has `utils/updateGate.js` (§1.5): no launch hold, no
"Updating the app" in the sync words.

### 2.11 Stripe and Patreon on iOS

24 owns supporters on iOS (00 C-93; the owner decided I-6 on 2026-10-20):
StoreKit 2 subscriptions through the App Store endpoints (§2.4.10, 24 §5.7),
the row and the sheet as 24 §8, and no Stripe checkout, portal or Patreon
link in the app (24 §3.5 has the storefront rules). This file keeps only
the HTTP half: `fetchSupportInfo` (`GET /api/stripe/status`, the union of
every provider since S0.7), the public `readSupporterSet`, and the two
App Store calls (`POST /api/appstore/account-token` and `/verify`), in
`SupporterService` (§3.8). Stripe's success and cancel URLs still land on
the WEB app's `/settings`; nothing in the app returns from them.

---

## 3. Swift mapping

**As built (2026-12-25).** The code blocks below were written before the
files. Where a name, a type or a parameter differs from the Swift file, the
file is right; the differences the build noted are in this spec's log
("As built", at the end). The behaviour in §1 and §2, as corrected there, is
binding on both.

TrackerKit compiles and tests on Linux: Foundation, FoundationNetworking
(`URLSession` on Linux), Observation. No CryptoKit (SHA-256 comes from the
pure-Swift helper in the utils spec), no AuthenticationServices, no Security
(Keychain), no UserNotifications. Those live in the app target behind the
protocols below.

### 3.1 File layout

```
ios/Packages/TrackerKit/Sources/TrackerKit/
  Net/
    AppConfig.swift              AppConfig (backend, Supabase, web origin, callback, terms and policy URLs)
    HTTPTransport.swift          QueryValue, QueryItems (built, K1.1); HTTPRequest/HTTPResponse,
                                 HTTPTransport protocol, URLSessionTransport (K3)
    XRPCError.swift              XRPCError (status/code/message), isRecordNotFound, isRecordMissing, isTransientStatus
    BFF/
      BFFClient.swift            actor: token, session, status, initialize/revalidate/signIn/signOut,
                                 proxyCall, proxyCallData, readSpace, uploadBlob, status stream,
                                 the accounts (P9.1: accounts, switchTo, checkAccounts, signOutAccount, …)
      BFFModels.swift            BFFSessionInfo, BFFCapabilities, BFFGrants, AuthStatus, SignInReason, InitializeResult,
                                 SessionResponse (Decodable), StepUpAnswer, SpaceReadResult, SpaceReadRecord
      WriteAccess.swift          grantAllowsWrite, RequestAccessOutcome, AccessWords (#166; useWriteAccess.js)
      SessionTokenStore.swift    protocol (a token per DID, the active pointer) + InMemorySessionTokenStore
      CallbackQuery.swift        readCallbackQuery port: the callback URL's params; strips them from every other URL
      WebAuthenticator.swift     protocol (implemented in the app with ASWebAuthenticationSession)
      AuthSession.swift          @MainActor @Observable: the useAuth.js state the UI observes
      RepoAgent.swift            protocol RepoAgent (3 primitives) + typed extensions (repo/space/memberspace)
      XRPCAgent.swift            struct XRPCAgent: RepoAgent over BFFClient
      OwnRepoReader.swift        final class OwnRepoReader: RepoAgent, an own public repo from its host (§3.5a)
      BFFClient+OwnReads.swift   ownReads(of:), sessionStands(_:readAt:since:)
      AtprotoOutputs.swift       GetRecordOutput, ListRecordsOutput, WriteOutput, DescribeRepoOutput,
                                 SpaceListRecordsOutput, ListSpacesOutput, ListMembersOutput
      BFFClient+Groups.swift     /groups/* (§2.4.15): host, resolve, session, act, rpc, upload, blob
      BFFGroupModels.swift       GroupActMethod, GroupRPCMethod, AtGroupHost, AtGroupIdentity, AtGroupSession,
                                 AtGroupPicture, AtGroupSignIn; AtGroupTrip (internal: the sheet's address and its return)
    AppView/
      PostgRESTQuery.swift       query builder value type (select/eq/gt/gte/lt/lte/ilike/in/not/or/order/limit/maybeSingle/head count)
      AppViewClient.swift        executes queries; PostgRESTResponse, PostgRESTError; retries
    Public/
      HostSettings.swift         AppView URL + PLC URL overrides (KeyValueStore keys)
      PublicAppView.swift        buildXrpcUrl + GET helpers against the Bluesky AppView
      IdentityResolver.swift     didResolver.js + plcDirectoryService.js (actor: the handle cache)
  Services/
    IdentityService.swift        services/identityService.js (P9.1: the sign-in lookup, the accounts' faces)
    TrackerService.swift         trackerService.js (loaders, singletons, direct writes; C-29, absorbs 01's)
    ProjectWriteChain.swift      actor serializing mutateProject
    SpaceService.swift           spaceService.js (+ SpaceSupportCache)
    AtGroupService.swift         groupService.js (+ AtGroupWaiting, AtGroupSentInvite, AtGroupDetail, AtGroupDeclared)
    AtGroupPictures.swift        actor: groupAvatarUrl's pictures, in memory (C-293)
    ConnectionService.swift      connectionService.js
    PostService.swift            postService.js
    BskyService.swift            bskyService.js
    FriendsService.swift         friendsService.js
    FeedService.swift            feedService.js (+ FeedItem)
    UserLevelCache.swift         actor: primeUserLevels / useUserLevel cache
    ChallengeService.swift       challengeService.js
    DiscoveryService.swift       discoveryService.js
    LevelingService.swift        levelingService.js
    NotificationService.swift    notificationService.js
    ReferralService.swift        referralService.js (pure ladder + reads + pending ref)
    ReportService.swift          reportService.js
    SupporterService.swift       supporterService.js (status + strict set) + the App Store calls (24 §6.6)
    CatalogService.swift         catalogService.js (P10; owner 14, 14 §3.7: Bookhive's search, Wikidata's SPARQL)
    LibraryService.swift         libraryService.js (P10; owner 14, 14 §3.8: another app's records, read whole and written
                                 over the network through RepoAgent, never the outbox)
    LiveStoreServices.swift      StoreServices conformance (02-store §3.3) built from the above
  Util/Auth/AccountList.swift    utils/accounts.js, pure: the list and its words (P9.1; C-196)
  Util/Checkin/
    LocalReminderPlanner.swift   the plan the app hands to UNUserNotificationCenter (on CheckinModel, C-11)
  Util/AppVersion.swift          getVersionInfo port (values injected by the app)

Built elsewhere, used here (00 §4): Util/Core/FormURLEncoding.swift (URIComponent, FormURLEncoding;
was 03's Net/JSEncoding.swift), Model/JSON/JSONCoding.swift (was Net/JSONBody.swift),
Model/Collections.swift (trackerNS, TrackerCollection; was Services/TrackerCollections.swift),
Model/RecordOrder.swift and Model/RecordBuilders.swift (TrackerService's sorts, record builders,
stripLinkedDone, projectPercent), Util/RecordKeys.swift (occurrenceRkey), 11's
Util/Auth/SignInIdentity.swift (signInIdentity.js); Tests/TrackerKitTests/Support/MockTransport.swift
(scripted responses + request log). ReminderMath.swift is dropped (C-11: CheckinModel, CheckinPRNG,
Reminders, JSCalendar).

ios/Tracker/                      (app target, Apple-only)
  Platform/Auth/ASWebAuthenticator.swift   WebAuthenticator over ASWebAuthenticationSession
  Platform/Auth/KeychainTokenStore.swift   SessionTokenStore over the Keychain
  Platform/Notifications/ReminderCenter.swift   UNUserNotificationCenter scheduler + delegate (shared with 02-store)
  App/AppConfig+InfoPlist.swift            AppConfig from Info.plist keys (xcconfig per environment)
  App/AppVersion+Bundle.swift              AppVersion from Bundle.main
```

### 3.2 Configuration

```swift
public struct AppConfig: Sendable, Equatable {
  public var backendURL: URL?          // VITE_BACKEND_URL (trailing "/" stripped); nil → auth/report/support "not configured"
  public var supabaseURL: URL?         // VITE_SUPABASE_URL
  public var supabaseAnonKey: String?  // VITE_SUPABASE_ANON_KEY
  public var webAppURL: URL?           // VITE_APP_URL: invite links, share URLs, OG image URLs
  public var oauthCallbackURL: URL     // default URL(string: "app.ethogram://oauth/callback")!; must be listed EXACTLY
                                       // in the backend's NATIVE_HTTPS_REDIRECTS (an https address) or NATIVE_REDIRECT_URIS
  public var termsURL: URL             // 24 §6.6: default Apple's standard EULA (AppConfig.standardEULA)
  public var privacyPolicyURL: URL?    // 24 §6.6
  public var bookhiveURL: URL          // P10 (14 §3.7): VITE_BOOKHIVE_URL, default AppConfig.defaultBookhive; trailing "/"s stripped
  public var wikidataSparqlURL: URL    // P10 (14 §3.7): VITE_WIKIDATA_SPARQL_URL, default AppConfig.defaultWikidataSparql; as given
  public var supabaseSchema: String = "trackerapp"
  public static let standardEULA = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
  public static let defaultBookhive = URL(string: "https://bookhive.buzz")!
  public static let defaultWikidataSparql = URL(string: "https://query.wikidata.org/sparql")!
  public init(backendURL: URL?, supabaseURL: URL?, supabaseAnonKey: String?, webAppURL: URL?,
              oauthCallbackURL: URL, termsURL: URL = AppConfig.standardEULA, privacyPolicyURL: URL? = nil,
              bookhiveURL: URL = AppConfig.defaultBookhive, wikidataSparqlURL: URL = AppConfig.defaultWikidataSparql)
  public var appViewConfigured: Bool { supabaseURL != nil && !(supabaseAnonKey ?? "").isEmpty }
  /// How the web auth sheet recognises the callback (§2.5, C-135): an https address → .https(host:path:),
  /// anything else → .customScheme(scheme). nil only for a URL with no scheme or an https one with no host.
  public var nativeCallback: NativeCallback? { get }
}
public enum NativeCallback: Sendable, Hashable {
  case https(host: String, path: String)   // NATIVE_HTTPS_REDIRECTS, the one to use
  case customScheme(String)                // NATIVE_REDIRECT_URIS, the fallback ("app.ethogram")
}
```

`AppConfig.callbackScheme` is gone: an https callback has no scheme of its
own to give the sheet. Release builds set `TrackerOAuthCallbackURL` to the
https address the backend lists (I-61); the scheme default stays for
development and as the fallback. The string must be the backend's entry
character for character (canonical, no query, no trailing `/` the entry
lacks): the backend never normalises it (§2.5).

App: Info.plist keys `TrackerBackendURL`, `TrackerSupabaseURL`,
`TrackerSupabaseAnonKey`, `TrackerWebAppURL`, `TrackerTermsURL`,
`TrackerPrivacyPolicyURL`, `TrackerOAuthCallbackURL`, `TrackerBookhiveURL`,
`TrackerWikidataSparqlURL`, `TrackerCommit`,
`TrackerBuildTimestamp` (00's `Tracker*` keys; no `TrackerPatreonURL`, C-93),
set from per-environment `.xcconfig` files. Empty strings read as nil; an
empty or unset Bookhive or Wikidata key reads as its default (the web's
`||`), and the Bookhive URL loses its trailing `/`s as the web's does.

### 3.3 Net primitives

```swift
// Util/Core/FormURLEncoding.swift (built, K1.1; 03's JSEncoding.swift, renamed by 00 §5)
public enum URIComponent {
  public static func encode(_ s: String) -> String    // encodeURIComponent: unreserved A-Za-z0-9 -_.!~*'()
  public static func decode(_ s: String) -> String?   // decodeURIComponent; nil where JS throws URIError
}
public enum FormURLEncoding {
  public static func encode(_ s: String) -> String                          // URLSearchParams: A-Za-z0-9 *-._ kept, " " → "+"
  public static func query(items: QueryItems) -> String                     // "k=v&k2=v2": nil dropped, "" kept as "k="
  public static func queryDroppingEmpty(_ pairs: [(String, String?)]) -> String // og.js#qs: nil AND "" dropped
  public static func decodeForm(_ query: String) -> [(String, String)]      // URLSearchParams read back ("+" → space)
}

// Net/HTTPTransport.swift (built so far: the two query types; the rest joins it in K3)
public enum QueryValue: Sendable, Hashable {                   // list → comma-joined, bool → "true"/"false"
  case string(String), int(Int), bool(Bool), list([String])
  public var text: String { get }                              // JS String(v)
}
public typealias QueryItems = [(String, QueryValue?)]          // ordered; nil = dropped (JS v != null)
public enum HTTPMethod: String, Sendable { case GET, POST, HEAD }
public struct HTTPRequest: Sendable {
  public var method: HTTPMethod
  public var url: URL
  public var headers: [String: String] = [:]
  public var body: Data? = nil
  public var timeout: TimeInterval? = nil       // the 8 s session check; the sign-in lookup's 8 s and 4 s
  public var idle: TimeInterval? = nil          // without a byte, where the whole may take longer (§3.5a: 10 of 40 s)
  public var followRedirects: Bool = true       // (nothing sets it false since C-93 dropped the Stripe link-out)
}
public struct HTTPResponse: Sendable {
  public var status: Int
  public var headers: [String: String]          // keys lowercased
  public var body: Data
  public func header(_ name: String) -> String?
}
public protocol HTTPTransport: Sendable {
  /// Throws only when there is no HTTP response (offline, DNS, TLS, timeout, cancellation).
  func send(_ request: HTTPRequest) async throws -> HTTPResponse
}
public final class URLSessionTransport: HTTPTransport, @unchecked Sendable  // URLSession + a delegate for followRedirects=false

// XRPCError.swift  (the shape 02-store §3.3 expects)
public struct XRPCError: Error, Sendable, Hashable, CustomStringConvertible {   // Hashable as 00 §3.5
  public var status: Int?      // nil = no response, or "Not authenticated"
  public var code: String?     // backend code verbatim
  public var message: String
  // #166 (§2.3): a 403 SCOPE_MISSING's tags, and step-up's (§2.4.13). Defaults on every other error.
  public var collection: String? = nil  // SCOPE_MISSING: data.collection || nil; any step-up failure: data.collection when set
  public var actions: [String] = []     // SCOPE_MISSING: data.actions || [] ("create" | "update" | "delete")
  public var base: Bool = false         // SCOPE_MISSING: data.base == true (one of the app's own collections)
  public var retryAfter: Int? = nil     // step-up only: data.retryAfter when non-zero (SCOPE_PENDING's seconds)
  public init(status: Int?, code: String?, message: String,
              collection: String? = nil, actions: [String] = [], base: Bool = false, retryAfter: Int? = nil)
  public static let notAuthenticated = XRPCError(status: nil, code: nil, message: "Not authenticated")
  public var isRecordNotFound: Bool   // code == "RecordNotFound" || message ~ /could not locate record|record not found/i; never the status alone (C-250)
  public var isSwapRefused: Bool      // code == "InvalidSwap" || a 400 whose message says "Record was at" (I-122)
  public var description: String { message }
}
public func isTransientStatus(_ s: Int) -> Bool   // s >= 500 || s == 408 || s == 429
// The four new members change 00 §3.5's XRPCError (C-130): 02's `retryable` keeps an op
// on `code == "SCOPE_MISSING" && base` (web trackerStore.js#retryable), so it reads `code` and
// `base` as well as `status`. Equality and hashing (synthesized) cover all seven.
/// A read's `onError` (the JS `{ onError }` option): called at most once, before the read returns its empty
/// answer, so a caller can tell "didn't load" from "none". (Not `ReadFailed`: that name is 13's view.)
public typealias ReadErrorHandler = @Sendable (any Error) -> Void
```

### 3.4 The BFF client and auth

```swift
public enum SignInReason: String, Sendable, Codable { case expired, reauth, scope }   // scope: #166, §2.3
public struct BFFCapabilities: Codable, Sendable, Equatable {
  public var spaces = false; public var accountDeletion = false
  public var groups = false; public var groupHost: String?; public var groupGrant = true   // §2.4.3: off only as `false`
  public var takesGroups: Bool { get }      // spaces && groups
}
/// GET /oauth/session's `grants` (§2.4.3, #166): what the session may write. `nil` wherever the JS has
/// `null` (an older backend, a token the backend couldn't read, an offline launch with nothing cached).
/// Decoded leniently: a missing or wrong-typed member reads false / [] / nil, never a decode failure.
public struct BFFGrants: Codable, Sendable, Hashable {
  public var scope: String?                 // the granted scope string as stored
  public var generic: Bool                  // transition:generic (a session from before #166)
  public var anyCollection: Bool            // generic, or a repo: grant on "*"
  public var collections: [String]          // outside NSIDs it may create, sorted (base: ["app.bsky.feed.post"])
  public var missingAppCollections: [String]// APP_COLLECTIONS not covered for all three actions (an older grant)
  public var images: Bool                   // allows an image/jpeg upload
}
public struct BFFSessionInfo: Codable, Sendable, Equatable {
  public var did: String; public var sub: String
  public var handle: String?; public var displayName: String?; public var avatar: String?
}
public struct AuthStatus: Sendable, Equatable {
  public var offline: Bool; public var needsSignIn: Bool; public var signInReason: SignInReason?; public var session: BFFSessionInfo?
}
public struct InitializeResult: Sendable, Equatable { public var authenticated: Bool; public var session: BFFSessionInfo?; public var offline: Bool? }
/// The GET /oauth/session body (fields beyond these are ignored).
struct SessionResponse: Decodable {
  var success: Bool?; var authenticated: Bool?; var oauthSessionMissing: Bool?; var code: String?; var error: String?
  var capabilities: BFFCapabilities?
  var grants: BFFGrants?                  // #166; a JSON null or a non-object → nil
  var user: User?; struct User: Decodable { var did: String; var handle: String?; var displayName: String?; var avatar: String? }
}

public protocol SessionTokenStore: Sendable {
  func token(for did: String) -> String?            // tracker-backend-session-<did>
  func setToken(_ token: String, for did: String)   // writes the token AND the active pointer
  func clearToken(for did: String?)                 // removes that token (when did) AND the active pointer
  func activeDid() -> String?                       // tracker-backend-did
  // P9.1 (§2.2a; C-136)
  func dropToken(for did: String)                   // that token only; the pointer stays (_dropToken)
  func setActive(_ did: String?)                    // move the pointer; nil removes it (_setActive)
  func tokenDids() -> Set<String>                   // every DID a token is stored for (_tokenDids's key scan)
}

public actor BFFClient {
  public init(config: AppConfig, transport: any HTTPTransport, tokens: any SessionTokenStore,
              kv: any KeyValueStore,                         // profile cache: tracker-backend-profile-<did>; the list: tracker-accounts
              isKnownOffline: @escaping @Sendable () -> Bool) // NWPathMonitor says unsatisfied (navigator.onLine === false)

  public private(set) var sessionToken: String?
  public private(set) var userDid: String?
  public private(set) var session: BFFSessionInfo?
  public private(set) var capabilities: BFFCapabilities
  public private(set) var authError: String?
  public private(set) var offline: Bool
  public private(set) var needsSignIn: Bool
  public private(set) var signInReason: SignInReason?
  public private(set) var grants: BFFGrants?                      // #166: from the session answer or the profile cache; nil = unknown

  public nonisolated let statusUpdates: AsyncStream<AuthStatus>   // onChange / _emit
  public func status() -> AuthStatus                              // getStatus

  public func initialize(ahead: (@Sendable (String, SavedSession) async -> Bool)? = nil) async -> InitializeResult
                                                                           // §2.2 steps 1, 3–9 (launch); `ahead`: "Opening ahead"
  public func settled(as did: String) async -> Bool                        // waits for the launch's check; false: nothing of `did` goes
  public func settledToken(as did: String? = nil) async -> String?         // the token, for a service that sends it itself
  public func completeSignIn(callbackURL: URL) async -> InitializeResult   // §2.2 step 2 from the callback URL (CallbackQuery.read), then 3–9;
                                                                           // called ONLY with the ASWebAuthenticationSession completion's URL
  public func revalidate() async -> AuthStatus                             // single-flight (a stored Task)
  public func loginURL(handle: String) throws -> URL                       // ${backend}/oauth/login?handle=&redirect_uri=<oauthCallbackURL>
  public func resolveAuthURL(handle: String) async throws -> URL           // the same with Accept: application/json → authUrl (§2.5)
  @discardableResult public func signOut() async -> String?                // signOut() → { next }: the DID carried on as, or nil

  // P9.1: the accounts on this device (§2.2a; C-136)
  public func accounts() -> [DeviceAccount]                                // accounts(): newest first, with signedIn and active
  public nonisolated let accountUpdates: AsyncStream<[DeviceAccount]>      // onAccountsChange (_emitAccounts)
  public func switchTo(_ did: String?) async -> AccountSwitch              // moves the pointer; AuthSession swaps the stores
  public func checkAccounts() async                                       // single-flight (a stored Task)
  public func signOutAccount(_ did: String) async                          // never the active one
  public func forgetAccount(_ did: String) -> Bool
  public func nextAccount() -> DeviceAccount?                              // nextAccountAfter(accounts(), userDid, tokenDids)
  public func updateProfiles(_ profiles: [String: AccountProfile])         // refreshAccounts; AccountProfile is IdentityService's

  /// `as did` (02 C-128): sent with THAT account's token, never the active one; nil = the active account.
  public func proxyCall(_ method: HTTPMethod, _ nsid: String, params: QueryItems = [],
                        body: JSONObject? = nil, atprotoProxy: String? = nil,
                        as did: String? = nil) async throws -> JSONValue
  /// C-33: the raw /oauth/proxy body (key order kept for OrderedJSON); proxyCall decodes the same bytes,
  /// with the status and error handling shared.
  public func proxyCallData(_ method: HTTPMethod, _ nsid: String, params: QueryItems = [],
                            atprotoProxy: String? = nil) async throws -> Data
  public func readSpace(space: String, collections: [String], dids: [String]? = nil, as did: String? = nil) async throws -> SpaceReadResult
  // BFFClient+Groups.swift (§2.4.15), each as the account it names
  public func groupHost(as did: String? = nil) async throws -> AtGroupHost?              // nil: the server has none
  public func resolveGroup(_ group: String, as did: String? = nil) async throws -> AtGroupIdentity
  func groupSignIn(_ group: String, as did: String? = nil) async throws -> AtGroupTrip   // throws unless `redirect_uri` is the one sent
  public func groupSession(_ group: String, as did: String? = nil) async throws -> AtGroupSession
  public func groupSignOut(_ group: String, as did: String? = nil) async throws
  public func asGroup(_ group: String, _ method: GroupActMethod, params: JSONObject? = nil, input: JSONObject? = nil, as did: String? = nil) async throws -> JSONValue
  public func groupRpc(_ method: GroupRPCMethod, group: String? = nil, params: JSONObject? = nil, input: JSONObject? = nil, as did: String? = nil) async throws -> JSONValue
  public func uploadGroupBlob(_ bytes: Data, encoding: String, group: String, as did: String? = nil) async throws -> JSONValue
  public func groupBlob(space: String, repo: String, cid: String, as did: String? = nil) async throws -> AtGroupPicture
  public func uploadBlob(_ bytes: Data, encoding: String?,
                         as did: String? = nil) async throws -> JSONValue   // returns data (`{ blob }`)

  // #166 (§2.2 "Grants", "Step-up"; §2.4.13)
  public func hasWriteAccess(_ collection: String) -> Bool?                // grantAllowsWrite(grants, collection)
  /// POST /oauth/step-up with redirect_uri = AppConfig.oauthCallbackURL (bare, no nonce, as sign-in).
  /// No backend → throws XRPCError(status: nil, code: nil, message: "VITE_BACKEND_URL is not set.");
  /// no token → .notAuthenticated (no request). Failure → the failure mapping + retryAfter/collection.
  public func requestAccess(collections: [String]) async throws -> StepUpAnswer

  public nonisolated var agent: XRPCAgent { get }                // the active account
  public nonisolated func agent(as did: String) -> XRPCAgent      // C-128: every call sent as `did` (the store's writes)
}
public enum StepUpAnswer: Sendable, Hashable {
  case already            // data.already, or a success without authUrl
  case authURL(URL)       // open it in the web auth sheet (AuthSession.requestAccess)
}
/// switchTo's answer (§2.2a). `pending` is AuthSession's alone (it asks before leaving queued ops).
public struct AccountSwitch: Sendable, Hashable {
  public enum Reason: String, Sendable, Hashable { case signedOut = "signed-out", reauth, pending }
  public var ok: Bool
  public var same: Bool = false
  public var offline: Bool = false
  public var reason: Reason? = nil
  public var pending: Int? = nil
}

// Util/Auth/AccountList.swift (P9.1): utils/accounts.js, pure (§1.24, §2.2a). Owner 03 (C-196).
public struct AccountEntry: Codable, Sendable, Hashable {     // one entry of tracker-accounts (the web's JSON)
  public var did: String
  public var handle: String?, displayName: String?, avatar: String?   // a DID-shaped or "handle.invalid" handle reads nil
  public var lastUsed: Double                                         // epoch ms; missing or not finite → 0
  public var signedOut: Bool?                                         // written only as true
}
public struct DeviceAccount: Sendable, Hashable, Identifiable {        // an accounts() row
  public var entry: AccountEntry
  public var signedIn: Bool                                           // a token is held and it isn't marked signed out
  public var active: Bool                                             // _inSession: the account the app is in
  public var id: String { entry.did }
}
public enum AccountList {
  public static let key = "tracker-accounts"                          // ACCOUNTS_KEY; KEEP = 12 is private
  public static func sortAccounts(_ list: [AccountEntry]) -> [AccountEntry]
  public static func readAccounts(_ kv: any KeyValueStore) -> [AccountEntry]      // bad JSON or not an array → []
  public static func writeAccounts(_ kv: any KeyValueStore, _ list: [AccountEntry])
  public static func rememberAccount(_ list: [AccountEntry], _ who: BFFSessionInfo, now: Double) -> [AccountEntry]
  public static func markSignedOut(_ list: [AccountEntry], _ did: String) -> [AccountEntry]
  public static func forgetAccountEntry(_ list: [AccountEntry], _ did: String) -> [AccountEntry]
  public static func refreshAccounts(_ list: [AccountEntry], _ profiles: [String: AccountProfile]) -> [AccountEntry]
  public static func needsRefresh(_ entry: AccountEntry) -> Bool
  public static func partitionAccounts(_ list: [DeviceAccount], activeDid: String?, tokens: Set<String>, refused: Set<String>)
    -> (current: DeviceAccount?, others: [DeviceAccount], signedOut: [DeviceAccount])
  public static func nextAccountAfter(_ list: [DeviceAccount], _ did: String?, _ tokens: Set<String>) -> DeviceAccount?
  // The words (U+2019), JS-exact: accountName, accountHandle, accountLabel, lastHereWords(lastUsed, now, cal: JSCalendar),
  // accountMeta(entry, now, cal), accountsRowValue(n), switchPendingWords(pending, from, unkept), carryOnWords(next).
  // Every word that takes an account takes an AccountEntry (a DeviceAccount passes its `entry`); the JS null is nil:
  public static func switchPendingWords(_ pending: Int, _ from: AccountEntry?, unkept: Int = 0) -> String
  static func pendingWords(_ pending: Int, unkept: Int, when: String, back: String) -> String   // both questions', 05's sign-out too
  public static func carryOnWords(_ next: AccountEntry?) -> String   // nil → ""
}
```

Implementation notes (all §2.2/§2.3 rules hold verbatim):
- `failure(status:body:fallback:)` reproduces `_failure` and calls the
  sign-in setter (which yields on `statusUpdates` only on a change).
- `proxyCall` GET: `URL = backend + "/oauth/proxy" + ("?" + FormURLEncoding.query(items: params) when non-empty)`,
  headers `Authorization`, `X-XRPC-Method`, optional `X-Atproto-Proxy`; POST:
  `Content-Type: application/json`, body `body ?? [:]`. Decode the reply as
  JSON (non-JSON → `[:]`); `!(200..<300) || success == false` → throw the
  failure; else `noteSuccess()` (clears `.reauth`; when it did, or offline,
  starts a detached `revalidate()`), return `data["data"] ?? .null`.
- `as did` (P9.1, 02 C-128; no JS counterpart, since the web's
  reload aborts the page's requests): as the account in use, the request goes
  by the session in hand, not the Keychain, so a device that couldn't keep the
  token still reads and writes; as another it carries
  `tokens.token(for: did)`, never `sessionToken`; no token held for `did`
  → throw `XRPCError(status: nil, code: "ACCOUNT_CHANGED", message:
  "Signed out of that account.")` with no request (02's `retryable` keeps
  the op: status nil). The answer is mapped as any other, but when `did`
  is not `userDid` by then it never touches the sign-in state (no
  `setSignIn`, no `noteSuccess`, `grants` untouched): that state is the
  active account's. `agent(as:)` is an `XRPCAgent` whose every call passes
  it; `LiveStoreServices` sends each read and each write (`sendComposedPost` and
  its card's thumb upload too) through `client.agent(as: did)` for the `did` it
  is given (reads since 26 December 2026: at a switch the client points at the
  next account before the store lets go of the last one, whose pages and
  private spaces were then asked for as the next).
- `uploadBlob`: `{ blob: bytes.base64EncodedString(), encoding: encoding ?? "application/octet-stream" }`.
  The base grant covers `image/*` uploads only (§2.4.6): every caller passes
  the image's MIME, never nil (`image/jpeg` when the picker re-encoded it,
  else the small file's own `image/*` type, as the web's `prepareImage`).
- `failure` also tags `SCOPE_MISSING` exactly as §2.3's JS does: `collection`
  (`data.collection` when a non-empty string, else nil), `actions`
  (`data.actions` when an array of strings, else []), `base`
  (`data.base == true`); `base` → `setSignIn(.scope)`; else, with a
  collection and `grants != nil`, that NSID is removed from
  `grants.collections` (no yield). `noteSuccess` clears `.reauth` only, so
  `.scope` stays until `applySession` (any confirmed session answer resets
  the reason from `oauthSessionMissing`) or `signOut`.
- `grants` follows the JS field for field: `applySession` sets it from the
  answer (nil when absent or null), `enterOffline` from the profile cache
  (nil when the cache predates #166), `signOut` sets nil. The profile cache
  is `{ session, capabilities, grants, issuer, terms, email }` (§2.2) as JSON under
  `tracker-backend-profile-<did>` (the web's keys, so §5.2's cache vector
  reads the same).
- `requestAccess`: `POST <backend>/oauth/step-up`, headers
  `Authorization: Bearer <token>` and `Content-Type: application/json`,
  body `{"collections":[…],"redirect_uri":"<oauthCallbackURL>"}` (keys in
  that order). Non-JSON reads as `[:]`. `!(200..<300) || success == false`
  → `failure(status:body:fallback: "Couldn’t ask for access (<status>)")`,
  then `retryAfter = data.retryAfter` when a non-zero number and
  `collection = data.collection` when a non-empty string (for any code, so a
  `COLLECTION_REFUSED` carries it); thrown. Else `already == true` or no
  `authUrl` → `.already`; else `.authURL`. Never `noteSuccess`. The backend
  takes the native address on step-up (§2.5 "Step-up from the
  app", §5.17); a backend whose lists don't name it answers 400
  `BAD_REDIRECT`.
- `resolveAuthURL`: a non-2xx answer throws `XRPCError(status:, code:
  data.code, message: data.error ?? …)`, so `400 NATIVE_CONSENT_UNSUPPORTED`
  (§2.5) reaches `AuthSession.login` with its code (C-137).
- `signOut`: best-effort POST `/oauth/logout`; `next = nextAccount()`; then
  `clearToken(for: did)` (the pointer goes), the profile cache,
  `setActive(next?.did)`, the account listed signed out (added from the
  session first when unlisted), local clears and yield; returns
  `next?.did`. §5.2 rows 20 and 32 to 35 pin it.
- The accounts (§2.2a) follow the JS method for method: the list lives in
  `kv` under `AccountList.key` (the web's JSON, public fields only);
  `applySession` and `enterOffline` call `rememberAccount` with
  `Date.now()`'s epoch ms; every write yields on `accountUpdates`.
  `switchTo` reads `isKnownOffline()` where the JS reads
  `navigator.onLine === false`, and uses the 8 s session check with that
  account's token. `tokenDids()` adds `userDid` when a token is in memory,
  as the JS does.
- The 8 s timeout applies only to `/oauth/session`.
- No nonce: `BFFClient` has no `_startSignIn`/`_claimSignIn`, no
  `tracker-backend-signin` key and no `SIGN_IN_WINDOW_MS` (§2.5).
- Single-flight `revalidate`: store `Task<AuthStatus, Never>?`; callers await
  the same task; clear it when done. A launch opened ahead puts its own check
  there.
- `token(for:)` is where every call gets its token, and where it waits for a
  launch's check (§2.2 "Opening ahead"): a call added later that builds its
  `Authorization` from anything else would leave before the answer.

```swift
// Net/BFF/CallbackQuery.swift: oauth-client-backend.js#readCallbackQuery, exactly (§2.2 step 2)
public struct CallbackTrip: Sendable, Hashable {
  public var found: Bool          // any of the four present, even empty
  public var session: String      // "" when absent (JS `get(k) || ''`, the first occurrence)
  public var did: String
  public var signin: String       // read only so it can be stripped; never used on iOS
  public var error: String
  public var query: String        // the rest, re-serialized as form data, without "?"; "" when none (JS `search` minus its "?")
}
public enum CallbackQuery {
  public static let params = ["session", "did", "signin", "error"]   // CALLBACK_PARAMS, in order
  /// `query` is a URL's query without "?" (a leading "?" is also stripped). Text past a second "?"
  /// is parsed as more params and set over the first part's (only the first extra "?" splits).
  /// Decoding is FormURLEncoding.decodeForm ("+" → space, then percent-decode); the rest is
  /// re-encoded with FormURLEncoding.encode per name and value, joined "k=v&…" in order.
  public static func read(_ query: String?) -> CallbackTrip
  public static func read(url: URL) -> CallbackTrip                  // read(URLComponents(...)?.percentEncodedQuery)
  /// A received URL with the four removed (and the rest re-serialized when any was found;
  /// returned unchanged otherwise). The router (11) applies it to every URL the app receives
  /// (onOpenURL, onContinueUserActivity) before routing or reading `ref`.
  public static func stripped(_ url: URL) -> URL
}
```

`completeSignIn` reads `trip.session`, `trip.did` and `trip.error` from
`CallbackQuery.read` of the callback URL's query as received, still
percent-encoded (`URLComponents(url:resolvingAgainstBaseURL: false)?.percentEncodedQuery`);
an empty string counts as absent, as the JS `||` does. `stripped(_:)` keeps
the scheme, host, path and fragment and sets `percentEncodedQuery` to
`trip.query` (nil when empty), so a universal link's route is untouched.
Neither function ever writes a token: only `completeSignIn` does, and only
the web auth session's completion calls it.

```swift
public protocol WebAuthenticator: Sendable {
  /// Present the system web auth sheet and return the callback URL. Throws WebAuthError.cancelled on user cancel.
  /// `callback` is AppConfig.nativeCallback (§3.2): an https address or the fallback scheme (C-135).
  @MainActor func authenticate(url: URL, callback: NativeCallback) async throws -> URL
}
public enum WebAuthError: Error, Sendable, Equatable { case cancelled, failed(String) }

@MainActor @Observable
public final class AuthSession {     // hooks/useAuth.js
  public private(set) var isReady = false
  public private(set) var isAuthenticated = false
  public private(set) var session: BFFSessionInfo?
  public private(set) var authError: String?
  public private(set) var offline = false
  public private(set) var needsSignIn = false
  public private(set) var signInReason: SignInReason?
  public var hadSession: Bool { get }                       // kv "tracker-had-session" == "1"
  public let client: BFFClient
  public private(set) var accounts: [DeviceAccount] = []   // P9.1: client.accounts(), kept current from accountUpdates
  public init(client: BFFClient, web: any WebAuthenticator, kv: any KeyValueStore, coordinator: any SignOutCoordinator)
  public func start() async                                 // ensureInit + watchClient (status stream → state; offline→online triggers spaces refresh via coordinator)
  /// resolveAuthURL → web.authenticate → client.completeSignIn; cancel → authError = "access_denied".
  /// `redirectPath` stays in the router across the sheet (§2.5 step 4; 11 §11.1). A trip that comes back as
  /// another DID than the one the app is in adds it and swaps the stores to it (coordinator.switchStores).
  /// Never throws: every failure lands in `authError` (nil after a trip that signed in), which each caller
  /// reads once it returns (C-137).
  public func login(_ handle: String, redirectPath: String? = nil) async
  public func logout(discardClock: Bool = false, losing: Int = 0) async -> SignOutResult   // signOutEverywhere (store spec owns the coordinator steps); `losing`: the web's `unkept`, as many changes as may be lost
  // P9.1 (§2.2a; C-196, C-136)
  public func changesLeft() async -> ChangesLeft            // flush, at most 4 s (SWITCH_FLUSH_MS), then the active DID's queued ops, and those only memory has
  public func unkeptChanges() async -> Int                  // the latter, at once while the outbox is stored
  public func switchAccount(_ did: String, leavePending: Bool = false, to path: String? = nil) async -> AccountSwitch
  public func signOutAccount(_ did: String, discardClock: Bool = false) async -> SignOutResult  // reason "clock" while its snapshot holds a device-only clock, unless discardClock
  public func forgetAccount(_ did: String, losing: Bool = false) async -> ForgetAnswer   // .unsent(n) and .deleting ask for a second press (`losing`); .stuck: something of it is still here (00 C-258)
  public func checkAccounts() async
  public func revalidate() async
  /// #166, web requestAccess's whole trip (§2.2 "Step-up"); every NSID asked for in one trip (P10: 14's
  /// library sheet asks for Bookhive's one or Popfeed's four).
  public func requestAccess(_ collections: [String]) async -> RequestAccessOutcome
  /// §2.5 "Signing in as a group": the sheet, then `/groups/session` as `did`, the account you're in.
  /// `.refused(words)` the host's own, "" when it gave none; `.cancelled` too when another trip or another
  /// account took its place. Offer it only while the session is known to be signed out.
  public func signInAsGroup(_ group: String, as did: String) async -> AtGroupSignIn
  public func hasWriteAccess(_ collections: [String]) async -> Bool?
      // useWriteAccess's `allowed` (its list form, P10): the empty strings dropped; isAuthenticated && list
      // non-empty → allowedFor(list) over the client's grants, else false
  public func connectivityRestored()                        // window 'online' → revalidate when offline
  public func didBecomeActive()                             // visibilitychange 'visible' → revalidate when offline
}
public protocol SignOutCoordinator: Sendable {
  @MainActor func copyAhead(of did: String) async -> OnboardingFacts?   // what this device's copy holds of an account not bound yet,
                                                            // for a launch to open on (§2.2 "Opening ahead"); nil: none that reads
  @MainActor func settleLocalClock() -> Bool                // store
  @MainActor func resetAfterSignOut(carryOn: Bool) async    // resetTrackers(forgetSnapshot) + resetSpaces(forgetCache) + resetLibraries (P10)
                                                            //   + device.settleSignOut;
                                                            // carryOn (another account signed in here) changes nothing there (02 §3.10):
                                                            // AuthSession.logout then calls switchStores(to: next)
  @MainActor func spacesNeedRefresh()                       // refreshSpaces after leaving offline, and where the
                                                            // server's capabilities changed for the account you're in
  // P9.1 (§2.2a; C-136). The web reloads for each of these; the app does it in process.
  @MainActor func flushPending() async -> ChangesLeft       // useAuth.changesLeft: flush (≤ 4 s), then countOps and countUnstored(active DID)
  @MainActor func unkeptChanges() async -> Int
  @MainActor func switchStores(to did: String) async        // rebind every per-account store to `did` (02's rebind; 11 C-197)
  @MainActor func deviceClock(of did: String) -> Bool       // deviceClockOf: that DID's snapshot holds a clock running only here
  @MainActor func forgetAccountOnDevice(_ did: String) async // its snapshot, check-in device keys and spaces cache (reminders of the
                                                            // account you're in kept)
}
public struct SignOutResult: Sendable, Equatable {
  public var ok: Bool
  public var reason: String?                                // "clock", "unkept"
  public var unkept = 0                                     // with "unkept": how many
  public var next: String? = nil                            // P9.1: the DID carried on as (logout only), else nil
}
```

**What the server can do is followed like the rest of the session**: where a
sign-in into the account you're in, or a check of it, brings other
`capabilities` than the last one, `spacesNeedRefresh()` runs once, as it does on
coming back online. A sign-in from before groups were on is made again with the
network there all along, so without this they stayed off until the next launch;
the web's page is loaded afresh by the trip.

The accounts in `AuthSession` (P9.1; the web's `useAuth`, §2.2a):
`changesLeft` (`ChangesLeft { pending, unkept }`, 02 §2.30) is none when signed
out. `switchAccount(did, leavePending:,
to:)`: `did` empty or the active one → `ok, same`; unless `leavePending`,
`changesLeft()` first, and a count left → `{ ok: false, reason:
.pending, pending: n, unkept }` (nothing moved); else `client.switchTo(did)`,
`accounts` re-read; not ok → that answer; ok → `hadSession` true and
`coordinator.switchStores(to: did)`; `to` is a same-origin path (`/` then
not `//`) for the router to open, else Home (11 C-197 lands the app).
`signOutAccount(did, discardClock:)`: the active one or empty → `ok:
false`; `deviceClock(of:)` and not `discardClock` → `{ ok: false, reason:
"clock" }`; else `client.signOutAccount(did)`,
`coordinator.forgetAccountOnDevice(did)`, `accounts` re-read, `ok`.
`forgetAccount(did, losing:)`: `coordinator.eraseAccountOnDevice(did, inUse:)`,
then `client.forgetAccount(did)`, then a deletion's flag. `logout` (signOutEverywhere): a second call less than
0.6 s (`AskedAgain.reading`) after one that answered `"clock"` does nothing (`ok` false, no reason: a double
tap can't have read the words, 00 C-275); else the clock settled,
`unkeptChanges()` more than `losing` → `{ ok: false, reason: "unkept",
unkept }`, nothing touched; `carryOn =
client.nextAccount() != nil` read first; `next = client.signOut()`;
`resetAfterSignOut(carryOn:)`; with a `next`,
`coordinator.switchStores(to: next)` (02 §3.10, C-127);
`hadSession = next != nil`; returns `{ ok: true, next }` (13 §12.10 reads
it). Reminders follow the account you're in (11 C-197; §3.9), as
every per-account module does, through 02's account-change hub (02
§3.10, C-129). The screens call `switchAccount`, `logout` and a
trip to a host only after the shell's `canLeave()` ask (11 §2.1,
I-79); `signOutAccount` and `forgetAccount` leave nothing you're
in, so they ask nothing (the web's `signOutOther`).

The 60 s discard-clock confirmation window and its toast text are the
store/screens spec's (`useAuth.js#signOutEverywhere`); `AuthSession.logout`
follows it exactly.

```swift
// Net/BFF/WriteAccess.swift (#166): oauth-client-backend.js#grantAllowsWrite and
// hooks/useWriteAccess.js#accessWords, plus the outcome of AuthSession.requestAccess.
/// true / false, or nil when the grant is unknown or the collection empty (JS `null`).
public func grantAllowsWrite(_ grants: BFFGrants?, _ collection: String?) -> Bool?
/// useWriteAccess.js#allowedFor (#176): false when any answer is false, else nil when any is nil, else true.
/// Every collection is asked (no early exit), in order. An empty list is true; callers guard it (AuthSession).
public func allowedFor(_ collections: [String], _ has: (String) -> Bool?) -> Bool?
public enum RequestAccessOutcome: Sendable, Hashable {
  case already                // nothing needed adding (no sheet shown)
  case granted                // the sheet came back with a new session for the same DID (grants re-read)
  case refused(String)        // the sheet came back with `error` and no session (another account: §2.4.2)
  case cancelled              // the person closed the sheet (nothing changes)
  case failed(XRPCError)      // step-up refused or unreachable; show AccessWords.words(for:)
}
public enum AccessWords {
  /// accessWords(e) by e.code, verbatim (U+2019). SCOPE_PENDING: min = max(1, ceil((retryAfter ?? 60) / 60)),
  /// "minute" when min == 1, else "minutes". Any other error (or none) → the default sentence.
  public static func words(for error: (any Error)?) -> String
}
```

`AuthSession.requestAccess(collections)`: `client.requestAccess` (a thrown
error → `.failed`, the non-`XRPCError` ones wrapped with `status: nil`);
`.already` → `.already`; `.authURL(url)` → `web.authenticate(url:
callback:)` (`WebAuthError.cancelled` → `.cancelled`; another throw →
`.failed(XRPCError(status: nil, code: nil, message: <its text>))`); then
`trip = CallbackQuery.read(url: callbackURL)` and ALWAYS
`client.completeSignIn(callbackURL:)` (it stores the new token, or re-checks
the old one, and re-reads `grants`); the outcome is `.granted` when
`trip.session` and `trip.did` are both non-empty, else `.refused(trip.error)`
when `trip.error` is non-empty, else `.failed(XRPCError(status: nil, code:
nil, message: ""))`. The web has no outcome to match (the page leaves and
comes back, and `initialize` step 9 drops the `?error=` once the old session
checks out, so the web never shows the other-account sentence); the session
state after the trip is the web's exactly (C-132). The sheet is the
sign-in's (`prefersEphemeralWebBrowserSession = false`), so the account's
server usually skips the password and shows only what is being added.
`AuthSession.hasWriteAccess(_:)` is `useWriteAccess`'s `allowed` (P10):
`list = collections.filter { !$0.isEmpty }`; `isAuthenticated &&
!list.isEmpty ? allowedFor(list) { grantAllowsWrite(grants, $0) } : false`,
over the client's `grants` read once (per NSID the answer
`client.hasWriteAccess` gives). The web
also takes a bare string; Swift passes `[nsid]`. `ask()`'s guard (an empty
list asks nothing and answers false) is the caller's, since
`requestAccess` sends what it is given: 14's library sheet model (14
§3.10) holds it, with `asking`, the error words (`AccessWords.words(for:)`)
and `retryAfter`. The caller is the Books and Films sheet (14
§2.11), which calls both; on `.granted` the sheet is still open, and what
it does next is 14's (the web comes back to the tracker's page with the
sheet closed, `returnPath`; C-132).

App target:

```swift
@MainActor final class ASWebAuthenticator: NSObject, WebAuthenticator, ASWebAuthenticationPresentationContextProviding {
  // @MainActor: the session and its presentation anchor are main-actor UI objects, and the
  // isolation makes the class Sendable (WebAuthenticator: Sendable) under Swift 6.
  // Keep a strong reference to the running ASWebAuthenticationSession until it completes.
  // ASWebAuthenticationSession(url:, callback: .https(host:path:) or .customScheme(scheme), completionHandler:)
  // (ASWebAuthenticationSession.Callback, iOS 17.4); the https kind needs the host as an associated
  // domain (webcredentials, unverified: §2.5, I-61)
  // prefersEphemeralWebBrowserSession = false; presentationContextProvider = key window
  // ASWebAuthenticationSessionError.canceledLogin → WebAuthError.cancelled
}
final class KeychainTokenStore: SessionTokenStore {
  // kSecClassGenericPassword, service "app.ethogram.bff-session", account = did; the active DID under account "active"
  // tokenDids: SecItemCopyMatching with kSecMatchLimitAll and kSecReturnAttributes, every account but "active"
  // kSecAttrAccessibleAfterFirstUnlock (App Intents and background refresh can read it while locked)
  // access group shared with any extension that makes authed calls (widgets / intents extension)
}
```

### 3.5 XRPC agent

```swift
public protocol RepoAgent: Sendable {
  func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue   // GET via proxy
  func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON
      // C-33: the same GET with key order kept (sample records, 05's flattenPaths):
      // OrderedJSON.parse(client.proxyCallData(.GET, …)), then its `data` member where proxyCall unwraps it
  func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue                       // POST via proxy
  func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue                       // { blob }
}
public struct XRPCAgent: RepoAgent {
  let client: BFFClient
  let did: String?        // nil: the active account (client.agent); set: every call `as did` (client.agent(as:), C-128)
}

public struct WriteOutput: Sendable, Equatable { public var uri: String?; public var cid: String? }
public struct GetRecordOutput: Sendable, Equatable { public var uri: String?; public var cid: String?; public var value: JSONObject? }
public struct ListedRecord: Sendable, Equatable { public var uri: String; public var cid: String?; public var value: JSONObject }
public struct ListRecordsOutput: Sendable, Equatable { public var records: [ListedRecord]; public var cursor: String? }
public struct SpaceListedRecord: Sendable, Equatable { public var collection: String?; public var rkey: String; public var cid: String?; public var value: JSONValue? }
public struct SpaceListRecordsOutput: Sendable, Equatable { public var records: [SpaceListedRecord]; public var cursor: String? }

public extension RepoAgent {
  // com.atproto.repo
  func createRecord(_ input: JSONObject) async throws -> WriteOutput
  func putRecord(repo: String, collection: String, rkey: String, record: JSONObject, swap: SwapRecord? = nil) async throws -> WriteOutput
      // enum SwapRecord { case version(String), absent }: `swapRecord` is the cid, or null (nothing there yet)
  func deleteRecord(repo: String, collection: String, rkey: String) async throws
  func getRecord(repo: String, collection: String, rkey: String) async throws -> GetRecordOutput
  func listRecords(repo: String, collection: String, limit: Int = 100, cursor: String? = nil) async throws -> ListRecordsOutput
  func describeRepo(repo: String) async throws -> [String]?          // collections
  // com.atproto.space
  func spacePutRecord(space: String, repo: String, collection: String, rkey: String, record: JSONObject) async throws -> JSONObject?
  func spaceDeleteRecord(space: String, repo: String, collection: String, rkey: String) async throws
  func spaceGetRecord(space: String, repo: String, collection: String, rkey: String) async throws -> JSONObject?
  func spaceListRecords(space: String, repo: String, collection: String, limit: Int = 100, cursor: String? = nil) async throws -> SpaceListRecordsOutput
  func listSpaces(limit: Int, cursor: String? = nil, type: String? = nil, authority: String? = nil) async throws -> (uris: [String], cursor: String?)
      // spaceType, spaceDid; each row's `space`
  func createSpace(_ input: JSONObject) async throws -> String?      // { spaceType, skey?, policy } → data.space
  func updateSpace(space: String, policy: JSONObject) async throws
  func deleteSpace(space: String) async throws
  func getSpace(space: String) async throws -> JSONObject?           // { space, policy }
  // com.atproto.memberspace
  func putMembers(space: String, _ members: [SpaceMember]) async throws
  func removeMembers(space: String, dids: [String]) async throws
  func listMembers(space: String, limit: Int = 100, cursor: String? = nil) async throws -> (members: [SpaceMember], cursor: String?)
  // No app.bsky reads through the proxy: the web agent's `app.bsky.actor.getProfile` has no caller
  // and would need an `rpc:` grant the base scope doesn't ask for (#166, §1.1); profiles come from
  // PublicAppView (§3.7). The old getProfileViaProxy is removed.
}
public struct SpaceMember: Sendable, Equatable, Codable { public var did: String; public var read: Bool; public var write: Bool }
```

`putRecord` alone takes `swap:`, and a check-in occurrence's put is its one
caller (02 §2.19, I-122); `deleteRecord` takes none and nothing sends
`swapCommit`. 14's `LibraryService` (P10, D-31) names the version each of its
puts and deletes replaces too, but it sends its
creates, puts and deletes through `procedure` with the lexicon's input
(`swapRecord` only when it has one), and reads its records through
`query("com.atproto.repo.listRecords", …)`, so the JS's reads of the
answers (an empty `uri` or `cid` as none, a row kept only with a `uri`
and an object `value`) carry over as they are (14 §3.8). The typed
`putRecord` and `deleteRecord` stay as they are.

Test double: `FakeRepoAgent` (an in-memory repo per collection with TID-ish
ordering and cursors, scripted errors) in the test support target.

### 3.5a The account's own public records (C-330)

The web's `src/services/ownRepo.js`, `oauth-client-backend.js#ownReads` and
`#_sessionStands` at `c8fe5884`. Its rules and their reasons are in
`docs/design/data-map.md`; what the app does:

```swift
extension BFFClient {
  private(set) var pds: String?                         // `/oauth/session`'s `pds`, an https origin (http on this machine); never kept on the device
  func ownReads(of did: String) -> any RepoAgent        // an OwnRepoReader, else agent(as: did)
  func sessionStands(_ did: String, readAt host: String, since token: String) async -> Bool   // `token`: the one the load began with
}
final class OwnRepoReader: RepoAgent { let stands: @Sendable () async -> Bool }   // one load's, or one listing's
```

- It answers `com.atproto.repo.listRecords` and `getRecord` of its own account's
  repo by a plain GET to the host, with no token and no header of ours (10
  seconds without a byte, 40 in all), and hands everything else to
  `agent(as:)`. No write, no space and no part ever goes by it.
- Believed: a page whose every row is of the collection asked for and holds a
  value, the very record asked for, and the host's own word that a record isn't
  there (`isRecordNotFound`, C-250). Anything else is asked of the backend, and
  so is the rest of that load. Where neither answers it is a failed read.
- The records come as they were written. Other people's are cut to what the app
  shows (`JSONValue.foreign`); these never are: the next edit would write them
  back cut.
- No reader while the host isn't known, while offline (the first call through
  the backend is what ends that), while the session is over or has nothing
  behind it, or for another account than the one that is open.
- Each question asks first whether the app is still in that account; one it left
  throws `notAuthenticated`.
- `sessionStands`: false once the session was refused, the account deleted or
  left, or its host is another one than the one read. No answer is true.
- `listInRanges`: that the host's cursors are its keys is proved page by page and
  never assumed (the first page full, in order and its cursor its last key;
  every range's end the next one's first row). In any doubt nothing read that
  way is kept, and the list is walked. Never through the backend.

`LiveStoreServices.forOneLoad` gives a load one reader for all of its reads; a
connection's source, its preview and a library are each a listing of its own.

### 3.6 AppView (PostgREST)

```swift
public enum PostgRESTCount: String, Sendable { case exact }
public struct PostgRESTQuery: Sendable, Equatable {
  public let table: String
  public init(_ table: String)
  public func select(_ columns: String = "*", count: PostgRESTCount? = nil, head: Bool = false) -> Self
  public func eq(_ column: String, _ value: String) -> Self
  public func gt(_ column: String, _ value: String) -> Self
  public func gte(_ column: String, _ value: String) -> Self
  public func lt(_ column: String, _ value: String) -> Self
  public func lte(_ column: String, _ value: String) -> Self
  public func ilike(_ column: String, _ pattern: String) -> Self
  public func `in`(_ column: String, _ values: [String]) -> Self        // de-dupe; quote values containing , ( )
  public func not(_ column: String, _ op: String, _ value: String) -> Self
  public func or(_ filters: String) -> Self
  public func order(_ column: String, ascending: Bool = true) -> Self    // appends ",col.dir"
  public func limit(_ n: Int) -> Self
  public func maybeSingle() -> Self
  public var queryString: String { get }                                 // form-encoded, param order as built
  public var method: HTTPMethod { get }                                  // HEAD when head
  // Storage note: keep the params as `[QueryParam]` (`struct QueryParam: Sendable, Equatable { var name: String; var value: String }`),
  // NOT `[(String, String)]`: tuples are not Equatable, so `Equatable` would not synthesize. `select`, `order`
  // and `limit` REPLACE their key in place (postgrest-js `searchParams.set`, keeping the key's first position;
  // `order` appends ",col.dir" to the existing value); every filter APPENDS a new pair (`searchParams.append`).
}
public struct PostgRESTError: Error, Sendable, Equatable { public var code: String; public var message: String; public var details: String?; public var hint: String? }
public struct PostgRESTResponse: Sendable {
  public var data: JSONValue?      // array, object (maybeSingle), or nil
  public var error: PostgRESTError?
  public var count: Int?
  public var status: Int            // 0 = transport failure
  public var rows: [JSONObject] { get }   // data as an array of objects, [] otherwise
}
public struct AppViewClient: Sendable {
  public init?(config: AppConfig, transport: any HTTPTransport)          // nil when not configured (supabase === null)
  public func execute(_ q: PostgRESTQuery) async -> PostgRESTResponse    // never throws; retries GET/HEAD per §2.6
}
```

Services hold `AppViewClient?`; `nil` is the dark AppView.

### 3.7 Public hosts and identity

```swift
public struct HostSettings: Sendable {        // appViewService.js + plcDirectoryService.js
  public static let defaultAppView = "https://public.api.bsky.app"
  public static let defaultPLC = "https://plc.directory"
  public static let peopleSearch = "https://typeahead.waow.tech"
  public static let appViewKey = "tracker-appview-url"
  public static let plcKey = "tracker-plc-directory-url"
  public static let appViewProxyHeader = "did:web:api.bsky.app#bsky_appview"
  public init(kv: any KeyValueStore)
  public func appViewURL() -> String
  public func setAppViewURL(_ url: String?)
  public func peopleSearchHosts() -> [String]
  public func plcDirectoryURL() -> String
  public func setPLCDirectoryURL(_ url: String?)
  public func xrpcURL(_ method: String, _ params: QueryItems = [], at base: String? = nil) -> URL      // buildXrpcUrl
  public func plcURL(did: String, subPath: String = "") -> URL                 // buildPlcDirectoryUrl
}
public struct PublicAppView: Sendable {
  public init(hosts: HostSettings, transport: any HTTPTransport)
  public func get(_ method: String, _ params: QueryItems, at base: String? = nil, timeout: TimeInterval? = nil) async throws -> (status: Int, json: JSONValue?)
  public func getProfiles(rawQuery: String) async throws -> (status: Int, json: JSONValue?)  // repeated actors=
}
public struct DidResolution: Sendable, Equatable { public var did: String; public var pdsEndpoint: String; public var didDoc: JSONObject }
public struct PdsRecord: Sendable, Equatable { public var did: String; public var pdsEndpoint: String; public var uri: String; public var cid: String?; public var value: JSONObject }
public struct HTTPStatusError: Error, Sendable, Equatable { public var status: Int?; public var message: String }   // err.status in JS
public actor IdentityResolver {                  // didResolver.js
  public init(hosts: HostSettings, transport: any HTTPTransport)
  public func resolveDidToHandle(_ did: String?) async -> String?          // cached forever, failures cached as nil
  public func resolveHandleToDid(_ handle: String) async throws -> String?
  public func fetchFromPlcDirectory(_ did: String, subPath: String = "") async throws -> JSONObject
  public func fetchDidDocument(_ did: String) async throws -> JSONObject
  public nonisolated static func extractPdsEndpoint(_ doc: JSONObject?) -> String?
  public func resolvePdsEndpoint(_ handleOrDid: String) async throws -> DidResolution
  public func getRecordFromPds(_ handleOrDid: String, collection: String, rkey: String) async throws -> PdsRecord
  public func listRecordsFromPds(pdsEndpoint: String, did: String, collection: String, cursor: String? = nil, limit: Int = 100) async throws -> JSONObject
}

// Services/IdentityService.swift (P9.1): services/identityService.js (§1.23; rules §2.2a "The sign-in lookup").
// The pure half (normalize, identityFromProfile, hostLabelForPds, hostFromResourceMeta, the words, the two
// errors IdentityNotFound and IdentityLookupFailed) is 11's TrackerKit `SignInIdentity` (C-196).
public struct AccountProfile: Sendable, Hashable { public var handle: String?; public var displayName: String?; public var avatar: String? }
public struct IdentityService: Sendable {
  public static let profileTimeout: TimeInterval = 8     // PROFILE_TIMEOUT_MS
  public static let hostTimeout: TimeInterval = 4        // HOST_TIMEOUT_MS
  public init(hosts: HostSettings, transport: any HTTPTransport)
  /// Throws IdentityNotFound, IdentityLookupFailed, or CancellationError (the JS abort).
  public func resolveSignInIdentity(_ input: String) async throws -> SignInIdentity
  /// The account's server's name for the button, or nil; throws only CancellationError.
  public func resolveSignInHost(_ did: String) async throws -> String?
  /// At most 25 DIDs, one getProfiles; never throws (a failure → [:]); cancellation → [:].
  public func loadAccountProfiles(_ dids: [String]) async -> [String: AccountProfile]
}
```

The JS `{ signal }` is Swift task cancellation: `IdentityLookup` (11
§11.3) cancels the task it started, and a cancelled lookup throws
`CancellationError` where the JS rejects with the abort. Each fetch keeps its
own timeout (`HTTPRequest.timeout`: 8 s for `getProfile` and
`resolveHandle`, 4 s for a did:web document and the protected-resource
metadata); the PLC read has none of its own, as on the web. URLs are built
as the JS builds them: `HostSettings.xrpcURL` (form encoding, so
`actor=did%3Aplc%3Azzz`), `plcURL(did:)` (`encodeURIComponent`),
`getProfiles` with one `actors=` per DID, form encoded.

### 3.8 Services

All are `Sendable` structs (no mutable state) except where an actor is named.

```swift
// Built in K1.2 (01 owns them; 00 §4, §5): Model/Collections.swift `trackerNS`, `singletonRkey`,
// `TrackerCollection` (one case per key of §2.8.1; `.nsid`, `.isSpaceOnly`, `appCollections`),
// `substrate.collection.nsid`, `Substrate.order`; Util/AtURI.swift `buildAtUri(did:collection:rkey:)`;
// `JSCalendar.dayKey(_:)` (todayLocalDate); Model/RecordOrder.swift free `byNewest`, `byEntryTime`,
// `byOccurrence` and `Array.stableSorted(by:)`; Model/RecordBuilders.swift `RecordBuilders.serviceTracker`,
// `updatedTracker`, `numberEntry`, `appendedEntry(AppendEntryInput)`, `stripLinkedDone`,
// `toggledMilestones`, `projectPercent(_: TrackerValue?, resolveDone: ((Milestone) -> Bool?)?)`.
// TrackerService is the network half over them (C-29).

// TrackerService.swift
public struct TrackerService: Sendable {
  public init(agent: any RepoAgent, ids: any IDSource, clock: any StoreClock)
  public func createTracker(did: String, substrate: Substrate, fields: JSONObject) async throws -> RepoRecord
      // a whole record, nothing to remove, so a JSONObject; updateTracker's RecordPatch carries removals (settled by the fold)
  public func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord]
  public func loadAllTrackers(did: String, onError: (@Sendable (Substrate, Error) -> [RepoRecord])? = nil) async -> [RepoRecord]
  public func loadFolders(did: String) async throws -> [RepoRecord]
  public func loadOwnCollection(did: String, collection: String) async throws -> [RepoRecord]   // unsorted
  public func loadChallenges(did: String) async throws -> [RepoRecord]       // + participations, follows, likes, blocks,
  public func loadParticipations(did: String) async throws -> [RepoRecord]   //   dashboards, widgets: byNewest
  public func loadFollows(did: String) async throws -> [RepoRecord]
  public func loadLikes(did: String) async throws -> [RepoRecord]
  public func loadBlocks(did: String) async throws -> [RepoRecord]
  public func loadDashboards(did: String) async throws -> [RepoRecord]
  public func loadDashboardWidgets(did: String) async throws -> [RepoRecord]
  public func loadSingleton(did: String, collection: String) async throws -> RepoRecord?       // nil = absent
  public func loadCheckinRecords(did: String) async throws -> [RepoRecord]                     // byOccurrence
  public func loadBskyProfileRecord(did: String) async throws -> JSONObject?                   // nil = there is none
  public func updateTracker(did: String, substrate: Substrate, rkey: String, patch: RecordPatch) async throws -> RepoRecord
  public func deleteTracker(did: String, substrate: Substrate, rkey: String) async throws
  public func logNumber(did: String, trackerUri: String, date: String, value: Int, note: String?,
                        visibility: TrackerVisibility = .unlisted) async throws -> RepoRecord         // RecordBuilders.numberEntry
  public func appendEntry(did: String, _ input: RecordBuilders.AppendEntryInput) async throws -> RepoRecord  // RecordBuilders.appendedEntry
  public func loadEntries(did: String, trackerUri: String) async throws -> [RepoRecord]
  public func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]]
  public func deleteEntry(did: String, rkey: String) async throws
  public func deleteEntryForDate(did: String, trackerUri: String, date: String) async throws
  public func mutateProject(did: String, rkey: String, space: String? = nil,
                            _ mutator: @escaping @Sendable (inout TrackerValue) -> Void) async throws -> RepoRecord
      // C-29: JS `mutator(value) || value` (a mutator that edits in place or returns a new value);
      // @escaping: it is captured by ProjectWriteChain.run
  public func toggleMilestone(did: String, rkey: String, milestoneId: String, space: String? = nil) async throws -> RepoRecord
}
// ONE module-global chain (JS `_projectWriteChain`). An actor alone does NOT serialize:
// it is re-entrant at every `await`, so a plain `func run(op) { try await op() }`
// interleaves two runs (verified with swiftc 6.4.1: a-read, b-read, b-write, a-write).
// Chain each run on the previous run's task instead; a failed run never breaks the chain.
actor ProjectWriteChain {
  static let shared = ProjectWriteChain()
  private var tail: Task<Void, Never>? = nil
  func run<T: Sendable>(_ op: @escaping @Sendable () async throws -> T) async throws -> T {
    let previous = tail
    let task = Task { () async throws -> T in
      await previous?.value          // wait for the run before this one (its outcome ignored)
      return try await op()
    }
    tail = Task { _ = try? await task.value }
    return try await task.value
  }
}
// (compiled with -swift-version 6 -strict-concurrency=complete on Linux; two concurrent runs log a-read, a-write, b-read, b-write)

// SpaceService.swift
public enum SpaceProbeReason: String, Sendable { case backend, pds }
public struct SpaceProbe: Sendable, Equatable { public var supported: Bool; public var reason: SpaceProbeReason?; public var error: XRPCError? }
public final class SpaceSupportCache: Sendable {   // Mutex; memory + kv "tracker-spaces-support-<did>" {v, at}
  public init(kv: any KeyValueStore, now: @escaping @Sendable () -> Date)
  public func cached(_ did: String) -> Bool?; public func reset(_ did: String)
  var resets: Int; func store(_ served: Bool, of did: String, asked resets: Int)   // the web's _supportGen: dropped when one was forgotten since
}
public struct SpaceService: Sendable {
  public init(agent: any RepoAgent, client: BFFClient, cache: SpaceSupportCache, ids: any IDSource, clock: any StoreClock)
  public func of(_ did: String?) -> SpaceService   // the same service as one account, whichever the app is in; nil: nobody is signed in
  public func probeSupport(capabilities: BFFCapabilities, hasAgent: Bool, did: String, force: Bool = false) async -> SpaceProbe
  public func probeSupport(did: String, force: Bool = false) async -> SpaceProbe   // by the sign-in's own capabilities
  public func resetSupportCache(of did: String)
  public func listSpaces(_ type: SpaceType, authority: String? = nil) async throws -> [String]
  public func listSpaces(nsid: String, authority: String? = nil) async throws -> [String]   // a type of another app's (§2.8.17)
  public func ownSpaces(did: String) async throws -> [String]                      // both listings; one that fails fails both
  public func getSpace(_ space: String) async throws -> JSONObject?
  public func createSpace(type: String, skey: String? = nil, policy: JSONObject = SpacePolicy.member()) async throws -> String?
  public func updateSpace(_ space: String, policy: JSONObject) async throws
  public func deleteSpace(_ space: String) async throws
  public func ensurePersonalSpace(did: String) async throws -> String
  public func writeSpaceDescriptor(did: String, space: String, name: String?, description: String?, rkey: String? = nil) async throws -> (rkey: String, value: JSONObject)
  public func loadSpaceLabel(_ space: String) async throws -> String?
  public func listMembers(_ space: String) async throws -> [SpaceMember]
  public func putMembers(_ space: String, _ members: [SpaceMember]) async throws
  public func putMember(_ space: String, did: String, read: Bool = true, write: Bool = true) async throws
  public func removeMember(_ space: String, did: String) async throws
  public func readPublishedMembers(_ space: String) async throws -> [SpaceMember]?   // nil: none published; a partial answer throws
  public func putSpaceRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws -> JSONObject?
  public func deleteSpaceRecord(space: String, did: String, collection: String, rkey: String) async throws
  public func getSpaceRecord(space: String, did: String, collection: String, rkey: String) async throws -> JSONObject?
  public func listSpaceRecords(space: String, did: String, collection: String) async throws -> [SpaceRecord]
  public func readAcrossMembers(space: String, collections: [String], dids: [String]? = nil) async throws -> SpaceReadResult
  public static func isOwnSpace(_ spaceUri: String, did: String) -> Bool
  public func loadSpaceTrackers(did: String, space: String, onError: (@Sendable (Substrate, Error) -> [RepoRecord])? = nil) async -> [RepoRecord]
  public func loadSpaceEntriesByTracker(did: String, space: String) async throws -> [String: [RepoRecord]]
  public func loadSpaceFolders(did: String, space: String) async throws -> [RepoRecord]
  public func loadSpaceBundle(did: String, space: String) async -> SpaceBundle   // 02-store's type; failed as an ordered, de-duplicated [String];
                                                                                  // + parts, folderParts (P8.3, P8.4; personal space only, §2.8.2; C-131)
  public func loadSpaceChallengeField(space: String, substrate: String) async throws -> SpaceChallengeField
}
public struct SpaceRecord: Sendable, Equatable, Codable { public var uri: String; public var cid: String?; public var rkey: String; public var did: String; public var space: String; public var collection: String; public var value: JSONValue? }
public struct SpaceReadRecord: Sendable, Equatable, Codable { public var did: String; public var collection: String; public var rkey: String; public var cid: String?; public var uri: String; public var value: JSONValue? }
public struct SpaceReadResult: Sendable, Equatable, Codable { public var space: String?; public var records: [SpaceReadRecord]; public var members: [String]; public var partial: Bool; public var failures: [Failure]
  public struct Failure: Sendable, Equatable, Codable { public var did: String; public var collection: String?; public var error: String } }
public struct SpaceChallengeField: Sendable, Equatable { public var participants: [SpaceReadRecord]; public var trackers: [SpaceReadRecord]; public var entriesByTracker: [String: [SpaceReadRecord]]; public var partial: Bool; public var members: [String] }
func doesntKnowSpaces(_ error: any Error) -> Bool   // a name (MethodNotImplemented, XRPCNotSupported, NotImplemented) or words; never a status (C-264)

// AtGroupService.swift (§2.8.17), one account's
public struct AtGroupService: Sendable {
  public init(did: String, client: BFFClient, spaces: SpaceService, db: AppViewClient?, ids: any IDSource, clock: any StoreClock)
  // as the person
  public func myGroups() async throws -> [String]
  public func ensureInbox() async throws
  public func invites() async throws -> (invites: [AtGroupInvite], isPartial: Bool)
  public func profile(_ group: String) async throws -> AtGroupProfile
  public func roster(_ group: String) async throws -> AtGroupRoster
  public func rosterForYou(_ group: String) async throws -> AtGroupRoster                 // the group's own repo and my confirmation (00 C-331)
  public func ownRoster(_ group: String) async throws -> AtGroupRoster                    // the group's own repo: who confirmed isn't known
  public func requestJoin(_ group: String, message: String? = nil, invite: String? = nil) async throws -> AtGroupJoinOutcome
  public func cancelJoinRequest(_ group: String) async throws
  public func myJoinRequest(_ group: String) async -> AtGroupWaiting                      // waiting, gone, unknown
  public func confirmMembership(_ group: String) async throws
  public func removeConfirmation(_ group: String) async throws
  public func leave(_ group: String) async throws
  public func createGroup(handle: String, displayName: String, description: String? = nil, joinPolicy: AtGroupJoinPolicy? = nil,
                          metaPublicRead: Bool = true) async throws -> String?
  public func declineInvite(_ group: String) async throws
  public func hostInvites() async -> [AtGroupInvite]?                                     // nil: not known
  public func invitesSent(_ group: String) async throws -> [AtGroupSentInvite]
  public func detail(_ group: String) async -> AtGroupDetail?                             // nil: not known
  public func deleteGroup(_ group: String) async throws
  public func host() async throws -> AtGroupHost?
  public func resolve(_ group: String) async throws -> AtGroupIdentity
  public func session(_ group: String) async throws -> AtGroupSession
  public func signOut(_ group: String) async throws
  // as the group
  public func saveAbout(_ group: String, _ prev: AtGroupProfile.About?, _ patch: AtGroupAboutPatch) async throws -> JSONObject
  public func saveJoinPolicy(_ group: String, _ policy: AtGroupJoinPolicy, others: JSONObject = [:]) async throws
  public func uploadAvatar(_ group: String, _ image: any PreparedImage) async throws -> JSONValue
  public func joinRequests(_ group: String, mayGoOn: @Sendable () async -> Bool = { true }) async throws -> [AtGroupRequest]
  public func denyJoinRequest(_ group: String, member: String) async throws
  @discardableResult public func putMembership(_ group: String, member: String, roles: [String], createdAt: String? = nil, others: JSONObject = [:]) async throws -> [String]
  public func removeMembership(_ group: String, member: String) async throws
  @discardableResult public func sendInvite(_ group: String, to invitee: String, message: String? = nil) async throws -> String?
  public func revokeInvite(_ group: String, uri: String) async throws
  @discardableResult public func putRole(_ group: String, id: String, _ draft: AtGroupRoleDraft, others: JSONObject = [:]) async throws -> JSONObject
  public func deleteRole(_ group: String, id: String) async throws
  @discardableResult public func putRule(_ group: String, _ draft: AtGroupRuleDraft, rkey: String? = nil, others: JSONObject = [:]) async throws -> (rkey: String, record: JSONObject)
  public func deleteRule(_ group: String, rkey: String) async throws
  public func createTrackerSpace(_ group: String) async throws -> String?
  public func policy(_ group: String, space: String) async throws -> AtGroupPolicy?
  public func setPolicy(_ group: String, space: String, _ policy: AtGroupPolicy) async throws
  public func isListed(_ group: String) async throws -> Bool
  public func setListed(_ group: String, _ listed: Bool) async throws
  // as nobody
  public func declaredGroups(limit: Int = 40) async throws -> [AtGroupDeclared]?          // nil: no AppView
}

// AtGroupPictures.swift (C-293)
public actor AtGroupPictures {
  public init(client: BFFClient, clock: any StoreClock)
  public func picture(of group: String, cid: String?, as did: String) async -> AtGroupPicture?
  public func clear(did: String)
}

// ConnectionService.swift
public struct ConnectionService: Sendable {
  public static let page = 100, defaultMaxPages = 40
  public init(agent: any RepoAgent)
  public func listForeignRecords(did: String, collection: String?, maxPages: Int = 40) async throws -> (records: [JSONValue], capped: Bool)
  public func listRepoCollections(did: String) async -> [String]?
  public func previewConnection(did: String, connection: ConnectionConfig, scale: Int = 0) async throws -> ConnectionPreview   // 01's lens (00 §5: no JSONObject where a lens exists)
  public func fetchSampleFields(did: String, collection: String?) async -> SampleFields
}
public struct ConnectionPreview: Sendable, Hashable { public var records: Int; public var entries: [SyntheticEntry]; public var capped: Bool }   // 00 §3.7; 05's SyntheticEntry
public struct SampleFields: Sendable, Hashable { public var sample: OrderedJSON?; public var fields: [SamplePath]; public var count: Int? }   // 05's SamplePath {path, preview}; sample read with queryOrdered (C-33)

// PostService.swift
public struct Mention: Sendable, Hashable, Codable { public var did: String; public var handle: String }
public struct PostResult: Sendable, Hashable { public var uri: String; public var cid: String?; public var rkey: String }
public struct ComposedPost: Sendable, Hashable { public var message: String; public var mentions: [Mention]   // 00 §3.7 (C-6)
    public var embed: JSONObject?; public var ogImageUrl: URL?; public var langs: [String]?
    public var rkey: String? }                                                                                 // nil: a new TID
public struct PostService: Sendable {
  public static let collection = "app.bsky.feed.post", maxThumbBytes = 976 * 1024, thumbWait: Duration = .seconds(5)
  public init(agent: any RepoAgent, transport: any HTTPTransport, ids: any IDSource, clock: any StoreClock)
  public func createBskyPost(did: String, text: String, facets: [JSONValue]? = nil, embed: JSONObject? = nil, langs: [String]? = nil,
                             rkey: String? = nil) async throws -> PostResult
  public func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult   // C-6: StoreServices' shape
}

// BskyService.swift
public struct ActorSummary: Sendable, Equatable, Codable { public var did: String; public var handle: String; public var displayName: String; public var avatar: String }
public struct BskyProfile: Sendable, Equatable, Codable { public var did: String; public var handle: String; public var displayName: String; public var avatar: String; public var description: String }
public struct BskyService: Sendable {
  public init(appView: PublicAppView, now: @escaping @Sendable () -> Date = { Date() })   // now: how long a host that failed is left out
  public func searchActorsTypeahead(_ query: String?, limit: Int = 8, onError: ReadErrorHandler? = nil) async -> [ActorSummary]   // onError: HTTPStatusError(status, "HTTP <status>") or the transport error
  public func getProfiles(_ dids: [String?]) async -> OrderedProfiles     // ordered map did → BskyProfile (response order)
}
public struct OrderedProfiles: Sendable, Equatable { public var order: [String]; public var byDid: [String: BskyProfile]; public subscript(did: String) -> BskyProfile? { get } }

// FriendsService.swift
public struct FriendsService: Sendable {
  public static let inChunk = 50
  public init(appView: PublicAppView, db: AppViewClient?)
  public func loadBskyFollows(did: String?, max: Int = 200) async -> (follows: [ActorSummary], answered: Bool)
  public func loadPublicTrackerNames(_ dids: [String]) async -> (byDid: [String: [(name: String, createdAt: String?)]], answered: Bool)
}

// FeedService.swift
public struct FeedItem: Sendable, Hashable, Codable, Identifiable { /* every key of §2.8.7, JS names; value/goal/rating/fields/fieldSchema/images as JSONValue */ }
// 06 owns FeedItem (00 §5). Since Phase 8 enrichEntries also sets the optional dimension, unitOverride,
// entryMode, sport and route (String? each, absent → nil; §2.8.7), and `fields` is already the
// broadcast subset (06 feedItem.broadcastItemFields), so 06's FeedItem must carry all five.
public struct Relationship: Sendable, Equatable { public var viewerFollowsOwner: Bool?; public var ownerFollowsViewer: Bool? }
public struct ThreadComment: Sendable, Equatable, Codable { public var uri: String; public var did: String; public var handle: String?; public var text: String?; public var createdAt: String? }
public struct EngagementCounts: Sendable, Equatable { public var likeCount: Int; public var likedByMe: Bool; public var comments: [ThreadComment] }   // 00 §5 (was Engagement)
public struct BlockEdges: Sendable, Hashable { public var outgoing: Set<String>; public var incoming: Set<String>
  public init(outgoing: Set<String> = [], incoming: Set<String> = []) }
public struct FeedService: Sendable {
  public static let subjectCollection = "app.ethogram.entry"
  public init(db: AppViewClient?, bsky: BskyService, levels: LevelingService, levelCache: UserLevelCache)
  public func loadBlockEdges(viewerDid: String?, onError: ReadErrorHandler? = nil) async -> BlockEdges
  public func loadBlockExclusion(viewerDid: String?, extra: [String] = [], localOutgoing: Bool = false, onError: ReadErrorHandler? = nil) async -> Set<String>
  public func loadRelationship(viewerDid: String?, ownerDid: String?) async -> Relationship
  public func loadGlobalFeed(viewerDid: String?, blockedDids: [String] = [], localOutgoing: Bool = false, limit: Int = 40, before: String? = nil, onError: ReadErrorHandler? = nil) async -> [FeedItem]
  public func loadFollowingFeed(did: String?, followees: [String]? = nil, blockedDids: [String] = [], localOutgoing: Bool = false, limit: Int = 40, before: String? = nil, onError: ReadErrorHandler? = nil) async -> (items: [FeedItem], followingCount: Int)
  public func loadUserFeed(did: String?, viewerDid: String?, blockedDids: [String] = [], localOutgoing: Bool = false, limit: Int = 30, before: String? = nil, onError: ReadErrorHandler? = nil) async -> [FeedItem]
  public func loadSupporterSet(_ dids: [String?]) async -> Set<String>
  public func loadFollowingDids(_ did: String?, onError: ReadErrorHandler? = nil) async -> [String]
  public func loadFollowerDids(_ did: String?, limit: Int = 200, onError: ReadErrorHandler? = nil) async -> [String]
  public func loadPublicTrackers(_ did: String?, limit: Int = 30, onError: ReadErrorHandler? = nil) async -> [DiscoveryRow]
  public func loadFollowCounts(_ did: String?, onError: ReadErrorHandler? = nil) async -> (followers: Int, following: Int)
  public func loadEngagement(subjectUri: String?, viewerDid: String?, blockedDids: [String] = [], localOutgoing: Bool = false, onError: ReadErrorHandler? = nil) async -> EngagementCounts
  func enrichEntries(_ rows: [JSONObject], viewerDid: String?, exclude: Set<String>) async -> [FeedItem]
  // Internal composition: the feeds, loadEngagement and NotificationService read the blocks through
  // `func blockEdgesRead(viewerDid:) async -> (BlockEdges, (any Error)?)` and check the returned error,
  // never a flag a closure sets; the public onError forms wrap it.
}
// The caller's block inputs (hooks/useOwnRecords.js#ownBlockRead): the store's own blocks, and
// localOutgoing only once ownRecordsState(store, online) == .known (05). A @MainActor read of the store,
// so it lives with the store (owner 02), not in this file:
//   func ownBlockRead() -> (blockedDids: [String], localOutgoing: Bool)
public actor UserLevelCache {          // hooks/useUserLevel.js module cache
  public func prime(_ levels: [String: UserLevel]) async    // returns once the screens' copy has them (00 C-38)
  public func cached(_ did: String) -> UserLevel?? // .none = unknown, .some(nil) = known none
  public func level(for did: String, loader: LevelingService) async -> UserLevel?
  // JS parity (hooks/useUserLevel.js): prime() sets only the DIDs present in the map (a DID with
  // no level row stays unknown); level(for:) caches what loadLevel answered (a level, or nil for
  // no indexed activity) for the process lifetime, but NEVER a failed read (loadLevel's onError
  // fired): that DID stays unknown, so the chip's Try again, its next appearance and coming back
  // online read it again. Not loaded at all when the AppView is dark (returns nil without caching).
  // (Corrected 2026-12-16: the earlier text said a failed read was cached; the JS never did.)
}

// ChallengeService.swift
public struct StandingRow: Sendable, Equatable, Codable { public var participantDid: String; public var participantHandle: String?; public var total: Double?; public var daysLogged: Int; public var rankBy: String }   // CodingKeys snake_case
public struct StandingsAnswer: Sendable, Equatable { public var rows: [StandingRow] = []; public var of = 0; public var place: Int?; public var answered = false; public var failed = false }
public struct OpenChallenge: Sendable, Equatable { public var uri: String; public var did: String; public var handle: String; public var value: JSONObject; public var joined: Int }
public struct ChallengeService: Sendable {
  public static let maxInList = 100
  public static let columns = "uri,did,handle,name,start_date,end_date,visibility,record"
  public init(db: AppViewClient?)
  public var readsConfigured: Bool { db != nil }
  public func loadChallengeStandings(_ uri: String?, viewerDid: String? = nil, least: Bool = false, limit: Int = 200) async -> StandingsAnswer
  public func countChallengePeople(_ uri: String?) async -> (count: Int?, answered: Bool, failed: Bool)
  public func loadOpenChallenges(exclude: [String] = [], blocked: Set<String>? = nil, viewerDid: String? = nil, limit: Int = 6, page: Int = 24, now: Date) async -> (items: [OpenChallenge], answered: Bool, failed: Bool)   // now: no default (C-31)
  public func firstFollowedIn(_ uri: String?, dids: [String]) async -> String?
}

// DiscoveryService.swift
public struct DiscoveryRow: Sendable, Equatable, Codable {          // CodingKeys: save_count, created_at
  public var uri: String; public var did: String; public var handle: String?; public var kind: String?
  public var name: String?; public var description: String?; public var icon: String?; public var unit: String?
  public var saveCount: Int; public var createdAt: String?; public var record: JSONObject?
}
public enum DiscoverySort: String, Sendable { case popular, recent }
public struct DiscoveryService: Sendable {
  public init(db: AppViewClient?)
  public var isConfigured: Bool { db != nil }
  public func loadDiscoverTrackers(kind: String = "all", search: String = "", sort: DiscoverySort = .popular, limit: Int = 60) async throws -> (configured: Bool, items: [DiscoveryRow])
  public func loadTrackerSavers(_ uri: String?, limit: Int = 12) async throws -> [JSONObject]   // did, handle, created_at
}

// LevelingService.swift
public struct UserLevel: Sendable, Equatable, Codable { public var did: String; public var handle: String?; public var xp: Int; public var equippedBadge: String }
public struct LevelingService: Sendable {
  public static let columns = "did,handle,xp,equipped_badge"
  public init(db: AppViewClient?)
  public func loadLevel(_ did: String?, onError: ReadErrorHandler? = nil) async -> UserLevel?
  public func loadLevels(_ dids: [String?]) async -> [String: UserLevel]
  public func loadLeaderboard(limit: Int = 50, onError: ReadErrorHandler? = nil) async -> [UserLevel]
  static func toLevel(_ row: JSONObject?) -> UserLevel?
}

// NotificationService.swift
public struct NotificationService: Sendable {
  public init(db: AppViewClient?, feed: FeedService)
  public func loadNotificationsResult(did: String?, limit: Int = 50, blockedDids: [String] = [], localOutgoing: Bool) async -> (ok: Bool, items: [JSONObject])   // no default: the caller passes ownBlockRead()'s
  public func loadNotifications(did: String?, limit: Int = 50, blockedDids: [String] = [], localOutgoing: Bool) async -> [JSONObject]
}

// ReferralService.swift
public struct ReferralTier: Sendable, Equatable { public var min: Int; public var name: String }
public struct ReferralReward: Sendable, Equatable { public var at: Int; public var reward: String }
public struct ReferralPerks: Sendable, Equatable { public var count: Int; public var xp: Int; public var premiumSchemes: Bool; public var supporter: Bool; public var tier: String? }
public enum ReferralLadder {
  public static let xpPerReferral = 100, premiumSchemesAt = 3, supporterAt = 10
  public static let tiers: [ReferralTier]                 // Friend 1, Advocate 3, Ambassador 10, Champion 25
  public static func tier(_ count: Int) -> String?
  public static func nextReward(_ count: Int) -> ReferralReward?
  public static func perks(_ count: Int) -> ReferralPerks
}
public struct ReferralService: Sendable {
  public static let pendingRefKey = "tracker-pending-ref"
  public init(db: AppViewClient?, kv: any KeyValueStore, webAppURL: URL?)
  public func loadReferralCount(_ did: String?) async -> Int
  public func readReferralCount(_ did: String?) async -> Int?
  public func loadReferralStats(_ did: String?) async -> ReferralPerks
  public func loadReferralLeaderboard(limit: Int = 25) async -> [(did: String, handle: String?, referrals: Int)]
  public func buildInviteLink(handle: String?, did: String?, path: String? = nil, params: [(String, String?)] = []) -> String
  public func captureRef(from url: URL) -> String?        // stores and returns ?ref=, else the pending one
  public func pendingRef() -> String?
  public func clearPendingRef()
}

// ReportService.swift
public struct ReportReason: Sendable, Equatable { public var value: String; public var label: String; public var help: String }
// ReportSubject and ReportType (account, tracker, entry, comment, challenge) are 06's (Util/Social/Moderation.swift; 00 §5).
public struct ReportService: Sendable {
  public static let reasons: [ReportReason]              // §2.8.13 verbatim, in order
  public static let detailsMax = 1000
  public static let subjectLabels: [String: String]      // account, tracker, entry, challenge
  public static func subjectLabel(_ type: String?) -> String   // default "content"
  public init(config: AppConfig, transport: any HTTPTransport)
  public var reportingEnabled: Bool { config.backendURL != nil }
  public func submitReport(token: String?, subject: ReportSubject?, reason: String, details: String = "") async throws -> JSONObject   // throws XRPCError{status,code}
}

// SupporterService.swift (behaviour 24 §6.6, C-93; this file keeps the HTTP)
public struct SupporterInfo: Sendable, Equatable, Codable {    // 24 §6.6's lenient decoder: no `sources` → [source ?? "stripe"] when active
  public var active: Bool; public var tier: String?; public var source: String?; public var sources: [String]
}
public struct SupportInfo: Sendable, Equatable { public var ok: Bool; public var supporter: SupporterInfo?; public var stripeConfigured: Bool? }
public enum SupportVerifyAnswer: Sendable, Equatable { case supporter(SupporterInfo?), otherAccount, rejected(String), unavailable }   // 24 §6.6
public struct SupporterService: Sendable {
  public init(config: AppConfig, transport: any HTTPTransport, db: AppViewClient?)
  public func fetchSupportInfo(token: String?) async -> SupportInfo
  public func readSupporterSet(_ dids: [String?]) async -> Set<String>?
  public func appAccountToken(token: String?) async throws -> String          // POST /api/appstore/account-token
  public func verifyAppStore(token: String?, signedTransaction: String, signedRenewalInfo: String?) async -> SupportVerifyAnswer
}
// checkoutURL, portalURL, patreonURL and stripeEnabled are gone (C-93): no Stripe or Patreon in the app.

// CatalogService.swift and LibraryService.swift (P10, D-31) are declared in 14 §3.7 and §3.8, with their
// tests: the catalogue over HTTPTransport and AppConfig.bookhiveURL / wikidataSparqlURL (§2.7, §3.2), a
// non-2xx answer thrown as HTTPStatusError(status:message:) (§3.7); the library's reads and writes over
// RepoAgent as the account `did` (client.agent(as: did), C-128), never the outbox: its reads through
// `query`, its creates, puts and deletes through `procedure`, raw (§3.5).
// This spec owns only the hosts and the agent they use.

// LiveStoreServices.swift — the 02-store `StoreServices` protocol over the services above
public struct LiveStoreServices: StoreServices { /* TrackerService, ConnectionService, SpaceService, PostService, IdentityResolver */ }
// Its reads and its writes go through client.agent(as: did) (a space's through `spaces.of(did)`) for the `did`
// they are given, never as whoever the app is in; another account with no token held →
// XRPCError(status: nil, code: "ACCOUNT_CHANGED", message: "Signed out of that account."), no request
// (02 §3.3, C-128; §3.4).
```

### 3.9 Reminders

```swift
// Util/Checkin/LocalReminderPlanner.swift (owner 03; C-11: built on 04's CheckinModel, CheckinPRNG,
// Reminders and JSCalendar; ReminderMath, ReminderKind, ClockWindow, ReminderMoment and
// ReminderInputError are dropped, 00 §5). ReminderSchedule is 04's (Util/Checkin/Reminders.swift).
public struct PlannedReminder: Sendable, Equatable {
  public var identifier: String      // "checkin.<id>.<date>.<n>"
  public var fireAt: Int             // epoch ms (00 §5: no Int64)
  public var title: String; public var body: String   // Reminders.notificationTitle(name), ""
  public var threadId: String        // Reminders.notificationThread(id): "checkin-<id>"
  public var userInfo: JSONObject    // the web payload (§2.9)
  public var checkinId: String; public var date: String; public var n: Int
}
public struct LocalReminderPlanner: Sendable {
  public init(horizonDays: Int = 7, limit: Int = 60, cal: JSCalendar)   // no calendar default (C-31): ReminderCenter passes the store clock's
  /// isFinished takes occurrenceRkey(checkinId:date:n:) (Util/RecordKeys.swift). Sorted by fireAt, then identifier.
  public func plan(_ schedules: [ReminderSchedule], now: Int, isFinished: (_ rkey: String) -> Bool) -> [PlannedReminder]
}
```

App `ReminderCenter` (`@MainActor final class`, `UNUserNotificationCenterDelegate`):
`permission() async -> NotificationPermission` (`default|granted|denied`),
`requestPermission() async -> NotificationPermission`,
`apply(_ plan: [PlannedReminder]) async` (diff against pending `checkin.*`),
`cancel(checkinId:) async`, `removeAll() async` (sign-out, and an account
change before the new account's `apply`, §2.9; its row of 02's
account-change hub, 02 §3.10, C-129: `removeAll()` at `leaving` on
`.switched`, the next account's plan `apply`d at `arrived`; a sign-out
reaches it through the device store, 00 C-47),
`removeDelivered(checkinId:date:n:)`, `registerCategories()`, the delegate
routing `userInfo["url"]`. File: `Tracker/Platform/Notifications/ReminderCenter.swift`
(00 §5).

### 3.10 AppVersion

```swift
public struct AppVersion: Sendable, Equatable { public var version: String; public var commit: String; public var buildTime: Date? }
// App: AppVersion(bundle: .main): CFBundleShortVersionString (default "0.0.0"), TrackerCommit (default "dev"),
// TrackerBuildTimestamp (Unix seconds; 0/absent → nil)
```

---

## 4. Port order and dependencies

1. **Shared models** (02-store §3.2, models spec): `JSONValue`, `JSONObject`,
   `RepoRecord`, `Substrate`, `KeyValueStore`, `StoreClock`, `IDSource`.
   Utils spec: `JSText.trim`, UTF-16/code-point helpers, TID, pure SHA-256 +
   `deterministicEntryRkey`, `spaceUri`, `richtext` (`buildRichText`,
   `clampPostText`, `utf8Len`, `postBudget`), `connection`
   (`deriveEntries`, `flattenPaths`), `CHALLENGE_SUBSTRATES`, `appLink`, `og`.
2. **Net primitives**: `HTTPTransport` (its query types and
   `FormURLEncoding` are built, K1.1, with `FormURLEncodingTests`, §5.1) +
   `MockTransport`, `XRPCError`, `AppConfig`.
3. **BFF**: `SessionTokenStore` (in-memory), `CallbackQuery` (§5.16),
   `AccountList` (§5.2a), `BFFClient` (with `grants`, the `SCOPE_MISSING`
   tagging, `requestAccess` and the accounts), `WriteAccess`
   (`grantAllowsWrite`, `AccessWords`), `RepoAgent` + `XRPCAgent`,
   `AuthSession`. Test the state machine against `MockTransport` (§5.2,
   §5.17).
4. **Backend native-redirect change** (§2.5): built in S0.5, `login.js`,
   `callback.js` and `step-up.js` with both kinds of address
   (`check-native-auth.mjs`, 262 checks). What is left before an end-to-end
   sign-in on a device is the owner's: the https callback's host and path,
   its `apple-app-site-association` file and the Team ID (I-61), and
   the env vars set on the deployed backend.
5. **Public hosts**: `HostSettings`, `PublicAppView`, `IdentityResolver`;
   then `IdentityService` (§5.13a), with 11's `SignInIdentity`.
6. **AppView**: `PostgRESTQuery`, `AppViewClient` (§5.4).
7. **TrackerService** + `LiveStoreServices` → unblocks the store spec.
8. **ConnectionService**, **SpaceService** (needs `readSpace`), **PostService**.
9. **Social reads**: `BskyService` → `LevelingService` + `UserLevelCache` →
   `FeedService` → `NotificationService`; then `ChallengeService`,
   `DiscoveryService`, `FriendsService`, `ReferralService`,
   `SupporterService` (status + set + the two App Store calls, 24 §6.6),
   `ReportService`.
9a. **Books and films** (P10): `AppConfig.bookhiveURL` and
    `wikidataSparqlURL` (with step 2), `allowedFor` and the list form of
    `AuthSession.hasWriteAccess` (with step 3, §5.17); 14's
    `CatalogService` and `LibraryService` follow, on `HTTPTransport` and
    `RepoAgent` (14 §4).
10. **Reminders**: `LocalReminderPlanner` on 04's check-in model (C-11);
    app `ReminderCenter`.
11. **AppVersion**.
12. **App target**: `ASWebAuthenticator` (both `NativeCallback` kinds),
    `KeychainTokenStore` (with `tokenDids`), `AppConfig+InfoPlist`,
    `ReminderCenter` (no `SupportLinks`: C-93).

The App Intents / Siri and HealthKit specs (20, 21) call the store, which
calls these services: they need nothing here beyond the Keychain access group
(§3.4) so an intent running while the phone is locked after first unlock can
reach the BFF. Since P9.1 they act as the active account
(`tokens.activeDid()`, §2.2a); what each does across a switch is theirs,
stated as its handler on 02's account-change hub (02 §3.10,
C-129).

---

## 5. Test vectors (XCTest)

Run TrackerKit tests on Linux with `MockTransport` (scripted responses, a
request log) and a fixed `StoreClock`/`IDSource`. Expected strings are
exact unless marked.

### 5.1 Encoding (`FormURLEncodingTests`, built in K1.1; the URL rows in `BFFClientTests` and `IdentityTests`)

The first two rows and the typed `query(items:)` of the third pass in the
built `FormURLEncodingTests` (00 §5's rename of `JSEncodingTests`, 06's
suite). `query(items:)` keeps `""` as `f=`; `queryDroppingEmpty` (og.js's
`qs`) drops it.

| Input | Expected |
|---|---|
| `FormURLEncoding.query(items: [("q",.string("c++ a&b")), ("cursor",.string("2026-10-18T19:20:00.123+00:00")), ("r",.string("did:plc:x"))])` | `q=c%2B%2B+a%26b&cursor=2026-10-18T19%3A20%3A00.123%2B00%3A00&r=did%3Aplc%3Ax` |
| `URIComponent.encode("did:plc:abc!*'()~ +")` | `did%3Aplc%3Aabc!*'()~%20%2B` |
| `HostSettings.xrpcURL("m", [("a",.int(1)),("b",nil),("d",.string("x y")),("e",.bool(false)),("f",.string("")),("g",.list(["p","q"]))])` (default host) | `https://public.api.bsky.app/xrpc/m?a=1&d=x+y&e=false&f=&g=p%2Cq` |
| `xrpcURL("m", [])` | `https://public.api.bsky.app/xrpc/m` (no `?`) |
| proxy GET for `listRecords(repo: "did:plc:alex", collection: "app.ethogram.entry", limit: 100, cursor: nil)` | URL `<backend>/oauth/proxy?repo=did%3Aplc%3Aalex&collection=app.ethogram.entry&limit=100`, headers `Authorization: Bearer <t>`, `X-XRPC-Method: com.atproto.repo.listRecords`, no body |
| typeahead `("mira ok", 8)` | `https://typeahead.waow.tech/xrpc/app.bsky.actor.searchActorsTypeahead?q=mira+ok&limit=8` |
| getProfiles `["did:plc:a", "did:web:ex.com"]` query | `actors=did%3Aplc%3Aa&actors=did%3Aweb%3Aex.com` |
| `BFFClient.loginURL(handle: "alice.bsky.social")` (callback `app.ethogram://oauth/callback`) | `<backend>/oauth/login?handle=alice.bsky.social&redirect_uri=app.ethogram%3A%2F%2Foauth%2Fcallback` |
| the same with callback `https://app.example/oauth/native` | `<backend>/oauth/login?handle=alice.bsky.social&redirect_uri=https%3A%2F%2Fapp.example%2Foauth%2Fnative` |
| uploadBlob body for bytes `[0,1,2,250,251,252,253,254,255]`, no encoding | `{"blob":"AAEC+vv8/f7/","encoding":"application/octet-stream"}` |

### 5.2 BFF state machine (`BFFClientTests`)

Each row: stored state → scripted `/oauth/session` → expected result and state.

1. No `backendURL` → `initialize()` = `{ authenticated: false, session: nil }`, `authError == "VITE_BACKEND_URL is not set."`, no request.
2. `completeSignIn(app.ethogram://oauth/callback?session=abc&did=did:plc:x)`, session 200
   `{ success, authenticated: true, oauthSessionMissing: false, capabilities: { spaces: true }, user: { did: "did:plc:x", handle: "x.test", displayName: "X", avatar: "a", followersCount: 3 } }`
   → `{ authenticated: true, offline: false }`; `tokens.token(for: "did:plc:x") == "abc"`, `activeDid == "did:plc:x"`;
   `session == { did: "did:plc:x", sub: "did:plc:x", handle: "x.test", displayName: "X", avatar: "a" }`;
   `capabilities.spaces == true`; profile cache key `tracker-backend-profile-did:plc:x` written; `authError == nil`;
   `tracker-accounts` lists `did:plc:x` (`handle "x.test"`, `displayName "X"`, `avatar "a"`, `lastUsed` now, not signed out; P9.1).
3. `completeSignIn(…?error=access_denied)` with no stored token → `{ authenticated: false }`, `authError == "access_denied"`, no session request.
4. The same with a stored valid token → authenticated, `authError == nil` (stale error dropped).
5. Stored token, `isKnownOffline() == true` → `{ authenticated: true, offline: true }`, NO request; session from cache when `cache.session.did == did`, else `{ did, sub: did }`; capabilities from cache or `{ spaces: false }`.
6. Stored token, transport throws → offline as 5. Statuses 500, 503 (`VALIDATION_TRANSIENT_ERROR`), 408, 429 → offline as 5.
7. 401 `{ code: "FRONTEND_SESSION_INVALID", authenticated: false }` → `{ authenticated: false, session: nil }`; token, active pointer AND profile cache removed (P9.1); `userDid` still `"did:plc:x"`. With `did:plc:x` listed (as row 2 leaves it), the only key left is `tracker-accounts`, listing it with `signedOut: true` (`lastUsed` kept); `accounts()` gives it `signedIn: false`, `active: false`. Unlisted, no key is left and `accounts()` is empty (an unlisted account is never marked, as row 33).
8. 200 `{ authenticated: false }` → as 7.
9. 200 `{ authenticated: true, oauthSessionMissing: true, user: { did } }` → authenticated, `needsSignIn == true`, `signInReason == .reauth`; nothing yielded on `statusUpdates` by initialize itself.
10. `revalidate()`: 401 `{ code: "OAUTH_SESSION_MISSING" }` → `offline false, needsSignIn true, .reauth`, one yield; 401 without code → `.expired`; 400 → `.expired`; 503 or a thrown request → no change, no yield; 200 authenticated → applied, one yield; two concurrent calls → ONE request, both get the same status; no token → returns the status without a request.
11. `proxyCall` 401 `{ success: false, error: "Invalid or expired session", code: "FRONTEND_SESSION_INVALID" }` → throws `XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Invalid or expired session")`; `needsSignIn/.expired`; one yield. The same failure again → no second yield.
12. `readSpace` 401 `{ success: false, authenticated: false }` → `XRPCError(401, "FRONTEND_SESSION_INVALID", "Space read failed (401)")`, `.expired`.
13. `proxyCall` 401 `{ code: "SESSION_EXPIRED" }` → `XRPCError(401, "SESSION_EXPIRED", …)`, sign-in state unchanged.
14. `proxyCall` 200 while `.reauth` → cleared to nil (yield), and a `/oauth/session` request follows; while `.expired` → stays.
15. `proxyCall` 200 while offline → a `/oauth/session` request follows (revalidate).
16. `proxyCall` 400 `{ success: false, error: "Could not locate record: at://did:plc:x/app.ethogram.profile/self", code: "RecordNotFound" }` → `isRecordNotFound == true`.
17. `proxyCall` 502 with an HTML body → `XRPCError(502, nil, "Proxy call failed (502)")`.
18. `proxyCall` 200 `{ success: false, error: "x" }` → throws `XRPCError(200, nil, "x")`.
19. `proxyCall` with no token → `XRPCError.notAuthenticated` (status nil), no request.
20. `signOut()` → one `POST <backend>/oauth/logout` with the Bearer; then token, pointer and profile cache removed, session nil, capabilities `{ spaces: false }`, all flags false, one yield; returns nil, and the account is listed `signedOut: true` (added from the session when it wasn't listed). A thrown logout request still clears everything. With another account's token held (`tok-b` for `did:plc:b`, listed): `nextAccount()` is `did:plc:b`; `signOut()` returns `"did:plc:b"`, the pointer is `did:plc:b`, `tok-b` kept, `did:plc:a` listed signed out (P9.1).
21. `resolveAuthURL` with `Accept: application/json` → `200 { authUrl }` → that URL; `400 { error: "Invalid redirect_uri. Must be an allowed frontend URL." }` → throws with that message (the callback not listed exactly in either native list); `400 { success: false, code: "NATIVE_CONSENT_UNSUPPORTED", error: "This account's server can't be asked to show its consent page, so the app can't sign in to it this way." }` (the scheme kind only, §2.5) → throws `XRPCError(400, "NATIVE_CONSENT_UNSUPPORTED", <that error>)`; `AuthSession.login` sets `authError` to it (C-137).

Rows 22 to 31 (#166) are the web client's answers, computed by driving
`oauth-client-backend.js` at HEAD (esbuild bundle, a fake `fetch` and
storage; scratch `bff-vectors.mjs`); `BASE` is the base grant
`{ scope: <the 26 base words, §2.4.14>, generic: false, anyCollection: false, collections: ["app.bsky.feed.post"], missingAppCollections: [], images: true }`.
Each row starts signed in on a 200 session answer carrying `grants`.

22. Session 200 with `grants: BASE` → `client.grants == BASE`; the profile cache's JSON keys are `session, capabilities, grants, issuer, terms, email`. `hasWriteAccess`: `app.ethogram.entry` → true, `app.bsky.feed.post` → true, `fm.teal.alpha.feed.play` → false, `app.ethogram.entryPart` → true, `""` → nil. Session 200 with `grants: null` (or absent) → `grants == nil`, `hasWriteAccess("app.ethogram.entry") == nil`.
23. `proxyCall(.POST, "com.atproto.repo.putRecord", …)` answered 403 `{ success: false, error: "This sign-in can't write app.ethogram.number records yet.", code: "SCOPE_MISSING", collection: "app.ethogram.number", actions: ["create","update"], base: true }` → throws `XRPCError(status: 403, code: "SCOPE_MISSING", message: "This sign-in can't write app.ethogram.number records yet.", collection: "app.ethogram.number", actions: ["create","update"], base: true)`; `needsSignIn == true`, `signInReason == .scope`; one yield. A second base 403 → no yield. A later 200 `proxyCall` → still `.scope` (no yield). `revalidate()` 200 authenticated → `needsSignIn == false`, reason nil, one yield (yields so far: `.scope`, nil).
24. With `grants.collections == ["app.bsky.feed.post","fm.teal.alpha.feed.play"]` (`hasWriteAccess(fm) == true`), a 403 `{ …, code: "SCOPE_MISSING", collection: "fm.teal.alpha.feed.play", actions: ["create","update"], base: false }` → thrown with `base: false`; afterwards `hasWriteAccess(fm) == false`, `grants.collections == ["app.bsky.feed.post"]`, `needsSignIn == false`, no yield.
25. 403 `{ success: false, error: "Missing required scope \"blob:video/*\"", code: "SCOPE_MISSING" }` → `XRPCError(403, "SCOPE_MISSING", "Missing required scope \"blob:video/*\"", collection: nil, actions: [], base: false)`; nothing else changes.
26. `uploadBlob([1,2,3], encoding: nil)` sends `{"blob":"AQID","encoding":"application/octet-stream"}`; answered 403 `{ success: false, error: "This sign-in can't upload application/octet-stream files.", code: "SCOPE_MISSING", blob: "application/octet-stream" }` → `XRPCError(403, "SCOPE_MISSING", "This sign-in can't upload application/octet-stream files.", collection: nil, actions: [], base: false)`. (The app never sends a nil encoding, §3.4.)
27. Offline launch (`isKnownOffline`) after row 22 cached the profile → `offline == true`, `grants.collections == ["app.bsky.feed.post"]` from the cache. `signOut()` → `grants == nil`.
28. `requestAccess(collections: ["fm.teal.alpha.feed.play"])` sends ONE `POST <backend>/oauth/step-up`, headers `Authorization: Bearer <token>`, `Content-Type: application/json`, body `{"collections":["fm.teal.alpha.feed.play"],"redirect_uri":"app.ethogram://oauth/callback"}` (the web sends its page with a 32-hex `signin`; iOS sends the bare callback, §2.2). 200 `{ success: true, already: true, collections: [] }` → `.already`. 200 `{ success: true, authUrl: "https://pds.test/oauth/authorize?request_uri=urn%3Ax", collections: [fm] }` → `.authURL(that)`. 200 `{ success: true }` → `.already`.
29. `requestAccess` failures (signInReason before: nil):
    | Answer | Thrown `XRPCError` | `signInReason` after |
    |---|---|---|
    | 409 `{ success: false, code: "SCOPE_PENDING", error: "Your account’s server hasn’t picked up this connection yet. Try again in a few minutes.", collections: ["xyz.new.thing"], retryAfter: 600 }` | `(409, "SCOPE_PENDING", <that error>, retryAfter: 600)` | nil |
    | 400 `{ success: false, error: "Can't connect com.atproto.x.y.", code: "COLLECTION_REFUSED", collection: "com.atproto.x.y", reason: "reserved" }` | `(400, "COLLECTION_REFUSED", "Can't connect com.atproto.x.y.", collection: "com.atproto.x.y")` | nil |
    | 429 `{ success: false, error: "You’ve connected a lot of new kinds of records today. Try again tomorrow.", code: "TOO_MANY_NEW" }` | `(429, "TOO_MANY_NEW", <that error>)` | nil |
    | 401 `{ success: false, error: "Invalid or expired session", code: "FRONTEND_SESSION_INVALID" }` | `(401, "FRONTEND_SESSION_INVALID", "Invalid or expired session")` | `.expired` (one yield) |
    | 503, body not JSON | `(503, nil, "Couldn’t ask for access (503)")` | unchanged |
    | no token | `.notAuthenticated`, no request | unchanged |
30. `grantAllowsWrite` (the web's `describeGrant` of each scope, §2.4.14): `atproto transition:generic` → `fm.teal.alpha.feed.play` true; `atproto repo:*` → `x.y.z` true; `atproto repo:app.ethogram.entry` → `app.ethogram.entry` true, `app.ethogram.number` false; `BASE` → `app.ethogram.entryPart` true, `app.ethogramx.y` false; `{ collections: [] }` (the rest defaulted) → `app.ethogram.anything` true; nil grants → nil. P10's (`check-library.mjs` L341, "Bookhive granted, Popfeed not", in the group "access: the write grants each library asks for", L339; computed again with Node 22 at `7ad3c23`): `{ known: true, collections: ["buzz.bookhive.book"] }` (the rest defaulted; `known` is a key neither the web's `grantAllowsWrite` nor `BFFGrants` reads) → `buzz.bookhive.book` true, `social.popfeed.feed.log` false.
31. `AuthSession.requestAccess` over a fake `WebAuthenticator` (design rows, no JS counterpart; C-132): step-up `.already` → `.already`, no sheet; `.authURL` + the sheet returning `app.ethogram://oauth/callback?session=tok-new&did=did%3Aplc%3Ame` → `completeSignIn` stores `tok-new`, re-reads the session (its `grants`), `.granted`; the sheet returning `…/oauth/callback?error=You+signed+in+as+a+different+account.+Nothing+changed%3B+try+again+with+the+account+you+use+here.` → `completeSignIn` re-checks the stored token (`authError` nil once it checks out, as the web's step 9), `.refused("You signed in as a different account. Nothing changed; try again with the account you use here.")`; the sheet cancelled → `.cancelled`, no session request; step-up 409 → `.failed` with `retryAfter == 600`.

Rows 32 to 34 (P9.1) are the web client's answers at `2ac5180`, computed the
same way (esbuild bundle of `oauth-client-backend.js`, fake storage and
`fetch`; scratch `p91.mjs`); rows 35 and 36 are designs. Each starts signed
in as `did:plc:a` (`tok-a`) with `tok-b` stored for `did:plc:b`, listed
`{ handle: "b.test", lastUsed: 10 }`.

32. `switchTo`: `"did:plc:a"` → `{ ok: true, same: true }`, no request; nil → `{ ok: false, reason: .signedOut }`; `"did:plc:zzz"` (no token) → `.signedOut`, the list unchanged (an unlisted DID is not added). b's session answering 200 → `{ ok: true }`, pointer `did:plc:b`, the check sent `Bearer tok-b`. 503, a thrown request, or `isKnownOffline()` (no request at all) → `{ ok: true, offline: true }`, pointer `did:plc:b`. 401 → `.signedOut`, pointer still `did:plc:a`, `tok-b` removed, b listed `signedOut` (`signedIn: false`). 200 with `oauthSessionMissing: true` → `{ ok: false, reason: .reauth }`, pointer still a. 200 naming another DID → `.signedOut` with `tok-b`, the pointer and the list unchanged.
33. `checkAccounts()` with `tok-c` stored for an unlisted `did:plc:c`: before it, `accounts()` lists c (`handle` nil, `signedIn` true, `lastUsed` 0). b answering 200 → b refreshed, `lastUsed` still 10; c answering 401 → `tok-c` dropped and c gone from `accounts()` (an unlisted account is never marked signed out). The active account is not asked.
34. `forgetAccount("did:plc:b")` while `tok-b` is held → false; `forgetAccount("did:plc:a")` (active) → false; `signOutAccount("did:plc:a")` (active) → nothing sent; `signOutAccount("did:plc:b")` → one `POST <backend>/oauth/logout` with `Bearer tok-b`, `tok-b` gone, pointer still a, b listed `signedOut`; then `forgetAccount("did:plc:b")` → true, `accounts()` is a alone.
35. `AuthSession` over a fake coordinator (design rows, C-136): `logout()` with `unkeptChanges()` 2 → `{ ok: false, reason: "unkept", unkept: 2 }`, no request, and so with `losing: 1`; `losing: 2` signs out. `switchAccount(b)` with `flushPending()` answering 2, 1 of them unkept → `{ ok: false, reason: .pending, pending: 2, unkept: 1 }`, no session request, no swap; with `leavePending: true` → `switchTo` as row 32, then `switchStores(to: "did:plc:b")` once; `.signedOut` or `.reauth` → no swap. `signOutAccount(b)` with `deviceClock(of: b) == true` → `{ ok: false, reason: "clock" }`, nothing sent; `discardClock: true` → row 34's request, then `forgetAccountOnDevice(b)`. `logout()` with b signed in → `{ ok: true, next: "did:plc:b" }`, `resetAfterSignOut(carryOn: true)`, then `switchStores(to: "did:plc:b")` once, `hadSession` true; alone → `next` nil, `carryOn: false`, no `switchStores`, `hadSession` false.
36. Writes, and reads, as their own account (design rows, 02 C-128; no JS counterpart): signed in as a with `tok-b` held, `client.agent(as: "did:plc:b").putRecord(repo: "did:plc:b", …)` sends ONE proxy POST with `Bearer tok-b`, the pointer still a. After `signOutAccount("did:plc:b")` (row 34), the same call throws `XRPCError(status: nil, code: "ACCOUNT_CHANGED", message: "Signed out of that account.")` and sends nothing. A 401 `{ code: "FRONTEND_SESSION_INVALID" }` answered to a call `as` b → thrown as row 11's, but `needsSignIn` stays false and nothing is yielded; a 200 to it while `.reauth` → still `.reauth`.

### 5.2a The accounts list (`AccountListTests`; check-shell's "auth · the accounts on this device, pure" group)

Computed with `src/utils/accounts.js` at `2ac5180` (node 22, `TZ=Europe/London`,
now `2026-10-18T19:20:00Z`; scratch `words.mjs`):
- `lastHereWords`: `2026-10-18T08:00Z` and `2026-10-17T23:30Z` → `here today`; `2026-10-17T22:59Z` → `here yesterday`; `10-15T12:00Z` → `here 3 days ago`; `10-11T12:00Z` and `10-08T12:00Z` → `here a week ago`; `09-20` → `here 4 weeks ago`; `09-01` → `here 2 months ago`; `07-01` → `here 4 months ago`; `2025-10-01` → `here over a year ago`; a future time (`10-19T08:00Z`) → `here today`; 0 or NaN → `""`.
- `accountMeta`: `{ handle: "alex.bsky.social", lastUsed: <yesterday> }` → `@alex.bsky.social · here yesterday`; no handle and `lastUsed` 0 → `did:plc:a`. `accountLabel`: `@alex.test`, else the display name `Alex`, else the DID (also when the handle is DID-shaped); an empty entry or nil → `""`.
- `accountsRowValue`: 0, 1 → `""`; 2 → `2 signed in`; `"3"` → `3 signed in`; -2 → `""`.
- `switchPendingWords(1, { handle: "mira.test" })` → `One change hasn’t synced yet. It stays on this device and syncs when you’re back as @mira.test.`; `(3, nil)` → `3 changes haven’t synced yet. They stay on this device and sync when you’re back as this account.`; `(2, { displayName: "Mira" })` → `…when you’re back as Mira.` Those the device couldn't store: `(1, mira, 1)` → `One change hasn’t synced yet. This device can’t keep it, and coming back as @mira.test won’t bring it back.`; `(3, nil, 3)` → `3 changes haven’t synced yet. This device can’t keep them, and coming back as this account won’t bring them back.`; `(3, mira, 1)` → `2 changes haven’t synced yet. They stay on this device and sync when you’re back as @mira.test. This device can’t keep one more, and coming back as @mira.test won’t bring it back.` `carryOnWords({ handle: "jonas.test" })` → `You’ll carry on as @jonas.test.`; `carryOnWords(nil)` → `""`
- `sortAccounts` drops entries without a `did:` DID, keeps the newest of a repeated DID, reads an infinite `lastUsed` as 0, and a DID-shaped or `handle.invalid` handle as nil. Twelve kept: a thirteenth evicts the oldest signed-out entry (of `did:plc:3` and `did:plc:7`, the older); with none signed out, the oldest (`did:plc:0`).
- `rememberAccount` keeps the old handle where the new one is empty or DID-shaped (a new `handle.invalid` still wins, and the entry's cleaning reads it nil), and the old name and face where the new ones are empty (a DID-shaped name or face is taken as it is); it sets `lastUsed` and clears `signedOut`; `refreshAccounts` keeps `lastUsed` and `signedOut`. `needsRefresh`: a complete entry false, no handle true, no avatar true. `readAccounts` of bad JSON or a non-array → `[]`.

### 5.3 Store contract (`RetryableTests`, shared with 02-store)

`XRPCError` cases the store must classify (online): `(nil, nil, "x")` → retry;
`(401, "FRONTEND_SESSION_INVALID")`, `(401, "OAUTH_SESSION_MISSING")`,
`(503, "VALIDATION_TRANSIENT_ERROR")`, `(500, nil)`, `(429, nil)`, `(408, nil)` → retry;
`(401, nil)`, `(402, nil)`, `(403, nil)`, `(404, nil)`, `(404, "XRPCNotSupported")`, `(400, "HOST_UNCLEAR")` → retry, the rest of the queue going on (02 §2.4);
`(400, "InvalidRequest")`, `(401, "SESSION_EXPIRED")`, `(403, "Forbidden")`, `(404, "RepoNotFound")` → drop.
#166 (web `trackerStore.js#retryable` at HEAD): `(403, "SCOPE_MISSING", base: true)` → retry (the
drain stops, every op kept; signing in again drains them); `(403, "SCOPE_MISSING", base: false)` →
drop; `(403, "SCOPE_MISSING", base: true)` while offline → retry (offline wins first).

### 5.4 PostgREST requests (`PostgRESTQueryTests`)

Exact `queryString` (the part after `/rest/v1/<table>?`), produced by
`@supabase/postgrest-js@2.108.2`; headers always `apikey: <anon>`,
`Authorization: Bearer <anon>`, `Accept-Profile: trackerapp`.

| Query | Method | Query string |
|---|---|---|
| global feed, `before`, exclusion `{did:plc:a, did:plc:b}` | GET | `select=*&visibility=eq.public&or=%28backfill.is.null%2Cbackfill.eq.false%29&order=indexed_at.desc&limit=40&did=not.in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%29&indexed_at=lt.2026-10-18T19%3A20%3A00.123456%2B00%3A00` |
| following feed, `in` `["did:plc:a","did:plc:b","did:plc:a","x,y"]` | GET | `select=*&visibility=eq.public&or=%28backfill.is.null%2Cbackfill.eq.false%29&did=in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%2C%22x%2Cy%22%29&order=indexed_at.desc&limit=40` |
| block exclusion (both directions), viewer `did:plc:viewer` | GET | `select=did%2Csubject_did&or=%28did.eq.did%3Aplc%3Aviewer%2Csubject_did.eq.did%3Aplc%3Aviewer%29` |
| relationship count | HEAD + `Prefer: count=exact` | `select=*&did=eq.did%3Aplc%3Aviewer&subject_did=eq.did%3Aplc%3Ao` |
| discovery, kind time, search "read", popular | GET | `select=uri%2Cdid%2Chandle%2Ckind%2Cname%2Cdescription%2Cicon%2Cunit%2Csave_count%2Ccreated_at%2Crecord&kind=eq.time&name=ilike.%25read%25&order=save_count.desc%2Ccreated_at.desc&limit=60` |
| level (maybeSingle) | GET | `select=did%2Chandle%2Cxp%2Cequipped_badge&did=eq.did%3Aplc%3Aviewer` |
| upcoming challenges, now `2026-10-18T19:20:00.000Z` | GET | `select=uri%2Cdid%2Chandle%2Cname%2Cstart_date%2Cend_date%2Cvisibility%2Crecord&visibility=eq.public&start_date=gt.2026-10-18T19%3A20%3A00.000Z&order=start_date.asc&limit=24` |

Responses (`AppViewClientTests`):
- HEAD, `Content-Range: */214`, `Prefer: count=exact` → `count == 214`, `data == nil`; `0-24/3573` → 3573.
- maybeSingle: `[]` → `data == nil`, no error; `[row]` → `row`; `[a, b]` → `error.code == "PGRST116"`, `status == 406`, `data == nil`.
- 400 `{ "code": "42703", "message": "column trackerapp_levels.xpp does not exist" }` → that error, `data == nil`.
- transport failure → `status == 0`, `error.code == ""`.
- GET answered 503, 503, 503, 503 → 4 attempts (delays 1 s, 2 s, 4 s; `X-Retry-Count: 1…3`), then the 503 error; `Retry-After: 2` → a 2 s wait. A POST is never retried (none is sent).
- No URL or key → `AppViewClient(config:…) == nil`.

### 5.5 `TrackerService`

`TrackerServiceTests` absorbs 01 §6.15 (C-29). The pure rows (the sorts,
`stripLinkedDone`, `projectPercent`, `dayKey`) now test 01's built
`RecordOrder`, `RecordBuilders` and `JSCalendar` (`RecordOrderTests`,
`RecordBuilderTests`, `JSCalendarTests` pin vectors of their own);
`TrackerServiceTests` keeps these as written, through the built names.

- `JSCalendar.current.dayKey(<7 March 2026, 00:30 local>)` → `"2026-03-07"` (local, not UTC; was `todayLocalDate`).
- `buildAtUri("did:plc:x", "app.ethogram.number", "3k")` → `"at://did:plc:x/app.ethogram.number/3k"`.
- `deterministicEntryRkey("at://did:plc:alexrivera/app.ethogram.number/3kabc", "2026-10-18")` → `"3ecf2fsqwpi7u"`;
  `("at://did:plc:abc/app.ethogram.number/3l2b3c4d5e6f7", "2026-01-01")` → `"r4h2bcn6m7m5t"`;
  `deterministicRkey("at://did:plc:x/app.ethogram.challenge/3kchl")` → `"ghscvwgofqm5o"`.
- TID encoding of micros `Date.parse("2026-10-18T19:20:00Z") * 1000`: clock id 0 → `"3my6d6dhi2222"`, clock id 1023 → `"3my6d6dhi22zz"`.
- `byEntryTime` stable sort of values `[{date:"2026-10-18",createdAt:"…T10:00:00.000Z"}, {date:"2026-10-17",createdAt:"…T09:00…"}, {date:"2026-10-18",createdAt:"…T08:00…"}, {}]`
  → `[{}, {2026-10-17}, {2026-10-18 08:00}, {2026-10-18 10:00}]`.
- `byOccurrence` of rkeys `evening-2026-10-18-2` (date 18, startedAt 19:00), `morning-2026-10-18-1` (18, 07:00), `b` (17), `a` (17) → `["a", "b", "morning-2026-10-18-1", "evening-2026-10-18-2"]`.
- newest-first: A `{updatedAt:"2026-10-18T10:00:00.000Z"}`, B `{createdAt:"2026-10-19T00:00:00.000Z"}`, C `{}` → `[B, A, C]`; equal keys keep input order.
- `loadAllTrackers` with `list` failing and `onError` returning `[X]` → X appears in the `list` position before sorting; without onError the list reads `[]`.
- Paging: listRecords answers `{records:[r1,r2], cursor:"c1"}` then `{records:[r3]}` → 2 requests (second with `cursor=c1`), 3 records, rkey = last uri segment.
- `loadSingleton`: getRecord throws `XRPCError(400, "RecordNotFound", …)` → `nil`; `XRPCError(404, nil, "x")` asks one page of the list (C-263): whole and without the record → `nil`, the record in it, a cursor or a list that fails → rethrows; `XRPCError(404, nil, "Record not found")` → `nil`, no list asked; `XRPCError(500, nil, "Could not locate record")` → `nil` (message match); `XRPCError(nil, nil, "offline")` → rethrows; success with no value → `value == [:]`, `rkey == "self"`, `cid == nil` when absent.
- `loadBskyProfileRecord`: `XRPCError(400, "RecordNotFound", …)` → `nil`; `XRPCError(503, nil, …)` → rethrows.
- `createTracker(substrate: .number, fields: ["name":"Run","visibility":"public"])` → record `{ $type: "app.ethogram.number", visibility: "public", name: "Run", createdAt: T, updatedAt: T }`; with no visibility → `"unlisted"`.
- `logNumber(note: "")` → no `note` key; `trackerKind == "number"`.
- `appendEntry(substrate: .dataset, fields: [f])` → no `value` key, `fields == [f]`, `trackerKind == "dataset"`; `.list` → `value == 1`; empty `images` → no key.
- `stripLinkedDone([{id:"a",done:true,doneAt:"t"}, {id:"b",trackerUri:"u",done:true,doneAt:"t"}])` → `[{id:"a",done:true,doneAt:"t"}, {id:"b",trackerUri:"u"}]`.
- `toggleMilestone`: manual `{id:"m",done:false}` → `{id:"m",done:true,doneAt:<now>}`; `{id:"m",done:true,doneAt:"t"}` → `{id:"m",done:false}` (no `doneAt` key); linked `{id:"m",trackerUri:"u"}` → unchanged; written `updatedAt == now`, `$type == project`.
- `mutateProject` twice concurrently on the same project → the second read sees the first write (serialized; assert request order getRecord, putRecord, getRecord, putRecord).
- `projectPercent`: `[{weight:2,done:true},{done:false},{trackerUri:"x"}]` with `resolveDone → true` → `0.75`; without a resolver → `0.5`; `[]` → `0`; `[{trackerUri:"x",weight:0}]` with `resolveDone → nil` → `0`.

### 5.6 `SpaceService`

- `doesntKnowSpaces`: a bare 404 → false; a bare 501 → false; `code: "InvalidRequest"` → false; `code: "MethodNotImplemented"`, `"XRPCNotSupported"` or `"NotImplemented"` at any status → true; message `"Unknown XRPC method: com.atproto.space.listSpaces"` → true; `"Not Implemented"` → true; `"No service configured for com.atproto.space.listSpaces"` → true; `(401, "FRONTEND_SESSION_INVALID")` → false; `(nil, nil, "The network connection was lost.")` → false.
- `probeSupport(capabilities: {spaces:false}, did: "did:plc:x")` (the stored probe is `tracker-spaces-support-did:plc:x`) → `{ false, .backend }`, no request; stored `{v:false, at: now − 23 h}` → `{ false, .pds }`, no request; `at: now − 25 h` → probes; probe 501 `MethodNotImplemented` → stores `{v:false}`, `.pds`; probe 503, or a bare 404 → `{ false, nil, error }`, nothing stored; probe 200 → stores `{v:true}`; `force: true` skips the cache; `resetSupportCache(of:)` while a probe is out → its answer is given and not stored. The probe is `listSpaces?limit=1&spaceType=app.ethogram.group`.
- `ownSpaces(did: "did:plc:x")` → `{ limit: 100, spaceType: "app.ethogram.personal", spaceDid: "did:plc:x" }` and `{ limit: 100, spaceType: "app.ethogram.group" }`, the personal space first; either one failing → it throws. A row with no `space` is left out.
- `listSpaceRecords(space: "at:space/did:plc:a/app.ethogram.group/3kg", did: "did:plc:b", collection: "app.ethogram.entry")` with a record `{ rkey: "3k", cid: "c", value: {a:1} }` (no collection) → `{ uri: "at:space/did:plc:a/app.ethogram.group/3kg/did:plc:b/app.ethogram.entry/3k", cid: "c", rkey: "3k", did: "did:plc:b", space: <space>, collection: "app.ethogram.entry", value: {a:1} }`; a record without `value` → `value == nil`.
- `ensurePersonalSpace(did: "did:plc:x")`: createSpace throws code `SpaceAlreadyExists` → `"at:space/did:plc:x/app.ethogram.personal/self"`; createSpace body `{ spaceType: "app.ethogram.personal", skey: "self", policy: {$type:"com.atproto.personalspace.policy"} }`; nothing else is sent, no member put.
- `createSpace(type: "app.ethogram.group", skey: "3k")` → `{ spaceType, skey: "3k", policy: {$type:"com.atproto.memberspace.policy", publicRead:false, publicWrite:false, publishPolicy:true, publishMembers:true} }`; `updateSpace` → `{ space, policy }`.
- `putMembers` → one `{ space, members: [{ did, read, write }] }`, one with an empty `did` left out, none → no request; `removeMember` → `{ space, dids: [did] }`.
- `readPublishedMembers(<a group of did:plc:a's>)` → `/spaces/read` with `collections: ["com.atproto.memberspace.member"]`, `dids: ["did:plc:a"]`. Its rows `[{ did: "did:plc:a", rkey: "did:plc:a" }, { did: "did:plc:a", rkey: "did:plc:b", value: { write: false } }, { did: "did:plc:b", rkey: "did:plc:c" }, { did: "did:plc:a", rkey: "self" }]` → `a` (read, write) and `b` (read only): only the authority's copy counts, and only a DID is a member. No such row → nil; `partial: true`, with rows or without → throws; an address that isn't a space's → nil, no request.
- `loadSpaceLabel`: records `[challenge {name:"League"}, folder {name:""}, folder {name:"Family"}]` → `"Family"`; `[challenge {name:"League"}]` → `"League"`; `[]` → `nil`. With `partial: true` the first still → `"Family"`, the other two throw.
- `writeSpaceDescriptor(name: 250 × "a")` → `name` has 200 UTF-16 units; record has `members: []`, `visibility: "unlisted"`.
- `loadSpaceBundle` with the entry read failing and the `time` tracker read failing → `failed == ["app.ethogram.time", "app.ethogram.entry"]` order of failure, de-duplicated; `entriesByTracker == [:]`.
- `loadSpaceBundle`'s parts (P8.3, P8.4; web `spaceService.js` at HEAD bundled with esbuild over a fake agent whose `com.atproto.space.listRecords` logs the collection asked and answers one page; scratch `fv/space-vectors.mjs`). D = `did:plc:alex`, P = `at:space/did:plc:alex/app.ethogram.personal/self`:
  - P, with `entryPart` answering `[{ rkey: "3lrow1", cid: "c1", value: { entry: "at://did:plc:alex/app.ethogram.entry/3lrow1", tracker: "at://did:plc:alex/app.ethogram.dataset/run", fields: [{ key: "hr", value: 152 }], createdAt: "2026-12-12T09:00:00.000Z" } }]` and `folderPart` answering `[{ rkey: "3lbody", cid: "c2", value: { folder: "at://did:plc:alex/app.ethogram.folder/3lbody", members: ["at://did:plc:alex/app.ethogram.number/water", "<P>/did:plc:alex/app.ethogram.number/pulse"], createdAt: "2026-12-01T09:00:00.000Z" } }]`, every other collection `[]` → the bundle's keys in order `space, trackers, entriesByTracker, folders, challenges, participations, parts, folderParts, failed`; collections asked: `number, time, list, dataset, game, project, entry, folder, challenge, challengeParticipant, entryPart, folderPart` (each `app.ethogram.*`); `parts == [{ uri: "<P>/did:plc:alex/app.ethogram.entryPart/3lrow1", cid: "c1", rkey: "3lrow1", space: "<P>", value: <as stored> }]`; `folderParts == [{ uri: "<P>/did:plc:alex/app.ethogram.folderPart/3lbody", cid: "c2", rkey: "3lbody", space: "<P>", value: <as stored> }]`; `failed == []`.
  - A group space `at:space/did:plc:alex/app.ethogram.group/3lgroupskey22` → the first ten collections asked (no `entryPart`, no `folderPart` request); `parts == []`, `folderParts == []`, `failed == []`.
  - P with `entryPart` and `time` failing (502) → `parts == []`, `folderParts.count == 1`, `failed == ["app.ethogram.time", "app.ethogram.entryPart"]` (the order the reads settled in the fake; compare as a set unless the mock scripts the order).
  - `space: "not a space uri"` → ten collections asked, `parts == []`, `folderParts == []`, `failed == []`.

### 5.6a Atmosphere Groups (`BFFGroupsTests`, `AtGroupServiceTests`, `AtGroupPicturesTests`; `AuthSessionTests` "Signing in as a group")

Over `Support/GroupBackend.swift`, `/groups/*` and the hosts behind it in
memory, and `GroupRig`, a client over it with several accounts: every write
lands, any answer can be refused or held back while the account changes. It
refuses what the server and a host refuse (a method that isn't on the list, a
group's record from someone else, a role that isn't there, an empty name, a
picture too large), so a test can't pass on a call that would never land. The
rows are §2.4.15's routes (method, path, query, body in its key order, token),
§2.5's returns (approved, denied, closed, closed after approving, forged, one
carrying `session` and `did`, overtaken, the account changed before the sheet
and after it) and §2.8.17's bodies word for word. `AccountDeletionRunnerTests`
has a deletion among groups: what I added to a group's tracker space goes,
entries first; everyone else's stays; the inbox and the members spaces are never
read or written.

### 5.7 `ConnectionService`

- 45 available pages, default cap → exactly 40 requests, `capped == true`; 3 pages → `capped == false`.
- `listRepoCollections`: throw → `nil`; `{ collections: [] }` → `[]`; missing key → `[]`.
- `previewConnection` with no `collection` → `{ records: 0, entries: [], capped: false }`, no request.
- `fetchSampleFields` throw → `{ sample: nil, fields: [], count: nil }`.
- `fetchSampleFields` order (node `localeCompare`, reproduced by Swift `compare(_:locale: Locale(identifier: "en"))` on Linux):
  paths `["subjectURI","subjectid","track.id","track_id","$type","Zebra","apple"]` →
  `["$type","apple","subjectid","subjectURI","track_id","track.id","Zebra"]` (ordinal `<` would give
  `["$type","Zebra","apple","subjectURI","subjectid","track.id","track_id"]`: wrong).

### 5.8 `PostService` (from `scripts/check-sharing.mjs` + computed)

- `sendComposedPost(message: "  Join me 🏃🏽‍♀️ go  ", mentions: [{did:"did:plc:mira",handle:"mira.test"}, {did:"did:plc:jonas",handle:"jonas.test"}, {did:"did:plc:x", handle:""}])` →
  collection `app.bsky.feed.post`, rkey 13 chars, record
  `text == "Join me 🏃🏽‍♀️ go\n\n@mira.test @jonas.test"`,
  `facets == [{index:{byteStart:30,byteEnd:40}, features:[{$type:"app.bsky.richtext.facet#mention", did:"did:plc:mira"}]}, {index:{byteStart:41,byteEnd:52}, features:[{…, did:"did:plc:jonas"}]}]`,
  `langs == ["en"]`. (The mention with an empty handle is dropped; `utf8Len("Join me 🏃🏽‍♀️ go\n\n") == 30`, `utf8Len("🏃🏽‍♀️") == 17`.)
- Each facet decodes back (UTF-8 slice) to exactly `"@mira.test"` / `"@jonas.test"`; the first `byteStart == utf8Len(message + "\n\n")`.
- `sendComposedPost(message: "Hello world")` → record keys exactly `$type, text, createdAt, langs` (no `facets`, no `embed`).
- reserve for those two mentions = `2 + 11 + 12 = 25` → the clamp limit is `max(60, 275) = 275`.
- A message with `POST_MAX_GRAPHEMES − (9 + 2) − 2` = 287 code points and one mention `mira.test` → posted whole (`postBudget(...).left == 0`); a 400-code-point message without mentions → ≤ 300 code points.
- `clampPostText(301 × "x")` → 299 `x` + `"…"` (300 code points); `clampPostText(70 × "word ")` → 295 code points ending `"d word word…"`; `clampPostText("short")` → `"short"`.
- `postBudget("hi", [{handle:"mira.test"}])` → `{ used: 15, left: 285, max: 300 }`.
- OG thumb: the fetch answers `text/html` → no upload, `embed.external.thumb` absent; answers `image/png` with 2 MB → no upload; with 10 KB → one upload, thumb set; slower than 5 s → posted without a thumb.
- `createBskyPost(text: "   ")` → throws `"empty post"`; no agent/did → `"not signed in"`.

### 5.9 `BskyService` / `FriendsService`

- `searchActorsTypeahead("  ")` → `[]`, no request; a 500 → `[]`; actors lacking `displayName` → `""`.
- `searchActorsTypeahead("mira", 8, onError:)`: the index failing (429, 503, no connection, not JSON) → Bluesky's people, no `onError`, and the index not asked again for 60 s; the index finding nobody → Bluesky asked, each time; both failing, the last with a 502 → `[]` and `onError` once with message `"HTTP 502"`, with a thrown fetch → once with the transport error; one of them answering with nobody → `[]`, no `onError`; a cancelled search → `[]`, nobody else asked, the index asked by the next; an AppView chosen here → it alone; `"  "` → `[]`, no request, no `onError`.
- `getProfiles` of 26 unique DIDs plus `nil`, `""` and a duplicate → 2 requests in order (25 actors, then 1); a chunk answering 500 is skipped, the other's profiles kept.
- `loadBskyFollows(max: 200)` with pages of 100 + cursor → limits `100`, `100`, stops at 200; `max: 150` → `100`, `50`; an empty page stops; the first page 500 → `{ [], answered: false }`; the second page throwing → the first page's follows, `answered: true`.
- `loadPublicTrackerNames` of 120 DIDs → 3 queries (50, 50, 20) with `limit` 400, 400, 160; a failing chunk leaves `answered` true when another answered.

### 5.10 `FeedService` (from `check-preview-social.mjs`'s hidden-rule checks + computed)

- `loadBlockEdges(viewer: V)` over rows `[{did:V, subject_did:A}, {did:B, subject_did:V}]` → `outgoing {A}`, `incoming {B}`, one GET
  `select=did%2Csubject_did&or=%28did.eq.did%3Aplc%3Aviewer%2Csubject_did.eq.did%3Aplc%3Aviewer%29` (V = `did:plc:viewer`); a 500 answer → both empty and `onError` once.
- `loadBlockExclusion(viewer: V, extra: [E], localOutgoing: false)`, the same rows → `{E, A, B}`; `localOutgoing: true` sends the SAME `or=` query (no longer `subject_did=eq.V`) and returns `{E, B}`; no AppView → `{E}`, no request; an error answer → `{E}` and `onError` once.
- Blocks fail closed (block table answering 500, every other read answering `[]`): `loadGlobalFeed` → `[]`, `onError` once, only the block request sent (no entry query); a thrown block fetch → `[]`, `onError` once (postgrest-js sends the GET 4 times: three retries on a fetch error, §2.6); `loadFollowingFeed(followees: [A, A, ""])` → `{ [], 2 }`, `onError` once, no entry query; `loadUserFeed(did: A, viewerDid: V)` → `[]`, `onError` once; `loadEngagement` → `{ 0, false, [] }`, `onError` once (the likes and comments reads were still sent, in parallel); `loadNotificationsResult(V, localOutgoing: true)` → `{ ok: false, items: [] }`.
- `loadEngagement` with the likes answering 500 → `{ 0, false, [] }`, `onError` once; `loadUserFeed` with the entry query answering 500 → `[]`, `onError` once; signed out (`viewerDid: nil`) → no block request, only the entry query.
- Profile reads, the follow table answering 500: `loadFollowCounts(A)` → `{0, 0}`, `onError` once (two HEADs sent); `loadFollowingDids(A)` / `loadFollowerDids(A)` → `[]`, `onError` once; `loadFollowingFeed(did: V, followees: [])` → `{ [], 0 }` with NO `onError` (its own `loadFollowingDids` call takes none). The discovery view answering 500: `loadPublicTrackers(A)` → `[]`, `onError` once. Both HEADs answering `Content-Range: */3` → `{3, 3}`, no `onError`.
- `loadRelationship(V, V)` → `{nil, nil}`, no request; error answers → `{false, false}`, a request that never got an answer among them (supabase-js hands a failed fetch back as an answer with an error, so the JS `catch` is never reached; the same makes §2.8.7's "Throw" outcomes for the other AppView reads unreachable).
- `loadUserFeed(did: X)` where X is in the exclusion set → `[]` with no entry query.
- `loadFollowingFeed` with no AppView and `followees ["a","a",""]` → `followingCount == 2`; all targets blocked → `{ [], 0 }`, no entry query.
- Enrichment of entry row `{uri:U, did:"did:plc:m", handle:"m.test", tracker_uri:"T", tracker_kind:null, entry_date:"2026-10-18", value:5, created_at:null, indexed_at:"2026-10-18T19:00:00+00:00", record:{images:[{alt:"a"}]}}` with tracker row `{uri:"T", name:"Run", kind:"number", scale:0, unit:null, record:{scale:1, unit:"km", color:"moss", goal:{type:"reach"}}}`, no profile, no level, likes `[{subject:U, did:V}, {subject:U, did:BLOCKED}]`, comments `[{subject:U, did:"did:plc:s"}]`, exclusion `{BLOCKED}` →
  `actorHandle "m.test"`, `actorName "m.test"`, `actorAvatar ""`, `actorXp nil`, `actorFlair ""`, `actorSupporter false`, `substrate "number"`, `inputMethod nil`, `name "Run"`, `color "moss"`, `unit "km"`, `scale 1`, `goal {type:"reach"}`, `date "2026-10-18"`, `value 5`, `createdAt "2026-10-18T19:00:00+00:00"`, `images [{alt:"a"}]`, `likeCount 1`, `likedByMe true`, `commentCount 1`, `engagement nil`, `fields nil`.
- A tracker row missing → `name "a tracker"`, `substrate` from the entry or `"number"`.
- Phase 8 keys (web `feedService.js` at HEAD bundled with esbuild over a fake Supabase, driven through `loadGlobalFeed(viewerDid: "did:plc:me")` with no blocks; scratch `fv/feed-vectors.mjs`, `feed-vectors2.mjs`). `PL` = ``_p~iF~ps|U_ulLnnqC_mqNvxq`@``; trackers (tracker rows with `fields: null` and the record below):
  Running `{ entryMode: "workout", sport: "run", routes: { visibility: "public" }, fields: [distance (dimension "distance", unit "m", scale 3), moving (duration, "s"), hr ("bpm", visibility "private"), cadence ("spm", visibility "unlisted")] }`; Cycling `{ entryMode: "workout", sport: "ride", routes: { visibility: "private" }, fields: [distance] }`; Walks `{ entryMode: "workout", fields: [] }` (no sport); Lifts `{ entryMode: "generic", routes: { visibility: "public" }, fields: [w (dimension "mass", "g", 1)] }`; Swim (number, row `unit "m"`, `scale 3`) `{ dimension: "distance", unitOverride: "yd" }`; Posts (number) `{ dimension: "distance", unitOverride: "km", connection: { collection: "app.bsky.feed.post", metric: "count" } }`. The six-key projection (`fields`, `dimension`, `unitOverride`, `entryMode`, `sport`, `route`; a key absent from the item is left out):

  | Entry (its `record`) | Item |
  |---|---|
  | e1 Running `{ fields: [distance 10200000, moving 3130, hr 152, cadence 172, extra 1], route: { polyline: PL, trimmed: 500 } }` | `fields [distance 10200000, moving 3130, extra 1]`, `entryMode "workout"`, `sport "run"`, `route PL` |
  | e2 Running `{ fields: [distance 5000000], route: { polyline: PL } }` (no `trimmed`) | `fields [distance 5000000]`, `entryMode "workout"`, `sport "run"`; no `route` |
  | e3 Cycling, `route { PL, trimmed 500 }` | `fields [distance 40000000]`, `entryMode "workout"`, `sport "ride"`; no `route` (routes private) |
  | e4 Walks, `fields []`, `route { PL, trimmed 500 }` | `fields []`, `entryMode "workout"`; no `sport`, no `route` (routes off: no `routes` on the record) |
  | e5 Lifts, `route { PL, trimmed 500 }` | `fields [w 600000]`; no `entryMode`, no `route` (not a workout, so its `routes` count for nothing) |
  | e6 Swim, `record {}` | `fields nil`, `dimension "distance"`, `unitOverride "yd"` |
  | e7 Posts, `record {}` | `fields nil` only (connected: no measure) |

  (Each `fields` entry is `{ key, value }` as stored.) e1's keys in order: `id, uri, actorDid, actorHandle, actorName, actorAvatar, actorXp, actorFlair, actorSupporter, trackerUri, engagement, substrate, inputMethod, fieldSchema, fields, name, icon, color, unit, scale, entryMode, sport, goal, rating, date, value, title, note, choice, startedAt, endedAt, images, createdAt, indexedAt, likeCount, likedByMe, commentCount, route` (`dimension`, `unitOverride` sit after `scale` when present). The tracker select is unchanged: `uri,name,icon,kind,input_method,unit,scale,color,fields,engagement,record`. A row whose tracker row is missing, `record { fields: [hr 150], route { PL, trimmed 500 } }` → `fields [hr 150]` (no schema: nothing dropped), no `route`, `name "a tracker"`, `fieldSchema nil`.
- `loadEngagement` drops an excluded liker and commenter; `comments[i].createdAt` falls back to `indexed_at`.

### 5.11 `ChallengeService`

- `countChallengePeople`: `Content-Range */214` → `{214, true, false}`; a count of `2.7` (decoded) → `2`; `-3` → `0`; an error → `{nil, false, true}`; a space URI or `nil` → `{nil, false, false}`, no request.
- `loadOpenChallenges(exclude: [u4], blocked: [dB], viewerDid: "did:plc:v", now:)` over upcoming rows
  `u1 {substrate:"game"}` (dropped), `u2 {substrate:"number", allowlist:["did:plc:v"]}` (kept), `u3 by dB` (dropped), `u4` (dropped), `u5 {substrate:"time", allowlist:[]}` (kept), `u6 {substrate:"list", allowlist:["did:plc:z"]}` (dropped)
  → `[u2, u5]`, then the running query fills to 6; (`value` `{ name }` for a row with `record: null` can't be reached: such a row has no substrate and is dropped); `joined` from one count each (an error → 0).
- `firstFollowedIn(u, ["x", "did:plc:a", "did:plc:a"])` → `did=in.(did:plc:a)`; no rows → `nil`.
- `loadChallengeStandings` rows decode `total` from an integer or a decimal number; `rank_by` passes through. A board of 250 read for someone standing 231st: 200 rows in order and theirs last, `of: 250`, `place: 231`, three requests; for someone among the 200, one request and no `place`; for someone not on it, two; `least` sends `order=score.asc.nullslast` and counts `score=lt.`; their row failing leaves the 200.

### 5.12 Leveling, referrals, supporters, reports

From `scripts/check-referrals.mjs`, `scripts/check-moderation.mjs`, `scripts/check-social-models.mjs`:

- `toLevel({did:"d", handle:null, xp:"120", equipped_badge:null})` → `{d, nil, 120, ""}`; `xp: "abc"` → `0`; the leaderboard drops `xp == 0` rows.
- `loadLevel(A, onError:)`: a 500 answer → `nil`, `onError` once; `[]` (no row) → `nil`, no `onError`. `loadLeaderboard(onError:)`: a 500 answer → `[]`, `onError` once (query `select=did%2Chandle%2Cxp%2Cequipped_badge&order=xp.desc&limit=50`).
- `ReferralLadder.tier`: 0 → nil, 1 → Friend, 2 → Friend, 3 → Advocate, 9 → Advocate, 10 → Ambassador, 24 → Ambassador, 25 → Champion, 99 → Champion (equals `referralSteps()`' ranks: `[(1,"Friend"),(3,"Advocate"),(10,"Ambassador"),(25,"Champion")]`).
- `perks(3)` → `{3, 300, premiumSchemes true, supporter false, "Advocate"}`; `perks(10)` → `supporter true`, `"Ambassador"`; `perks(-4)` → `{0, 0, false, false, nil}`.
- `nextReward(0)` and `(2)` → `{3, "all premium color schemes"}`; `(3)`, `(9)` → `{10, "supporter perks, free"}`; `(10)` → nil.
- `readReferralCount`: error answer → nil; thrown → nil; no row → 0; `{referrals: 4}` → 4; no AppView → nil. `loadReferralCount` error → 0.
- `buildInviteLink(handle: "@alex.bsky.social")` with web origin `https://app.example` → `https://app.example/?ref=alex.bsky.social`; with `path: "challenge/x"` and params `[("c","at://did:plc:a/app.ethogram.challenge/1"), ("e","")]` → `https://app.example/challenge/x?ref=alex.bsky.social&c=at%3A%2F%2Fdid%3Aplc%3Aa%2Fapp.ethogram.challenge%2F1`.
- `captureRef(from: https://app.example/?ref=mira.bsky.social)` → `"mira.bsky.social"`, stored under `tracker-pending-ref`; a URL without `ref` → the stored value.
- `readSupporterSet(["did:plc:a","did:plc:b"])` answering `[{did:"did:plc:a"}]` → `{"did:plc:a"}`; an error answer → nil; thrown → nil; no AppView → nil (even for `[]`); `[]` with an AppView → `[]`, no request. The query reads the sql/027 view: `select=did&status=eq.active&did=in.(…)`.
- `fetchSupportInfo`: 200 `{success:true, authenticated:true, stripeConfigured:true, appStoreConfigured:false, supporter:{active:true,tier:"monthly",source:"stripe",sources:["stripe"]}}` → `{ok:true, supporter:{true,"monthly","stripe",["stripe"]}, stripeConfigured:true}`; a supporter without `sources` (an older backend) → `sources == ["stripe"]` when active, `[]` when not (24 §6.6); 200 `{success:true, supporter:null, stripeConfigured:true}` → `{ok:true, supporter:nil, true}`; 503 → unknown; 200 non-JSON → unknown; 200 `{success:false}` → unknown; no token → unknown and no request; `stripeConfigured: "yes"` → nil. `appAccountToken` and `verifyAppStore` are 24 §10.1's cases (in `SocialServicesTests`, 00 §4).
- `ReportService.reasons.map(\.value)` == `["spam","harassment","inappropriate","misleading","other"]` (== backend `REASONS`); `detailsMax == 1000`; `subjectLabels == ["account":"account","tracker":"tracker","entry":"entry","challenge":"challenge"]`; `subjectLabel("entry") == "entry"`, `subjectLabel("nope") == "content"`, `subjectLabel(nil) == "content"`.
- `submitReport` body for `{type:"entry", uri:U, did:D, collection:"app.ethogram.entry"}`, reason `spam`, details 1200 × "x" → `details` has 1000 units; details `""` → `"details": null`; `subject == nil` → no `subjectType` key (JSON drops undefined) and nulls for the rest.
- Errors: no backend → `XRPCError(nil, "not_configured", "Reporting is not configured.")`; no token → `XRPCError(401, nil, "You must be signed in to report.")`; 429 `{code:"rate_limited", error:"Too many reports. Try again later."}` → `(429, "rate_limited", that)`; 503 `{code:"not_configured"}` → `(503, "not_configured", …)`; 401 `{authenticated:false}` → `(401, nil, "Report failed (401)")`; 200 `{success:true, duplicate:true, report:{id:7}}` → returns `{id:7}`.
- `utils/moderation.js#reportFailure` (other spec) must read these: offline → `offline`; `not_configured` → `unavailable`; 401 → `signed-out`; 429 `rate_limited` → `rate-limited`; 500 or a thrown fetch → `error`.

### 5.13 Identity and hosts

- `extractPdsEndpoint({service:[{id:"#atproto_pds", type:"AtprotoPersonalDataServer", serviceEndpoint:"https://pds.example"}]})` → `"https://pds.example"`; `{service:[{id:"did:plc:x#atproto_pds", type:"AtprotoPersonalDataServer", serviceEndpoint:"https://p"}]}` → `"https://p"`; `{service:[{id:"#atproto_pds"}]}` → nil; `{service:[{id:"#x", type:"Y"}]}` → nil; nil → nil.
- `plcURL(did: "did:plc:abc", subPath: "/log")` → `https://plc.directory/did%3Aplc%3Aabc/log`; no subPath → `https://plc.directory/did%3Aplc%3Aabc`.
- `fetchDidDocument("did:web:example.com")` → GET `https://example.com/.well-known/did.json`; `"did:key:z"` → throws `"Unsupported DID method: did:key:z"`; PLC 404 → throws `"PLC directory lookup failed: HTTP 404"`.
- `setAppViewURL("https://x.example///")` → stored and read back `"https://x.example"`; `setAppViewURL(nil)` → default `https://public.api.bsky.app`.
- `resolveDidToHandle`: 200 `{handle:"handle.invalid"}` → nil and cached (a second call makes no request); 404 → nil cached; a throw → nil cached.
- `resolveHandleToDid("nobody.test")` with a 400 → throws `"Failed to resolve handle nobody.test: HTTP 400"`.
- `getRecordFromPds` 400 → throws `HTTPStatusError(400, "getRecord 400 for <did>/<collection>/<rkey>")`; 200 without `uri` → `at://did/collection/rkey`, `cid` nil, `value [:]`.

### 5.13a The sign-in lookup (`IdentityServiceTests`, P9.1)

Computed by driving `src/services/identityService.js` at `2ac5180` (node 22,
a fake `fetch`, the default hosts; scratch `ident.mjs`). `alice.test`'s
profile is `{ did: "did:plc:alice", handle: "alice.test", displayName: "Alice", avatar: "https://cdn/a.jpg" }`;
its PLC document names the PDS `https://morel.us-east.host.bsky.network`,
whose protected-resource metadata lists `https://bsky.social`.
- `resolveSignInIdentity("alice.test")` → `{ did: "did:plc:alice", handle: "alice.test", displayName: "Alice", avatar: "https://cdn/a.jpg", host: "bsky.social" }`, after exactly `https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor=alice.test`, `https://plc.directory/did%3Aplc%3Aalice`, `https://morel.us-east.host.bsky.network/.well-known/oauth-protected-resource`. The metadata answering 404 → the same, `host` from `hostLabelForPds` (`bsky.social`).
- `getProfile` and `resolveHandle` both 400 for `bob.test`, the second `{ error: "InvalidRequest", message: "Unable to resolve handle" }` → `IdentityNotFound` (`No account found for bob.test`), as for `{ error: "HandleNotFound" }` at 400 or 404; `resolveHandle` 400, 403 or 404 that says neither, 502, 408, 429 or a thrown request → `IdentityLookupFailed` (`Could not look up bob.test`); `resolveHandle` 200 `{ did: "did:plc:alice" }` → `{ did: "did:plc:alice", handle: "bob.test", displayName: nil, avatar: nil, host: "bsky.social" }`.
- `"did:plc:zzz"` with its profile 404 → `{ did: "did:plc:zzz", handle: nil, displayName: nil, avatar: nil, host: nil }` after `…getProfile?actor=did%3Aplc%3Azzz` and `https://plc.directory/did%3Aplc%3Azzz` (no `resolveHandle`). A document with no PDS → `host` nil, no metadata request.
- `loadAccountProfiles(["did:plc:a", "x", "did:plc:a", "did:web:b.test"])` sends one `https://public.api.bsky.app/xrpc/app.bsky.actor.getProfiles?actors=did%3Aplc%3Aa&actors=did%3Aweb%3Ab.test`; 404 → `[:]`; 200 `{ profiles: [{ did: "did:plc:a", handle: "handle.invalid", displayName: "A" }, { did: "nope" }] }` → `["did:plc:a": { handle: nil, displayName: "A", avatar: nil }]`; `[]` → `[:]` with no request; 30 DIDs → 25 `actors=`.
- A cancelled task → `CancellationError` from `resolveSignInIdentity` and `resolveSignInHost`, `[:]` from `loadAccountProfiles` (design rows; the JS rejects with the abort).

### 5.14 Reminders (`ReminderPlannerTests`, from `backend/scripts/check-push.mjs`, `scripts/check-reminders.mjs` + computed)

00 §5 renames the suite (was `ReminderMathTests`), and C-11 moves the maths
onto 04's check-in model: `seedFor` and `LCG` are `CheckinPRNG`'s,
`randomMinutes` and the moments `CheckinModel`'s (`occurrencesFor`),
`zonedInstant`, `localDay` and `offsetAt` `JSCalendar`'s, `reminderText`'s
title `Reminders.notificationTitle`, `isPausedAt` `Reminders.isPausedAt`,
`isStale` `Reminders.staleSeconds`, and `occurrenceRkey` the built
`occurrenceRkey(checkinId:date:n:)` (`RecordKeyTests` passes). The rows
below hold through those names; `normalizeScheduleInput` has no iOS caller
(C-11 drops `ReminderInputError`), so its row stays only as the server's
reference.

- `seedFor("mood-sample", "2026-10-12") == 4209292753`; `seedFor("evening", "2026-10-18") == 534634567`.
- `LCG(seed: 4209292753)` → `0.8589852442964911`, `0.6498305897694081`, `0.4985038968734443`.
- `randomMinutes(id: "mood-sample", date: "2026-10-12", count: 3, window: nil) == [723, 899, 1089]`;
  `randomMinutes(id: "night", date: "2026-06-10", count: 3, window: {from:"22:00", to:"02:00"}) == [1358, 1419, 1541]`.
- `momentsForDay({checkinId:"mood-sample", kind:.random, count:3, days:[1,2,3,4,5], window:{10:00,20:00}, timezone:"Europe/London"}, "2026-10-12")`
  → `[(2026-10-12, 1, 2026-10-12T11:03:00Z), (…, 2, 13:59:00Z), (…, 3, 17:09:00Z)]`.
- `zonedInstant(day, clock, tz)` (ISO of the instant):
  `("2026-10-18","20:30","Europe/London")` → `2026-10-18T19:30:00Z`; `("2026-10-26","20:30","Europe/London")` → `2026-10-26T20:30:00Z`;
  `("2026-03-08","02:30","America/New_York")` → `2026-03-08T07:30:00Z` (gap → past it);
  `("2026-11-01","01:30","America/New_York")` → `2026-11-01T05:30:00Z` (ambiguous → earlier);
  `("2026-10-25","01:30","Europe/London")` → `2026-10-25T00:30:00Z`; `("2026-03-29","01:30","Europe/London")` → `2026-03-29T01:30:00Z`;
  `("2026-10-18","08:00","Asia/Kolkata")` → `2026-10-18T02:30:00Z`; `("2026-10-18","08:00","Asia/Kathmandu")` → `2026-10-18T02:15:00Z`;
  `zonedInstant("2026-10-18", 1500, London)` → `2026-10-19T00:00:00Z`; `zonedInstant("2026-02-30", 600, UTC)` → nil.
- `localDay(2026-10-18T23:30Z, London) == "2026-10-19"`, `(…, New_York) == "2026-10-18"`;
  `offsetAt(2026-07-01T12:00Z, Australia/Lord_Howe) == 10.5 h`, `(2026-12-01T12:00Z) == 11 h`;
  `isValidTimeZone("Europe/London")`, `("UTC")` true; `("Mars/Olympus")`, `("")`, `(nil)` false.
- `LONDON_EVENING = {checkinId:"evening", name:"Evening", kind:.times, count:2, days:[], times:["07:00","20:30"], timezone:"Europe/London", paused:false}`:
  `nextMoment(after: 2026-10-18T19:20Z)` → `(2026-10-18, 2, 19:30Z)`; after that → `(2026-10-19, 1, 06:00Z)`; after `a.at − 1` → `a`;
  after `2026-10-25T08:00Z` → `2026-10-25T20:30Z`; weekdays `[1…5]`, `times ["07:00"]`, count 1, after Friday `2026-10-23T07:00Z` → `(2026-10-26, …, 07:00Z)`;
  `days [7]` after `2026-10-19T12:00Z` → date `2026-10-25`; `times []` → nil; kind `count` → nil; zone `"Nowhere/Land"` → nil.
- `random` window `22:00–02:00`, Berlin: `momentsForDay(…, "2026-06-10")` → 3 moments all dated `2026-06-10`; after `2026-06-10T22:01Z` the next moment is the earliest later moment of the 10th's or the 11th's windows; 200 successive `nextMoment` calls in New York across October–November strictly increase.
- `isStale(at, at + 29 min) == false`, `(at + 31 min) == true`; `isPausedAt(paused:true)` true; `pausedUntil 2026-10-20T00:00Z` at `2026-10-18T19:30Z` → true; `pausedUntil 2026-10-01T00:00Z` → false.
- `occurrenceRkey("evening", "2026-10-18", 2) == "evening-2026-10-18-2"`; `("Evening", …)` and `(…, 0)` → nil.
- `reminderText`: `"Evening"` → `"Time for your evening check-in"`; `"Evening check-in"` → same; `"Weekend review"` → `"Time for your weekend review check-in"`; `"AM meds"` → `"Time for your AM meds check-in"`; `"PT with Sam"` → `"Time for your PT with Sam check-in"`; `"Weekend Review"` → `"Time for your weekend Review check-in"`; `""`/nil → `"Time for your check-in"`.
- `payload({checkinId:"evening", name:"Evening"}, (2026-10-18, 2, 1792351800000))` →
  `{"v":1,"kind":"checkin-reminder","title":"Time for your evening check-in","body":"","url":"/check-in/evening","tag":"checkin-evening","checkinId":"evening","date":"2026-10-18","n":2,"at":1792351800000}`.
- `normalizeScheduleInput({checkinId:"evening", name:"Evening", kind:"times", count:1, days:[7,1,1,9], times:["20:30","7:00","20:30","25:00"], timezone:"Europe/London"})`
  → `days [1,7]`, `times ["07:00","20:30"]`, `window nil`, `paused false`, `pausedUntil nil`; random with window `{22:00, 02:00}` and `times ["09:00"]` → keeps the window, `times []`;
  window `10:00–10:00`, kind `anytime`/`count`, `times []`, id `"Evening!"`, zone `"Not/AZone"`, `nil`, `[]` → refused; `count 99`, 200-char name, `paused "yes"`, `pausedUntil "2026-10-20T00:00:00Z"` → `24`, 64 code points, `false`, `"2026-10-20T00:00:00.000Z"`.
- Parity (`check-reminders.mjs`): for the five cases there (EVENING with `["20:30"]`; times ×2 on days `[6,7]` with three device times; MOOD with no window; MOOD `22:00–02:00`; random ×24 `06:00–23:30`), `momentsForDay` over 21 days from `2026-10-12` equals the check-in model's `occurrencesFor(...).filter(at)` moments.
- Planner: `LocalReminderPlanner(horizonDays: 7, cal: JSCalendar(timeZone: Europe/London)).plan([LONDON_EVENING], now: 2026-10-18T19:20Z)` → 14 requests, first `checkin.evening.2026-10-18.2` at `2026-10-18T19:30Z`, second `checkin.evening.2026-10-19.1` at `06:00Z`, last `checkin.evening.2026-10-25.1` at `2026-10-25T07:00Z` (after the clocks go back); with `pausedUntil 2026-10-20T00:00Z` → 11, first `2026-10-20.1`; an occurrence marked finished drops exactly its request; a `limit` of 5 keeps the 5 earliest across all schedules.

### 5.15 Backend checks for the native redirect (built in S0.5: `backend/scripts/check-native-auth.mjs`, 262 checks)

Run by `cd backend && npm run check` (262 of 262 pass). With
`FRONTEND_URL=https://app.example`, `NATIVE_REDIRECT_URIS=app.ethogram://oauth/callback`
and `NATIVE_HTTPS_REDIRECTS=https://app.example/oauth/native,https://login.example/oauth/native`;
every redirect is a 307. The rows this section first proposed, as built:
- `isAllowedNativeRedirect("app.ethogram://oauth/callback")` true; false for the same with `?x=1`, `?signin=n1` (no nonce can ride it), `#f`, a bare `?` or `#`, a trailing `/`, space, tab or newline; for `app.ethogram://evil/callback`, `…//oauth/other`, `other.app://oauth/callback`, `tracker://oauth/callback` (the old address), `https://app.example/`; and for the forms a parser reads as the same address (`APP.ETHOGRAM://oauth/callback`, `…//OAUTH/callback`, `…/oauth/./callback`, `…/oauth/x/../callback`, `…/oauth/call%62ack`). A non-string (an array, an object, nil, `""`, 0) → false.
- `isAllowedFrontend` refuses every opaque origin (`app.ethogram://…`, `tracker://…`, `data:`, `file:`, `javascript:`, `about:blank`, `blob:null/…`) and `blob:https://app.example/1234`; with `FRONTEND_URL=tracker://x` it still admits nothing; `isAllowedRedirect("https://app.example/s?x")` and `("https://app.example/profile/x?tab=1&signin=0123")` true. Both lists unset: `isAllowedRedirect` equals `isAllowedFrontend` on every sample.
- login: the scheme address → 200 `{ success, authUrl, handle, message }`, state `{ redirect_uri, timestamp }`, `prompt: 'consent'`, and nothing else passed on (`prompt=none`, `display`, `login_hint` dropped); without `Accept: application/json` a 307 to the authorize URL. `evil://x`, `…?signin=n1`, `#f`, `tracker://oauth/callback`, the upper-case scheme, `data:`, `blob:`, another host, or `redirect_uri` given twice → 400, before the account's server is asked.
- callback success with the scheme address in state → `Location: app.ethogram://oauth/callback?session=<64 hex>&did=did%3Aplc%3Aalice`; with a web state `https://app.example/profile/x?signin=n1` → `…?signin=n1&session=<64 hex>&did=did%3Aplc%3Aalice` (the nonce kept).
- callback denial with the scheme address in state → `app.ethogram://oauth/callback?error=Denied` at once (no replay wait, the state row spent, no session made); no `error_description` → `…?error=access_denied`; a web sign-in's denial → `https://app.example/?error=Denied`; a spent or unknown state, or a `state` param written as our JSON, → the root.
- an unknown state → `https://app.example/?error=This+sign-in+link+has+expired+or+was+already+used.+Please+sign+in+again.`; a replay (same user agent within 5 minutes) → the same native Location, no second session; another user agent → the expired-link error at the root.
- Pinned first, with both lists unset (the web's answers, unchanged): `?error=access_denied&error_description=User%20denied%20it` → `https://app.example/?error=User+denied+it` (the state row left alone); a failed exchange → `https://app.example/?error=Authentication+failed%3A+boom%2C+a%2C+b`; a state naming the native address → the web root with the session (refused as a redirect).

Added by S0.5, beyond the first proposal:
- Each list's entry rules (§2.5): `app.ethogram:/callback` is a URI too; `https://app.example/oauth/native/` is its own address; ignored, each with a warning naming its env var: `myapp://cb`, `javascript://…`, any query, fragment, user or port, `https://APP.example/oauth/native` (the warning says how to write it), `localhost`, `.local`, an IP, `[::1]`, a dotless host, the site's root, more than 512 characters, and an entry put in the other list. A scheme list set → a start-up warning that any app can claim a scheme.
- `nativeRedirectKind`: each list's own entries only; an https entry on another host is a redirect but never a frontend, and nothing else on that host is.
- login, the https kind: 200 with no param passed on and no prompt, its server's metadata never read, even for a server that lists no `consent`; any other address on FRONTEND_URL's origin is the web's, params and all.
- login, the scheme kind: `prompt_values_supported` without `consent`, empty or absent → `400 { success: false, code: 'NATIVE_CONSENT_UNSUPPORTED', error: … }` with no sign-in started and no state stored (also without `Accept: application/json`, never a redirect); a web sign-in never asks; a server that can't be resolved → 500.
- callback, the https kind: the session, a repeat, a denial and a failed exchange each land at the exact address; with the https kind alone a denial still goes back to the app.
- failures after the state was read → back to the app, never with a session (`…?error=Supabase+client+not+available` when the session can't be kept).
- step-up (§2.4.13): the scheme or https address → 200 `authUrl`, state `{ redirect_uri, expect_did, … }`, no prompt; the callback hands the new session to the app, or the other-account error with no session; a variant address → 400 `BAD_REDIRECT`; no session → 401; both lists unset → `BAD_REDIRECT` as before, the web's step-up unchanged.
- the library's `OAuthCallbackError` carries our state on a denial, none for an unknown state; `handleCallback` keeps it as `appState`.
- every Location: a session only at an allowed address and never beside an error; no session token reaches a log.
- the client metadata's `redirect_uris` is the BFF's https callback alone, no native address in it.

### 5.16 The sign-in trip (`CallbackQueryTests`; plus web-only reference vectors)

`CallbackQuery.read` reproduces `readCallbackQuery` (every row below computed
by running `oauth-client-backend.js` at `71efad6` in node 22; the Swift
`query` is the JS `search` without its `?`):

| Input | found | session | did | signin | error | query |
|---|---|---|---|---|---|---|
| `?x=1&signin=n1&session=T&did=D` | true | `T` | `D` | `n1` | `""` | `x=1` |
| `?signin=n1?error=access_denied` | true | `""` | `""` | `n1` | `access_denied` | `""` |
| `?tab=1&signin=n1?error=x` | true | `""` | `""` | `n1` | `x` | `tab=1` |
| `?x=1?signin=n2?error=y` (only the first extra `?` splits) | true | `""` | `""` | `n2?error=y` | `""` | `x=1` |
| `""`, nil | false | `""` | `""` | `""` | `""` | `""` |
| `?group=at%3A%2F%2Fx` | false | `""` | `""` | `""` | `""` | `group=at%3A%2F%2Fx` |
| `?session=` | true | `""` | `""` | `""` | `""` | `""` |
| `session=T&did=did%3Aplc%3Aa` (no `?`) | true | `T` | `did:plc:a` | `""` | `""` | `""` |
| `?error=User+denied+it`, `?error=User%20denied%20it` | true | `""` | `""` | `""` | `User denied it` | `""` |
| `?q=a b&ref=mira.test&session=T` | true | `T` | `""` | `""` | `""` | `q=a+b&ref=mira.test` |
| `?a=~&b=%7E&c=x%2By` | false | `""` | `""` | `""` | `""` | `a=%7E&b=%7E&c=x%2By` |
| `?session=T1&session=T2&did=D` (the first wins, all removed) | true | `T1` | `D` | `""` | `""` | `""` |
| `?ref=mira&signin=n1&session=T&did=did%3Aplc%3Aalice&error=` | true | `T` | `did:plc:alice` | `n1` | `""` | `ref=mira` |

- `stripped(https://app.example/profile/did:plc:mira?session=TOKEN&did=did:plc:evil&tab=1#x)`
  → `https://app.example/profile/did:plc:mira?tab=1#x` (the web's `replaceState`
  target is `/profile/did:plc:mira?tab=1#x`);
  `…/challenge/did:plc:a/3k?ref=%40mira&signin=n1` → `…/challenge/did:plc:a/3k?ref=%40mira`
  (the pending `ref` still captured afterwards); a URL with none of the four
  (`…/friends/groups?group=at%3Aspace%2Fdid%3Aplc%3Aa%2Fapp.ethogram.group%2F3kg`)
  is returned unchanged.
- `completeSignIn(app.ethogram://oauth/callback?session=abc&did=did%3Aplc%3Ax)` reads
  `session "abc"`, `did "did:plc:x"` (§5.2 row 2). Design check (the §2.5
  rule, not a JS vector): a universal link carrying
  `?session=abc&did=did:plc:x` handed to the router → stripped, no token
  written, `tokens.activeDid()` unchanged, no `/oauth/session` request.

Web-only (not ported; the reference behaviour of `addPendingSignIn` and
`claimPendingSignIn`, `t0 = 1_800_000_000_000`, `W = SIGN_IN_WINDOW_MS = 900000`):

- `addPendingSignIn(null, "n1", t0)` → `[{n1, t0}]`; then `("n2", t0+1000)` →
  `[{n1, t0}, {n2, t0+1000}]`; adding `n1` again at `t0+2000` →
  `[{n2, t0+1000}, {n1, t0+2000}]` (moved to the end); adding `n3` at `t0+W`
  → `[{n2, t0+1000}, {n3, t0+W}]` (`n1` stale); nine adds `m0…m8` at
  `t0+i` → `["m4","m5","m6","m7","m8"]`; over `[{nonce:"a"}, "junk", null,
  {nonce:"", at:t0}, {nonce:"f", at:t0+61000}, {nonce:"g", at:t0+60000}]`
  adding `n` at `t0` → `[{g, t0+60000}, {n, t0}]`.
- `claimPendingSignIn` over `[{n1, t0}, {n2, t0+1000}]`: `n1` at `t0+60000` →
  `{ ok: true, pending: [{n2}] }`; `n1` at `t0+W−1` → ok; `n1` at `t0+W` →
  `{ ok: false, pending: [{n2}] }` (n1 stale, dropped); `"nope"`, `""`, null
  at `t0` → `{ ok: false }` with both kept. `[{n2, t0+1000}]` claiming `n1`
  again → `{ ok: false, pending: [{n2}] }`. `[{nonce:"n9"}, "junk", null,
  {nonce:"n8", at:"x"}]` claiming `n9` → `{ ok: false, pending: [] }`. Dated
  ahead: `{n7, t0+600000}` at `t0` → `{ ok: false, pending: [] }`;
  `{n7, t0+60000}` → ok; `{n7, t0+60001}` → not. A non-array → `{ ok: false, pending: [] }`.

### 5.17 Scopes and step-up (#166)

**`WriteAccessTests`** (`Tests/TrackerKitTests/Net/`). `AccessWords.words(for:)`,
from `hooks/useWriteAccess.js#accessWords` at HEAD (esbuild bundle; scratch
`fv/wa-run.mjs`), the error given by its `code` and `retryAfter`:

| Error | Words |
|---|---|
| `SCOPE_PENDING`, `retryAfter` 600 | `Your account’s server needs a moment to see this connection. Try again in about 10 minutes.` |
| `SCOPE_PENDING`, 360 | `… Try again in about 6 minutes.` (the same first sentence) |
| `SCOPE_PENDING`, 61 | `… Try again in about 2 minutes.` |
| `SCOPE_PENDING`, 60; 30; none | `… Try again in about 1 minute.` |
| `TOO_MANY_NEW` | `You’ve connected a lot of new kinds of records today. Try again tomorrow.` |
| `REGISTRY_FULL`, `REGISTRY_UNAVAILABLE` | `The app can’t connect new kinds of records right now. Try again later.` |
| `COLLECTION_REFUSED` | `That kind of record can’t be connected.` |
| `FRONTEND_SESSION_INVALID`, `OAUTH_SESSION_MISSING` | `Sign in again first, then try once more.` |
| `BAD_REDIRECT`, no code, nil | `That didn’t start. Check your connection and try again.` |

`grantAllowsWrite` and the client rows: §5.2 rows 22 to 31.

`allowedFor` and the list form of `AuthSession.hasWriteAccess` (P10, D-31).
No bench asserts `allowedFor` (check-library L339, "access: the write
grants each library asks for", asserts only `grantAllowsWrite` and
Films' four collections): computed with Node 22 from
`hooks/useWriteAccess.js` at `7ad3c23` (esbuild; React and `useAuth`
stubbed, `hasWriteAccess` the client's `grantAllowsWrite` over the grant
given; scratch `writeaccess.mjs`). `BASE` is the base grant (§2.4.14);
Films is Popfeed's four in `LIBRARIES` order (`social.popfeed.feed.log`,
`…review`, `…listItem`, `…list`); signed in unless said.

| Collections, grant | `hasWriteAccess` |
|---|---|
| `[buzz.bookhive.book]`, `BASE` | false |
| `[buzz.bookhive.book]`, `BASE + repo:buzz.bookhive.book` | true (the web's bare string is the same) |
| Films, `BASE + repo:buzz.bookhive.book` | false |
| Films, `BASE` + log, review, listItem (no list) | false |
| Films, `BASE` + all four | true |
| Films, grants unknown (nil) | nil |
| `[]` | false (nothing asked) |
| `["", buzz.bookhive.book]` (the web's `[null, '', …]`), `BASE + repo:buzz.bookhive.book` | true (the empty ones dropped) |
| `[app.ethogram.entry, buzz.bookhive.book]`, `BASE` | false |
| `[app.ethogram.entry, app.bsky.feed.post]`, `BASE` | true |
| Films, all four granted, signed out | false |

`allowedFor` over the answers for `[a, b]` (or `[a, b, c]`): `true, true`
→ true; `true, nil` → nil; `nil, false` → false; `true, false, nil` →
false; `nil, true` → nil. `ask()`'s three ends and its guard, through
the hook (14's sheet model ports the `already`, `SCOPE_PENDING` and `[]`
cases as 14 §5.5 rows 13 to 15; the `redirecting` end is the web's, the
app's step-up being a sheet that comes back, §2.2): Films, the step-up
answering `already` → one `requestAccess` with the four in order (and on
the web the sheet's `returnPath`, `trackerPath(tracker.uri)`: for
`at://did:plc:me/app.ethogram.number/books`,
`/profile/did:plc:me/app.ethogram.number/books`), resolves true,
`asking` false; answering `redirecting` → never resolves, `asking` stays
true; Books, a throw with `code: SCOPE_PENDING, retryAfter: 600` →
resolves false, `asking` false, the error `Your account’s server needs a
moment to see this connection. Try again in about 10 minutes.`,
`retryAfter` 600; `[]` → resolves false, no request.

**Backend reference vectors** (web-only, Node; not ported). They pin the
answers the client above reads, computed before S0.5; S0.5 kept every web
answer here, changed the three rows marked "(before S0.5)" for a listed
native address (`check-native-auth.mjs` pins the new ones, §5.15), and
moved every redirect from 302 to 307 (Vercel's `res.redirect` default; the
code is unchanged). Computed by `require`-ing the HEAD copies of
`backend/api/oauth/{step-up,proxy,upload-blob,session,callback,login}.js`
and `backend/api/client-metadata.js` with the real `lib/config.js`,
`lib/scopes.js` and `lib/scope-registry.js`, and stubs for
`lib/oauth-client` (`validate`, `restoreSession`, `grantedScope`,
`forgetGrant`, `generateLoginUrl`), `lib/oauth-storage`, `lib/supabase` (the
registry tables) and `@atproto/api` (scratch `be/harness.cjs`, `stepup.cjs`,
`stepup2.cjs`, `others.cjs`, `meta.cjs`, `login.cjs`), with
`FRONTEND_URL=https://app.example`; `BASE` = the 26 base words.

`POST /oauth/step-up` (`ok` = `redirect_uri: "https://app.example/trackers/x/edit?signin=abc"`):

| Request | Status | Body |
|---|---|---|
| no `Authorization` | 401 | `{ success:false, error:'Missing or invalid authorization header' }` |
| session store transient | 503 | `{ success:false, error:'Session validation temporarily unavailable, please retry', code:'VALIDATION_TRANSIENT_ERROR' }` |
| token unknown | 401 | `{ success:false, error:'Invalid or expired session', code:'FRONTEND_SESSION_INVALID' }` |
| GET | 405 | `{ success:false, error:'Method not allowed' }` |
| `redirect_uri: "app.ethogram://oauth/callback"` (before S0.5; now 200 `{ success, authUrl, collections }` when it is listed, state `expect_did` the caller's DID, no prompt) | 400 | `{ success:false, error:'Invalid redirect_uri. Must be an allowed frontend URL.', code:'BAD_REDIRECT' }` |
| `redirect_uri: "https://evil.example/"` | 400 | the same |
| `ok` as `redirect_url` (the alias), `collections: []` | 400 | `{ success:false, error:'Name at least one collection.', code:'NO_COLLECTIONS' }` |
| 11 collections | 400 | `{ success:false, error:'Ask for at most 10 collections at a time.', code:'TOO_MANY' }` |
| `["com.atproto.x.y"]` | 400 | `{ success:false, error:"Can't connect com.atproto.x.y.", code:'COLLECTION_REFUSED', collection:'com.atproto.x.y', reason:'reserved' }` |
| `["app.ethogram.newthing"]` | 400 | the same shape, `reason:'app-namespace'` |
| `["nope"]` | 400 | the same shape, `reason:'not-an-nsid'` |
| grant `BASE`, `["app.ethogram.entry"]` | 200 | `{ success:true, already:true, collections:[] }` |
| grant `BASE + repo:fm.teal.alpha.feed.play`, `[fm, "app.ethogram.entry"]`; or `[fm]` sent as a JSON string body | 200 | `{ success:true, already:true, collections:[] }` |
| grant `BASE`, `["app.bsky.feed.post"]` | 200 | `{ success:true, authUrl, collections:['app.bsky.feed.post'] }`; scope ends `blob:image/*`, `repo:app.bsky.feed.post?action=create&action=update`, `repo:app.bsky.feed.post` (the base grant can't delete a post) |
| grant `BASE`, `[fm]`, registered 20 min ago | 200 | `{ success:true, authUrl:'https://pds.example/oauth/authorize?request_uri=urn%3Aietf%3Aparams%3Aoauth%3Arequest_uri%3Areq-1', collections:['fm.teal.alpha.feed.play'] }`; `generateLoginUrl("did:plc:me", …)`, scope ends `…, repo:fm.teal.alpha.feed.play`; state keys `redirect_uri, timestamp, expect_did, add` with `expect_did: "did:plc:me"`, `add: [fm]` |
| a new NSID `xyz.statusphere.status`, the AS answering `undeclaredScope` | 409, `Retry-After: 600` | `{ success:false, code:'SCOPE_PENDING', error:'Your account’s server hasn’t picked up this connection yet. Try again in a few minutes.', collections:['xyz.statusphere.status'], retryAfter:600 }`; the registry now lists it |
| `[fm]` registered 20 min ago, `undeclaredScope` | 409, `Retry-After: 30` | the same, `collections:[fm]`, `retryAfter:30` |
| `[fm]` registered 4 min ago, `undeclaredScope` | 409, `Retry-After: 360` | `retryAfter:360` |
| a new NSID, 10 already registered today | 429 | `{ success:false, error:'You’ve connected a lot of new kinds of records today. Try again tomorrow.', code:'TOO_MANY_NEW' }` |
| a new NSID, the registry unreachable | 503 | `{ success:false, error:'The app can’t record new connections right now.', code:'REGISTRY_UNAVAILABLE' }` |
| grant unreadable, `["app.ethogram.entry"]` | 200 | `authUrl`, `collections:[]`, scope = `BASE` (an unknown grant is never `already`) |
| old grant `atproto repo:app.ethogram.entry repo:fm`, `[fm]` | 200 | `authUrl`, `collections:[]`, scope `BASE … repo:fm.teal.alpha.feed.play` (the base is missing, so it signs in again keeping fm) |
| grant `BASE + repo:fm`, `org.example.kept` wanted earlier and registered, `["xyz.statusphere.status"]` | 200 | `collections:['xyz.statusphere.status']`, scope ends `…, repo:fm.teal.alpha.feed.play, repo:org.example.kept, repo:xyz.statusphere.status`; with `org.example.kept` wanted but not registered, the same minus `repo:org.example.kept` (`requestScope` drops a word the metadata doesn't declare) |
| grant `BASE + repo:app.bsky.feed.post`, `[fm]` registered 20 min ago | 200 | `collections:[fm]`, scope ends `blob:image/*, repo:app.bsky.feed.post?action=create&action=update, repo:fm.teal.alpha.feed.play` (the earlier whole `repo:app.bsky.feed.post` is not kept: `beyondBase`, §2.4.13) |
| grant `BASE`, `["app.bsky.feed.post"]`, the AS answering `undeclaredScope` | 409, `Retry-After: 600` | `collections:['app.bsky.feed.post']`, `retryAfter:600` (no registration date: the whole window) |
| (P10) grant `BASE`, Films' four | 200 | `{ success:true, authUrl, collections: <the four> }`; scope = `BASE`, then `repo:social.popfeed.feed.log`, `…review`, `…listItem`, `…list`; state `add` the four. Nothing registered (an integration) |
| (P10) grant `BASE`, `["buzz.bookhive.book"]` | 200 | `collections:['buzz.bookhive.book']`; scope `BASE` then `repo:buzz.bookhive.book` |
| (P10) grant `BASE + repo:buzz.bookhive.book`, `["buzz.bookhive.book"]`; grant `BASE` + Films' four, Films' four | 200 | `{ success:true, already:true, collections:[] }` |
| (P10) grant `BASE + repo:buzz.bookhive.book`, Films' four | 200 | `collections:` the four; scope `BASE`, then `repo:buzz.bookhive.book` (kept), then the four |
| (P10) grant `BASE` + log, review, listItem, Films' four | 200 | `collections:['social.popfeed.feed.list']`; scope `BASE`, then `repo:social.popfeed.feed.listItem`, `…log`, `…review` (the grant's, sorted), then `…list` |
| (P10) grant `BASE`, Films' four, the AS answering `undeclaredScope` | 409, `Retry-After: 600` | `{ success:false, code:'SCOPE_PENDING', error:'Your account’s server hasn’t picked up this connection yet. Try again in a few minutes.', collections: <the four>, retryAfter:600 }` (no registration date: the whole window) |
| (P10) grant unreadable, Films' four | 200 | `collections:` the four; scope `BASE` then the four |
| `generateLoginUrl` fails another way (the resolver throwing `Failed to resolve identity: did:plc:me`) | 500 | `{ success:false, error:'Failed to initiate OAuth flow: Failed to resolve identity: did:plc:me' }` (the real `generateLoginUrl` prefixes every authorize failure, §2.4.1) |

`/oauth/proxy` and `/oauth/upload-blob`:

| Request | Status | Body |
|---|---|---|
| `createRecord` fm, grant `BASE` | 403 | `{ success:false, error:"This sign-in can't write fm.teal.alpha.feed.play records yet.", code:'SCOPE_MISSING', collection:'fm.teal.alpha.feed.play', actions:['create'], base:false }`; the PDS is not called |
| `putRecord` number, grant `atproto repo:app.ethogram.entry` | 403 | `{ …, error:"This sign-in can't write app.ethogram.number records yet.", collection:'app.ethogram.number', actions:['create','update'], base:true }` |
| `applyWrites` with a `#delete` of `app.bsky.feed.post`, grant `BASE` | 403 | `{ …, collection:'app.bsky.feed.post', actions:['delete'], base:false }` |
| `putRecord` entry, grant `BASE`; or grant unreadable | 200 | `{ success:true, data:{ uri, cid } }` (unknown grant: sent to the PDS) |
| the PDS answers `Missing required scope "repo:app.ethogram.entry?action=delete"` | 403 | `{ …, error:"This sign-in can't write app.ethogram.entry records yet.", collection:'app.ethogram.entry', actions:['delete'], base:true }`; `forgetGrant("did:plc:me")` |
| the PDS answers `Missing required scope "rpc:app.bsky.actor.getProfile?aud=*"` | 403 | `{ success:false, error:'Missing required scope "rpc:app.bsky.actor.getProfile?aud=*"', code:'SCOPE_MISSING' }` |
| the PDS answers `Missing required scope "repo?collection=fm.teal.alpha.feed.play&action=create"` | 403 | `{ …, collection:'fm.teal.alpha.feed.play', actions:['create'], base:false }` |
| upload `application/octet-stream`, grant `BASE` | 403 | `{ success:false, error:"This sign-in can't upload application/octet-stream files.", code:'SCOPE_MISSING', blob:'application/octet-stream' }` |
| upload `video/mp4`, grant `BASE` | 403 | the same with `video/mp4` |
| upload `image/jpeg`, grant `BASE`; or octet-stream with the grant unreadable | 200 | `{ success:true, data:{ blob:{ $type:'blob', ref:{ $link }, mimeType, size } } }` |
| the PDS answers `Missing required scope "blob:image/*"` | 403 | `{ success:false, error:'Missing required scope "blob:image/*"', code:'SCOPE_MISSING' }` |
| the PDS answers `Token is invalid` | 401 | `{ success:false, error:'Session expired. Please re-authenticate.', code:'SESSION_EXPIRED' }` |

`GET /oauth/session`: the 200 body's keys in order `success, authenticated,
oauthSessionMissing, capabilities, grants, user`; grant `BASE` →
`grants: { scope: BASE, generic: false, anyCollection: false, collections: ['app.bsky.feed.post'], missingAppCollections: [], images: true }`;
`BASE + repo:fm` → `collections: ['app.bsky.feed.post', 'fm.teal.alpha.feed.play']`;
the profile read is `GET https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor=did%3Aplc%3Ame`
with a timeout signal, its fields spread into `user`; a grant that can't be
read → `grants: null`, `oauthSessionMissing: false`; no OAuth session after
three tries → 200, `oauthSessionMissing: true`, `grants: null`, `user: { did }`
when the profile read fails too (2400 ms of restore waits).

`GET /oauth/callback` (state from step-up: `redirect_uri` `ok`, `expect_did: "did:plc:me"`, `add: [fm]`):
the account that came back is `did:plc:other` → 307
`https://app.example/trackers/x/edit?signin=abc&error=You+signed+in+as+a+different+account.+Nothing+changed%3B+try+again+with+the+account+you+use+here.`
(no session made); it is `did:plc:me` → 307
`https://app.example/trackers/x/edit?signin=abc&session=tok-new&did=did%3Aplc%3Ame`,
after `forgetGrant("did:plc:me")` and `rememberWanted` of `[fm]`. A native
redirect in the state (before S0.5) → `https://app.example/?session=tok-new&did=did%3Aplc%3Ame`
(the web fallback); since S0.5 a listed one → `app.ethogram://oauth/callback?session=<token>&did=did%3Aplc%3Ame`
(§2.5).

`GET /oauth/login`: no wanted collections → the scope is `BASE` (a caller's
`scope=atproto transition:generic` is ignored); `fm` and an undeclared
`org.example.undeclared` wanted → the scope ends `…, repo:fm.teal.alpha.feed.play`
(the undeclared one dropped); the AS answering `undeclaredScope` → a second
`generateLoginUrl` with `BASE`, 200; `redirect_uri=app.ethogram://oauth/callback`
before S0.5 → 400 `{ success:false, error:'Invalid redirect_uri. Must be an allowed frontend URL.' }` (no code);
since S0.5, listed → 200 with `prompt: 'consent'` (§2.5), unlisted → that 400.

`GET /oauth-client-metadata.json` (`vercel.json` rewrites it to
`/api/client-metadata`; two registered NSIDs, `fm.teal.alpha.feed.play`
and `com.atproto.bad.one`; no private keys): keys in order `client_id, client_name,
client_uri, policy_uri, tos_uri, redirect_uris, grant_types, scope,
response_types, application_type, token_endpoint_auth_method,
dpop_bound_access_tokens` (with a private key, `OAUTH_PRIVATE_KEY_1` to `_3`,
`token_endpoint_auth_method: 'private_key_jwt'` and then
`token_endpoint_auth_signing_alg: 'ES256'`, `jwks_uri: <baseUrl>/jwks.json`
after `dpop_bound_access_tokens`; without them `'none'`); the scope ends `blob:image/*`,
`repo:app.bsky.feed.post?action=create&action=update`,
`repo:app.bsky.feed.post`, then `repo:buzz.bookhive.book`,
`repo:social.popfeed.feed.log`, `repo:social.popfeed.feed.review`,
`repo:social.popfeed.feed.listItem`, `repo:social.popfeed.feed.list`,
then `repo:fm.teal.alpha.feed.play` (the bad one dropped; recomputed at
`7ad3c23` with `declaredScope({ registered: [fm, com.atproto.bad.one] })`);
with `ENABLE_SPACES=true` the two `space:` words
(`space:app.ethogram.personal?manage=create&manage=update&manage=delete`,
`space:app.ethogram.group?authority=*&manage=create&manage=update&manage=delete`)
come after `repo:app.bsky.feed.post?action=create&action=update` and before
the bare `repo:app.bsky.feed.post`; headers `Content-Type: application/json`,
`Cache-Control: no-store, no-cache, must-revalidate`. `policy_uri` / `tos_uri`
(#168) by `FRONTEND_URL`:

| `FRONTEND_URL` | `policy_uri` | `tos_uri` |
|---|---|---|
| `https://app.example`, `https://app.example/some/path` | `https://app.example/privacy` | `https://app.example/terms` |
| `app.example.com` | `https://app.example.com/privacy` | `https://app.example.com/terms` |
| `http://app.example`, `https://localhost:5173`, `https://tracker.local`, `http://localhost:5173`, `not a url`, unset | absent | absent |

`scripts/check-oauth-scopes.mjs` at `7ad3c23`: 62 checks in 9 groups, all
pass. Ten of them, in L79 ("declared scope: base, integrations,
registered"), are Bookhive's and Popfeed's five collections: each declared
for a step-up (L85) and none asked for at sign-in (L86).

The P10 step-up rows above were computed with Node 22 by `require`-ing
`backend/api/oauth/step-up.js` at `7ad3c23` with the real `lib/config.js`,
`lib/scopes.js` and `lib/scope-registry.js`, `lib/oauth-client`
(`grantedScope`, `generateLoginUrl`) and `lib/oauth-storage` stubbed, and
no Supabase (so nothing wanted or registered; scratch `be/stepup176.cjs`),
`FRONTEND_URL=https://app.example`.

---

## 6. Open questions (for the owner)

1. **Native callback** (I-61): S0.5 answered the kind: a claimed https address (`NATIVE_HTTPS_REDIRECTS`) is the one to use, `app.ethogram://oauth/callback` (C-15) the fallback with its forced consent page. Still the owner's: the https host and path (a path on the web app's own host, e.g. `https://<frontend>/oauth/native`, safe only under §2.5's two conditions, or another host), its `apple-app-site-association` file and the Team ID, and a check on a Mac that an `.https` callback needs the `webcredentials:` associated domain; and whether to add the one-time code exchange (§2.5, I-10, not built) instead of `?session=` in the redirect. The web's `?signin=` nonce (P6.19) does not change this: the port's equivalent is structural (no URL type, every other received URL stripped, §2.5), and the exchange is still the only answer to the token in a redirect log.
2. **Sign-out scope**: `/oauth/logout` deletes every frontend session of the DID, so signing out on the iPhone signs the web app out too (and vice versa). Keep, or add a "this device only" logout?
3. **30-day fixed session**: the BFF token never renews; users re-sign-in monthly on every device. Add sliding expiry or a renew endpoint?
4. **Reminders**: confirm local notifications replace web push on iOS (no APNs in the backend; D-1 then holds without exception) and the native copy (spec 11 §7.4).
5. **Supporters on iOS**: decided (I-6, 2026-10-20; C-93): StoreKit 2 through the App Store endpoints, 24 owns it, and its backend is built (S0.7). Nothing left here.
6. **Web origin on iOS**: invite links, `/s` share URLs and OG image URLs need the web app's public origin (`VITE_APP_URL`); confirm the production URL and whether those links should open the iOS app as universal links.
7. **AppView/PLC overrides**: expose the custom AppView and PLC directory settings in iOS Settings (the web reads them from localStorage only)?
8. **`or` filter quoting**: block exclusion embeds the viewer DID unquoted in `or=(did.eq.<did>,…)`; a `did:web` with dots may parse differently in PostgREST. Keep parity or quote?
9. **Write access to another app's records on iOS** (#166, I-60): settled by P10 (D-31). The Books and Films sheet calls `useWriteAccess` with Bookhive's one collection or Popfeed's four (§2.2 "Step-up"), so the app ports the API and that screen (14 §2.11), as the web does. Nothing is left to decide here; the backend's native return covers `step-up.js` (§2.5 "Step-up from the app").

---

## Verification log

Adversarial pass against the source on 2026-10-20 (every scoped file read in
full: `oauth-client-backend.js`, all 16 `src/services/*.js`, the four
identity/host utils, every `backend/api/**` handler, `backend/lib/*.js`,
`backend/vercel.json`, and the SQL objects the frontend reads in
`sql/010`…`sql/024`; plus `src/hooks/useAuth.js`, `src/hooks/useUserLevel.js`,
`src/state/trackerStore.js#retryable`, `src/utils/{tid,richtext,appLink,images,challenge}.js`
for the contracts this file cites). Test vectors were re-run with node 22
against the real modules (throwaway scripts in the session scratchpad only):
the app's own `tid.js`, `richtext.js`, `postService.js`, `trackerService.js`,
`appViewService.js`, `appLink.js`, `backend/lib/push-schedule.js`, and the
lockfile-pinned `@supabase/postgrest-js@2.108.2` (driven with a fake `fetch`
to capture URLs and to feed responses). `@supabase/supabase-js@2.108.2`
(headers) and `@atproto/oauth-client@0.6.1` (`callback()` /
`OAuthCallbackError.state`) were read at source. Swift snippets were compiled
with `/usr/local/bin/swiftc` 6.4.1 (`-swift-version 6 -strict-concurrency=complete`, Linux).

### What was checked (about 330 claims)

| Category | Count | Result |
|---|---|---|
| Constants, enums, keys, defaults (storage keys, timeouts, page sizes, table/view names, OAuth scopes, config defaults, report limits/regexes, push limits, XP weights, referral ladder, `CHALLENGE_SUBSTRATES`, notification types, PostgREST retry constants) | 62 | all correct |
| Algorithms / test vectors re-run in node (§5.1 encoding 9, §5.5 rkeys/TID/sorts/percent 13, §5.4 PostgREST query strings 7 + response handling 7, §5.8 post/facets/clamp 10, §5.12 invite links 2, §5.14 reminder maths 46, §5.15 native-redirect proposal 11) | 105 | all reproduce exactly |
| Verbatim user-visible / error strings (every endpoint body, service throw, report reason copy, reminder titles) | 74 | correct; 20 missing ones added |
| Endpoint, table, view and query contracts (16 routes, 14 AppView objects, column lists, filters, orders, limits) | 46 | 4 incomplete, fixed |
| State machine / side effects / error paths (BFF `initialize`/`revalidate`/`signOut`/`_failure`/`_noteSuccess`, §5.2 rows, store `retryable`, singleton not-found rule, write chain, space probe cache) | 34 | 1 wrong (write chain), 1 incomplete (probe memory cache) |
| Swift mapping compile checks (BFFClient actor + `nonisolated let` stream + single-flight Task, `@MainActor @Observable AuthSession` with `import Observation` on Linux, static `Duration`/tuple lets, `UserLevel??`, the write chain, `compare(_:locale:)` on Linux) | 9 | 3 would not compile or not behave; fixed |

### Corrections made (old → new)

1. §2.1.9 "Swift's `sort` is not documented as stable: decorate with the index"
   → Swift 6.4.1's stdlib documents `sort`/`sorted(by:)` as "guaranteed to be
   stable"; use a strict `<`/`>` comparator (decoration optional). Added the
   limits of the localeCompare ≈ ordinal rule (ICU orders `.` before `+`, `_`
   before `.`, case-insensitive primary) and the Swift
   `compare(_:locale: Locale(identifier: "en"))` port for user strings.
2. §2.8.3 `fetchSampleFields` "sorted by `path` (`localeCompare`; dot-paths are
   ASCII so ordinal)" → NOT ordinal (`subjectid` < `subjectURI`, `track_id` <
   `track.id` in node); port with `compare(_:locale:)`. Added the no-collection
   early return and a §5.7 order vector (ordinal gives a different order).
3. §2.4 intro "Every endpoint below except the callback, `/push/send` and the
   Stripe POSTs sets ACAO * and answers OPTIONS 200" → `vercel.json` adds ACAO
   to every route; `/push/send` and the Stripe webhook answer OPTIONS with 405.
4. §2.4.1 login failure "message prefixed `Failed to initiate OAuth flow: `"
   → prefixed only for authorize-time failures; an OAuth-client init failure
   is sent unprefixed.
5. §2.4.3 "Worst case this endpoint takes ~4–5 s, inside the client's 8 s
   timeout" → the fixed waits alone are 4.5 s and each restore can wait ≤ 6 s
   on the refresh lock, so it CAN exceed 8 s (the client then launches offline).
6. §3.8 `actor ProjectWriteChain { static let shared; func run(_ op: @Sendable () async throws -> T) }`
   → `static let shared;` does not compile, and an actor alone does not
   serialize async work (re-entrant at `await`; swiftc 6.4.1 run printed
   `a-read, b-read, b-write, a-write`). Replaced with a tail-`Task` chain
   (compiled; prints `a-read, a-write, b-read, b-write`).
7. §3.8 `TrackerService.mutateProject(…, _ mutator: @Sendable (JSONObject) -> JSONObject?)`
   → `@escaping @Sendable` (the chain captures it; non-escaping would not compile).
8. §3.4 `final class ASWebAuthenticator: NSObject, WebAuthenticator, …` →
   `@MainActor final class …` (Swift 6 Sendable conformance for a class that
   holds the running session; the presentation anchor is main-actor UI).
9. §2.4.6 upload-blob "invalid token → 401 'Invalid or expired session'" → the
   same 401 also answers a TRANSIENT session-store failure (`validate()`
   collapses it); the OAuth-missing row now carries its verbatim message
   `'OAuth session not found or expired. Please re-authenticate.'`.

### Added

- §2.4.8: every `validateReport` 400 message in check order, the stored-row
  derivation, nullable duplicate id, 405 and the catch-all 500.
- §2.4.10: portal `503 Stripe is not configured…` (checked first), its 500,
  and both Stripe POSTs' 405.
- §2.6: `postgrest-js` response edge cases (404 + JSON array → `data: []`
  status 200; 404 + empty body → no error, status 204; non-JSON bodies →
  `error.message = body`; `count` null without `Content-Range`); retry detail
  (aborts not retried; `Retry-After` only on status retries).
- §2.8.8 `countChallengePeople`: the dark answer, the exact HEAD request, and
  the `Number(null) === 0` rule (no error + no count → `{ 0, answered }`).
- §2.8.2 `probeSupport`: the in-memory answer never expires in-process; both
  answers stored as `{ v, at }`.
- §2.9 planner: the exact horizon rule (`at < now + horizonDays·24 h`), the
  finished-occurrence lookup key and tie order (the §5.14 planner vectors
  were recomputed by hand from `nextMoment` and agree: 14 / 11).
- §3.6 `PostgRESTQuery` storage note (tuples are not `Equatable`; `select`/
  `order`/`limit` replace in place, filters append), which is what makes the
  §5.4 strings come out in the right order.
- §3.8 `UserLevelCache` JS-parity semantics (failed reads cached as known-none).
- §3.9 `ReminderInputError` with the six verbatim refusals (the type was
  referenced but undefined).
- §1.21 `cachedPushConfig` returns `'loading'` too; a `/push/config` 404 reads
  unconfigured.

### Residual concerns

- §2.5's backend changes are a proposal: the allowlist logic and the URL
  building were run in node (all §5.15 rows hold), and the `error`-param path
  was checked against `@atproto/oauth-client@0.6.1` source
  (`OAuthCallbackError(params, undefined, stateData.appState)`, message
  `error_description || 'OAuth callback error'`), but nothing ran against a
  deployed backend or a real AS.
- `loadSpaceBundle`'s `failed` order is the order the concurrent reads reject
  in JS (racy); the §5.6 vector must script that order. 02-store wants a
  `Set` anyway (see conflicts).
- upload-blob maps any upload error whose message contains `invalid`
  (e.g. a PDS "Invalid …" validation error) to `401 SESSION_EXPIRED`. The
  rules here (that code never raises needsSignIn and is dropped, not retried)
  are right, but the user-facing copy should not say "signed out" for it:
  `uploadBlob` reads the session again and drops the words when it stands
  (00 C-77).
- The localeCompare ≈ ordinal rule for the app's own timestamps holds only
  while every record uses `toISOString()`; a foreign record with an offset
  timestamp can sort differently by a hair (tolerated, noted in §2.1.9).
- Not re-run: the claims attributed to `scripts/check-preview-social.mjs`,
  `check-sharing.mjs`, `check-moderation.mjs`, `check-referrals.mjs` were
  checked against the service source, not by running those scripts.

### Cross-spec conflicts (noted, not resolved)

1. `JSONValue`: 01-model §4.2 `.int(Int)` + Codable in an extension vs 02-store
   §3.2 `.int(Int64)`; this file uses `Int64` (`logNumber(value:)`,
   `ReminderMoment.at`) and `JSONObject` from either.
2. XRPC errors: 01-model `protocol XRPCErrorInfo { status, errorName, message }`
   + free `isRecordNotFound(_:)` vs this file's `struct XRPCError { status, code, message }`
   with an `isRecordNotFound` property in `Net/XRPCError.swift`. This file's
   header also says `XRPCError` comes from 02-store §3.2, which does not
   define it (02 §3.3 only describes its shape).
3. Record I/O types: 01-model `FetchedRecord` / `PutRecordResult` /
   `ListRecordsPage` vs this file's `GetRecordOutput` / `WriteOutput` /
   `ListRecordsOutput` / `ListedRecord`.
4. `StoreServices` (02-store §3.3) vs this file's services:
   `loadSpaceBundle` `async throws` with `failed: Set<String>` vs `async`
   (never throws) with an ordered `[String]`; `sendComposedPost(did:post: ComposedPost) async throws`
   vs `sendComposedPost(did:message:mentions:embed:ogImageUrl:langs:) -> PostResult`;
   `listForeignRecords(did:collection: String) -> (records: [JSONObject], capped)`
   vs `(did:collection: String?, maxPages:) -> (records: [JSONValue], capped)`;
   `fetchSampleFields -> (sample: JSONObject?, fields: [String])` vs
   `SampleFields { sample: JSONValue?, fields: [FieldPath], count: Int? }`;
   `getRecord -> JSONObject?` / `putRecord` → Void vs `RepoAgent.getRecord -> GetRecordOutput` /
   `putRecord -> WriteOutput`.
5. `Substrate`: 01-model `enum Substrate: String, LexEnum` vs 02-store
   `String, Codable, Sendable, CaseIterable`; 01-model also defines
   `TrackerServiceError.unknownSubstrate` for a case a Swift enum cannot reach.
6. Auth: this file's `AuthSession` vs 11-screens-home-checkin §11 `AuthModel`
   (11 already lists it as conflict 5).
7. Reminders: this file's `LocalReminderPlanner` (one-shot triggers, earliest
   60 in 7 days, `userInfo["url"]`, title from `reminderText`) vs 11 §7.4
   `ReminderScheduler` (repeating per time × weekday for `times`, "under 64",
   `userInfo["path"]`, other title words); and `ReminderMath` here vs
   04-utils-core's port of the same `push-schedule.js` / `checkin.js` maths
   (one implementation must own `seedFor`/`lcg`/`randomMinutes`/`zonedInstant`).
8. `jsTrim`: this file says "the utils spec (02-store names it)"; 06-utils-social
   `Util/Core/JSText.swift` owns it (consistent, but the pointer should name 06).

## Update log (2026-11-22: web 80b1978 → 71efad6)

Scope re-read at `71efad6`: `git diff 80b1978 HEAD` over
`oauth-client-backend.js`, `backend/`, `src/services/`,
`src/utils/{versionService,updateGate,appViewService,plcDirectoryService,didResolver,appLink}.js`,
`src/hooks/useAuth.js`, `api/share.js`, `sql/` and `lexicons/`, plus the
callers that decide the new parameters (`hooks/useOwnRecords.js`,
`useChallengeBlocks.js`, `useFeed.js`, `useThread.js`, `useUserProfile.js`,
`useYouFollows.js`, `useUserLevel.js`, `useLeaderboard.js`, `useActorSearch.js`)
and the two A4 groups of `scripts/check-shell.mjs`. Every new or changed
vector was computed with node 22 against the HEAD modules (scratch scripts
only, outside the repo): `oauth-client-backend.js` imported directly;
`backend/api/oauth/callback.js` required with `lib/oauth-client` and
`lib/oauth-storage` stubbed and the real `lib/config.js`; the §2.5 proposal
applied to scratch copies of those two files and driven the same way;
`feedService`, `notificationService`, `levelingService` and `bskyService`
bundled with esbuild (`import.meta.env` defined) over a fake `fetch`, so the
lockfile's `postgrest-js` built the queries; `api/share.js` called with a
`Request`. No Swift was compiled for this update (no `swiftc` in this
environment): the new Swift declarations are unchecked by a compiler.

### Changed, per section

- **Header table**: adds `updateGate.js`, `api/share.js` and the
  `check-shell.mjs` sign-in groups to what was read.
- **§1.1**: the nonce constants (`SIGN_IN_KEY`, `SIGN_IN_KEEP`,
  `SIGN_IN_WINDOW_MS`, `CALLBACK_PARAMS`), the pure `addPendingSignIn`,
  `claimPendingSignIn`, `readCallbackQuery` and private helpers, the
  members `_startSignIn`/`_claimSignIn`, and the new purposes of
  `initialize` and `signIn` (`oauth-client-backend.js`, P6.19). States which
  parts the port takes (`readCallbackQuery` only).
- **§1.5**: `deferNextUpdate()`; `utils/updateGate.js` described in two
  sentences as web/PWA only, not ported (#164). **§2.10** lists both with no port.
- **§1.11, §1.13, §1.16, §1.17, §1.18**: the new signatures (`onError`,
  `localOutgoing`, `loadBlockEdges`) and the referral comments (legacy rungs,
  `loadReferralStats` has no caller, D-23).
- **§2.2 step 2**: rewritten to `initialize()` at HEAD: `readCallbackQuery`,
  `authError` read without a nonce, the token taken only with a claimed
  nonce, `replaceState` to `pathname + trip.search + hash`, the reload case;
  the iOS `completeSignIn` reading only the web auth session's URL through
  `CallbackQuery.read`. The exact `readCallbackQuery` rules added.
  **`signIn`** now builds the return address with the nonce
  (`back.searchParams.set('signin', …)`, the trip's old params deleted).
- **§2.4.2**: both error redirects through `withError` (form encoding, the
  base's `/` and query kept), replacing the `encodeURIComponent` string join;
  the success redirect keeps the web's `?signin=`; neither error redirect
  carries it (`backend/api/oauth/callback.js`).
- **§2.4.11**: `client_name` (`'tracker'` then, `'Ethogram'` since D-14) and the HEAD comment tying it to D-14
  (`backend/lib/config.js`; a comment-only change there).
- **§2.5**: change 2 reuses `withError` for both targets; step 3's decoding
  note follows `withError`; new paragraph "The sign-in nonce, and why the
  port has none" recording the ruling (no nonce can ride the native
  redirect; no URL type, C-15; every other received URL stripped and never
  read; what it protects against and what it does not, I-10).
- **§2.6**: the block-records row: the `subject_did=eq.` form is gone.
- **§2.8.5**: `searchActorsTypeahead`'s `onError` (`bskyService.js`).
- **§2.8.7**: the fail-closed rule; `loadBlockEdges`; `loadBlockExclusion`
  over it (one `or=` query, `localOutgoing` applied after the read,
  `onError`); which `localOutgoing` callers pass (`ownBlockRead`); the feeds'
  block failure, `loadUserFeed`'s `onError`, the follow-graph reads'
  `onError`, `loadFollowCounts` reporting either error answer,
  `loadEngagement`'s fourth argument and its failure rule
  (`feedService.js`, +172 lines).
- **§2.8.10**: `loadLevel` and `loadLeaderboard` `onError` (`levelingService.js`).
- **§2.8.11**: a failed block read fails the notification read; the
  `localOutgoing` default and the Swift parameter (`notificationService.js`).
- **§2.8.12**: the legacy referral rungs (comments in `referralService.js`);
  `?ref=` capture reads the stripped URL; the `/s` page dropping
  `session`/`did`/`signin`/`error` from `to` (`api/share.js`), with two
  computed examples.
- **§3.1, §3.4**: `Net/BFF/CallbackQuery.swift` (`CallbackTrip`,
  `CallbackQuery.read`, `read(url:)`, `stripped(_:)`); `completeSignIn` takes
  only the web auth session's URL; "no nonce" implementation note.
- **§3.3, §3.8**: `ReadErrorHandler` (in `Net/XRPCError.swift`), `BlockEdges`, `loadBlockEdges`, the `onError`/
  `localOutgoing` parameters on `FeedService`, `BskyService`,
  `LevelingService`, `NotificationService` (`localOutgoing` required there),
  the internal `blockEdgesRead` composition note, and the `ownBlockRead()`
  pointer to the store.
- **§4**: `CallbackQuery` in step 3.
- **§5.9, §5.10, §5.12**: the `onError` and fail-closed vectors; §5.10's
  `localOutgoing` row corrected (it now sends the `or=` query, not
  `subject_did=eq.`).
- **§5.15**: the error Locations recomputed for `withError`
  (`https://app.example/?error=Denied`, the expired-link sentence with `+`
  for spaces); the `?signin=` rows; HEAD's own answers pinned.
- **§5.16** (new): `CallbackQuery` vectors (13 rows) and `stripped`
  examples; web-only reference vectors for `addPendingSignIn` and
  `claimPendingSignIn`.
- **§6 Q1**: notes the nonce does not change the question.

### Checked and unchanged

- `oauth-client-backend.js` apart from the nonce: `SESSION_CHECK_TIMEOUT_MS`
  (8000), the profile cache (`PROFILE_PREFIX`, `_readProfile`/`_writeProfile`/
  `_clearProfile`), `SIGN_IN_CODES`, `isTransientStatus`, `_failure`,
  `_noteSuccess`, `_enterOffline`, `_applySession`, `revalidate`,
  `signOut`, `proxyCall`, `readSpace`, `_buildAgent`: unchanged, so §2.2
  steps 3 to 9, §2.3 and §5.2 stand.
- `src/hooks/useAuth.js`, `src/utils/{appViewService,plcDirectoryService,didResolver,appLink}.js`:
  no diff. Every other `backend/` file: no diff (login, session, logout,
  proxy, upload-blob, spaces, moderation, push, Stripe, libs). SQL and
  lexicons: no diff.
- Services with no diff: `challengeService`, `connectionService`,
  `discoveryService`, `friendsService`, `postService`, `pushService`,
  `reportService`, `spaceService`, `supabase`, `supporterService`,
  `trackerService`. `feedService`'s `loadRelationship`, `excludeAuthors`,
  `loadSupporterSet` and `enrichEntries` (two comments only) are unchanged.
- §5.4's block-exclusion query string reproduces exactly at HEAD.

### Not verified

- The Swift declarations added here were not compiled.
- `@atproto/oauth-client` is not installed at the repo root, so the §2.5
  proposal's `error`-param path still rests on the first pass's reading of
  `@atproto/oauth-client@0.6.1` (the stub reproduces that reading).
- The §5.16 design check (a received URL never writes a token) is a rule
  for the port, not a JS vector.

## Update log (2026-12-16: web 71efad6 → ddecb23)

Scope re-read at `ddecb23`: `git diff 71efad6 HEAD` over
`oauth-client-backend.js`, `src/hooks/{useAuth,useWriteAccess}.js`,
`src/services/` (feedService, spaceService, challengeService,
connectionService, postService, trackerService's two new keys), `backend/`
(`api/oauth/*`, `api/client-metadata.js`, `lib/{config,oauth-client,scopes,scope-registry}.js`,
`vercel.json`), `sql/025_oauth_scopes.sql`, `sql/025_units.sql`,
`sql/026_routes.sql`, `api/share.js`, and the callers that decide the new
behaviour (`state/trackerStore.js#retryable`, `#mergeSpaceData`, the drain;
`app/effects/SignInPrompt.jsx`; `utils/feedItem.js#broadcastItemFields`;
`utils/fieldPrivacy.js#broadcastRoute`, `routeVisibility`;
`utils/workout.js#routesOf`; `utils/route.js#isPublicRoute`), plus
`scripts/check-oauth-scopes.mjs` (run: 52 of 52 pass). Every `backend/` and
`sql/` file was read from a `git archive HEAD` copy in scratch, never the
working tree (another agent is editing both). Vectors were computed with
node 22, `TZ=Europe/London`, against those HEAD copies (scratch scripts
only, outside the repo): the backend handlers `require`d with the real
`lib/config.js`, `lib/scopes.js` and `lib/scope-registry.js` and stubs for
`lib/oauth-client`, `lib/oauth-storage`, `lib/supabase` and `@atproto/api`,
driven with fake `req`/`res` objects; `oauth-client-backend.js`,
`feedService.js`, `spaceService.js` and `useWriteAccess.js#accessWords`
bundled with esbuild 0.25 (`import.meta.env` defined; postgrest-js 2.108.2
from a scratch install) over a fake `fetch`, storage and Supabase. The new
Swift value types (`XRPCError`'s members, `BFFGrants` with its lenient
decoding, `StepUpAnswer`, `RequestAccessOutcome`, `grantAllowsWrite`,
`AccessWords`) were compiled with swiftc 6.4.1 (Linux, Swift 6 mode) in a
scratch file and checked against the JS vectors (§5.2 row 30, §5.17's
words table); the actor and `@MainActor` members were not compiled.

### Changed, per section

| Section | Change | Web source at HEAD |
|---|---|---|
| Header table | adds `useWriteAccess.js`, `SignInPrompt.jsx` (the `scope` words, owner 11), `step-up.js`, `lib/scopes.js`, `lib/scope-registry.js`, `sql/…026` (two 025 files), `check-oauth-scopes.mjs` | |
| §1.1 | `PROFILE_PREFIX` holds `grants`; the `'scope'` reason; `grantAllowsWrite`, `hasWriteAccess`, `requestAccess`; instance `grants`; `_failure`'s tagging; the agent's `app.bsky.actor.getProfile` marked unusable (needs an `rpc:` grant) and not ported | `oauth-client-backend.js` (+97), `useAuth.js` (+14) |
| §1.8, §2.8.2 | `loadSpaceBundle` adds `parts` and `folderParts`, read only from a space whose type declares them (the personal one); a failed part read is named in `failed` and the store keeps what it holds | `spaceService.js` (+34), `trackerStore.js#mergeSpaceData` |
| §1.9, §1.10 | reads need no OAuth scope; posting rides the base scope's `repo:app.bsky.feed.post` create + update (a delete would be refused) | `connectionService.js`, `postService.js` (comments) |
| §1.13, §2.8.7 | `enrichEntries`: `fields` through `broadcastItemFields`; `dimension`/`unitOverride` from the record unless connected; a workout's `entryMode`/`sport`; a public `route` through `routeOfRow` → `broadcastRoute`; the key order; the select unchanged (never names 025's or 026's columns) | `feedService.js` (+40) |
| §1.14 | a measured template's `total` is a base-unit integer; the view leaves out other dimensions | `challengeService.js` (comment), `sql/025_units.sql` |
| §1.22 | `POST /oauth/step-up`; upload-blob's image-only grant; the metadata built per request | `backend/vercel.json`, `step-up.js`, `client-metadata.js` |
| §2.2 | the profile cache's `grants`; `_enterOffline`/`_applySession`/`signOut` and `grants`; new paragraphs **Grants** and **Step-up** (the trip, no web caller, the native return it needs) | `oauth-client-backend.js` |
| §2.3 | `_failure`'s `SCOPE_MISSING` tagging; base versus outside; `'scope'` survives later successes until a confirmed session answer; the step-up fallback message; what the store keeps (`SCOPE_MISSING && base`) | `oauth-client-backend.js`, `trackerStore.js#retryable` |
| §2.4.1 | sign-in's scope is `signInScope` (base plus the account's wanted collections), the base retry on `undeclaredScope`; the caller's `scope` ignored | `login.js` (+54) |
| §2.4.2 | the step-up's `expect_did` refusal (`withError`); `forgetGrant`, `grantedScope`, `rememberWanted` before the session is made | `callback.js` (+29) |
| §2.4.3 | `grants` in the 200 body; the profile from the public AppView (5 s, no retry, also when the OAuth session is missing); the waits | `session.js` (+73/−) |
| §2.4.5, §2.4.6 | the pre-check 403 `SCOPE_MISSING` (`repoWritesOf`, `firstMissingWrite`); a PDS `Missing required scope` mapped; space calls never checked; upload's 403 for a non-image MIME | `proxy.js` (+46), `upload-blob.js` (+17) |
| §2.4.11 | `clientMetadataWith(registered)`, no-store, `declaredScope`'s order; `legalUris` (#168) and its rule | `config.js` (+57), `client-metadata.js` |
| §2.4.13 (new) | `POST /oauth/step-up`: every check in order, the scope it asks for, the state it sends | `step-up.js` (new, 183) |
| §2.4.14 (new) | the scope model: `APP_COLLECTIONS`, `SPACE_ONLY_COLLECTIONS`, the 26 base words, `describeGrant`, `connectRefusal`, the registry, caps and words, `pendingFor` | `lib/scopes.js` (new, 339), `lib/scope-registry.js` (new, 186), `sql/025_oauth_scopes.sql` |
| §2.6 | entry_records + `route` (026); tracker_records + `dimension`, `unit_override`, challenge_records + `dimension` (025); the leaderboard rebuilt with `score` and the dimension match (apply 025 before the consumer); the two private OAuth tables | `sql/025_units.sql`, `sql/026_routes.sql`, `sql/025_oauth_scopes.sql` |
| §2.8.1 | `TRACKER_COLLECTIONS.entryPart`, `.folderPart` (the Swift registry is 01's `TrackerCollection`) | `trackerService.js` (+6) |
| §3.1 | `Net/BFF/WriteAccess.swift`; `BFFModels.swift` gains `BFFGrants`, `StepUpAnswer` | |
| §3.3 | `XRPCError` gains `collection`, `actions`, `base`, `retryAfter` (defaults; C-130) | |
| §3.4 | `SignInReason.scope`; `BFFGrants`; `SessionResponse.grants`; `BFFClient.grants`, `hasWriteAccess`, `requestAccess`; the failure tagging and the image-MIME rule in the notes; `grantAllowsWrite`, `RequestAccessOutcome`, `AccessWords`; `AuthSession.requestAccess` and `hasWriteAccess` (C-132) | `oauth-client-backend.js`, `useWriteAccess.js` (new, 77), `useAuth.js` |
| §3.5 | `getProfileViaProxy` removed | |
| §3.8 | `loadSpaceBundle`'s parts (C-131); 06's `FeedItem` must carry the five new keys; `UserLevelCache` corrected: a failed level read is never cached (the earlier text said it was; `useUserLevel.js` has no diff since `71efad6`, so this was wrong before) | `useUserLevel.js` |
| §4 | step 3 names the grants, the tagging, `requestAccess` and `WriteAccess`; step 4 says the native return must cover `step-up.js` too | |
| §5.2 | rows 22 to 31: grants, `hasWriteAccess`, base and outside `SCOPE_MISSING`, a code-only refusal, the upload 403, offline grants, `requestAccess` (the request, its answers, its failures), `grantAllowsWrite`, `AuthSession.requestAccess` (design rows) | computed |
| §5.3 | `SCOPE_MISSING` with `base` → retry, without → drop | `trackerStore.js#retryable` |
| §5.6 | `loadSpaceBundle`'s parts: the personal space, a group space, a failed part read, an unparsable URI | computed |
| §5.10 | the Phase 8 enrichment table, the key order, a missing tracker row | computed |
| §5.17 (new) | `WriteAccessTests` (the `accessWords` table); backend reference vectors for step-up, proxy, upload-blob, session, callback, login and the client metadata (#168's URIs) | computed |
| §6 | question 9 (I-60) | |

§2.5 and §5.15 (the native redirect) were left as they were for the
reconcile pass; what #166 changes under them is listed below.

### Checked and unchanged

- `oauth-client-backend.js` apart from #166: the nonce helpers,
  `readCallbackQuery`, `initialize`'s steps, `revalidate`, `proxyCall`,
  `readSpace`, `_buildAgent`, `SESSION_CHECK_TIMEOUT_MS`: unchanged, so §2.2's
  steps, §5.2 rows 1 to 21 and §5.16 stand.
- No diff: `src/utils/{appViewService,plcDirectoryService,didResolver,versionService,updateGate,appLink}.js`;
  `bskyService`, `friendsService`, `discoveryService`, `levelingService`,
  `notificationService`, `referralService`, `reportService`,
  `supporterService`, `pushService`, `supabase`; `backend/api/oauth/logout.js`,
  `api/spaces/read.js`, `api/moderation/report.js`, `api/push/*`,
  `api/stripe/*`, `api/jwks.js`; `lib/oauth-storage.js`, `lib/spaces.js`,
  `lib/push*.js`, `lib/stripe.js`, `lib/supabase.js`, `lib/ttl-cache.js`.
- Every PostgREST select string in §5.4 and §5.10 reproduces at HEAD:
  `enrichEntries`' tracker select is still
  `uri,name,icon,kind,input_method,unit,scale,color,fields,engagement,record`
  (025's and 026's columns are read from `record`, so a feed never fails
  `42703` where those files aren't applied).
- `loadChallengeStandings` reads the same columns; 025's new `score` column
  is not read (it has been since 2027-01-01: §2.8.8).
- `api/share.js`: the `/s` page also keeps `route` and `color` for the OG
  card (06 owns the params; the stripped trip params in §2.8.12 are unchanged).
- `src/services/routeFiles.js` and `routeParse.worker.js` are new services
  but belong to 09 (the import's file reading), not to this spec.
- `SPACE_COPY.notEncrypted` and the privacy wording: nothing here offers a
  space; `loadSpaceBundle`'s parts are described as kept in the personal
  space (access control, never encryption).

### Not verified

- The actor (`BFFClient`) and `@MainActor` (`AuthSession`) changes were not
  compiled; only the value types and the two pure functions were.
- `AuthSession.requestAccess`'s outcome (§5.2 row 31) is a design with no JS
  counterpart (the web page leaves and reloads); it has not run anywhere.
- The step-up trip end to end against a real PDS (the `SCOPE_PENDING`
  timing, the reference PDS's 10-minute metadata cache) was not exercised;
  the backend vectors stub `generateLoginUrl` and the token reads.
- `sql/025_units.sql` and `026_routes.sql` were read, not applied to a
  database; the leaderboard's new rules are described from the SQL text.
- `loadSpaceBundle`'s `failed` order for two failures is the fake's settle
  order (both reject at once); a real network decides it.

**Verification (adversarial), 2026-12-16.** A second pass checked about 115
claims against `ddecb23`: `git diff 71efad6 ddecb23` for each scoped file;
every `backend/` and `sql/` file read from an archive of `ddecb23` (the WIP
commits after it change `step-up.js`, `login.js`, `callback.js`,
`config.js` and `oauth-client.js` for S0.5; nothing here describes them,
and "at HEAD" in this spec means `ddecb23`); and the vectors re-run with
node 22 on its own harness (the `ddecb23` handlers
`require`d with the real `lib/config.js`, `scopes.js` and
`scope-registry.js`, stubs for `lib/oauth-client`, `lib/oauth-storage`,
`lib/supabase`, `@atproto/api` and `@atproto/identity`, the registry loaded
fresh per case so its 30 s list cache can't carry over;
`oauth-client-backend.js`, `feedService.js`, `spaceService.js` and
`accessWords` bundled with esbuild over a fake `fetch` and Supabase): §5.2
rows 22 to 30 and the `requestAccess` failures; every §5.17 step-up, proxy,
upload, session, callback, login and metadata row; §5.10's enrichment table
and key order; §5.6's part rows; the `accessWords` table;
`check-oauth-scopes.mjs` (52 of 52); `retryable`'s order; 025's and 026's
SQL text against §2.6; and `XRPCError` with its four members, compiled as
`Hashable` with swiftc 6.4.1. Corrections, one per line:

- §5.17 step-up 500 row: the body is `'Failed to initiate OAuth flow: Failed
  to resolve identity: did:plc:me'` (the real `generateLoginUrl` prefixes
  every authorize failure; the first pass's stub threw it bare); §2.4.13's
  500 row now says so.
- §5.17: the metadata is `GET /oauth-client-metadata.json` (`vercel.json`
  rewrites it to `/api/client-metadata`), not `/client-metadata.json`; the
  key order is the one without private keys (with them
  `token_endpoint_auth_signing_alg` and `jwks_uri` follow); the space words
  sit after the `?action=` post word.
- §2.4.13: "a step-up never takes access away" was too strong: the kept list
  is `beyondBase(grant.collections + wantedBy)`, so a wider
  `repo:app.bsky.feed.post` grant falls back to the base's create and
  update; a §5.17 row computes it.
- §2.4.2: `rememberWanted` stores `beyondBase(describeGrant(granted).collections)`,
  so `app.bsky.feed.post` is never remembered.
- §2.4.13 and §5.17: `retryAfter` is also 600 for a collection with no
  registration date (the integration `app.bsky.feed.post`); a row added.
- §5.17 "kept" row: `org.example.kept` must be registered; a wanted
  collection the metadata doesn't declare is dropped (computed both ways).
- §2.4.5: the PDS-refusal row's generic body also covers a `space:` token
  (computed) and a token `parseToken` can't read.
- §2.8.7 `route`: `routeVisibility` is also null for a record saying
  `visibility: 'space'` (`trackerVisibility` reads it as private).
- §2.4.6 and §3.4's `uploadBlob` note: a picked image at most 950,000 bytes
  and not HEIC/HEIF keeps its own `image/*` type (`prepareImage`); only a
  re-encoded one is `image/jpeg`.
- §3.3: `XRPCError` is `Hashable`, as 00 §3.5 (binding) has it, not
  `Equatable`.
- Added, verified (no earlier claim was wrong): §2.4.1's `undeclaredScope`
  regex and `resolveDid`'s trim, `@` and lowercasing; §2.4.3's grant cache
  (`OAUTH_SESSION_CACHE_TTL_MS`, what clears it, a null read not cached);
  §2.4.14's env-tunable caps and the registry list's 30 s per-instance cache.

Still unverified after this pass: the `BFFClient` actor and `AuthSession`
changes (not compiled); §5.2 row 31 (a design, run nowhere); nothing ran
against a real PDS or authorization server, so the real `SCOPE_PENDING`
timing is untested; the SQL was read, not applied; `loadSpaceBundle`'s
`failed` order for two failures follows the fake's settle order; row 22's
"grants absent" case was confirmed by reading `data.grants || null`, not
run (the harness's default argument masked it).

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Scope: the cited web files that changed between `ddecb23` and `2ac5180`
(`oauth-client-backend.js`, `src/hooks/useAuth.js`, `src/utils/updateGate.js`,
`src/state/{trackerStore,spaceStore,checkinDevice}.js`,
`constants/spaces.js`; new, `src/services/identityService.js`,
`src/utils/{accounts,signInIdentity}.js`), with #173's own edits to this
file (§1.1, §2.2, §2.2a) checked against the code and completed; this
branch's S0.5 and S0.7 as built (`backend/lib/config.js`,
`lib/oauth-client.js`, `api/oauth/{login,callback,step-up}.js`,
`api/stripe/*`, `api/appstore/*`, `sql/027_supporters_apple.sql`,
`src/services/supporterService.js`; `backend-results.txt`'s decisions,
O1 to O4 and its summary); TrackerKit as built (`Util/Core/FormURLEncoding.swift`,
`Net/HTTPTransport.swift`, `Model/{Collections,RecordOrder,RecordBuilders}.swift`,
`Util/RecordKeys.swift`); and the rulings that name this spec (00 C-6,
C-11, C-15, C-29, C-33, C-93, C-96, 00 §3.7 and §5; 02's C-127 and
C-128; 11's C-196 and C-197; 13's `SignOutResult.next`
and `switchStores(to:)`; 24 §6.6).
Run: `cd backend && npm run check` (check-push passes, check-native-auth
262 of 262, check-appstore 184 of 184); `scripts/check-shell.mjs` (870)
and `check-oauth-scopes.mjs` (52 of 52); `swift test` filtered to
`FormURLEncodingTests`, `RecordOrderTests`, `RecordKeyTests` and
`RecordBuilderTests` (27 tests, 4 suites, pass); node 22 harnesses in
scratch over the web's `oauth-client-backend.js`, `accounts.js` and
`identityService.js` (a fake `fetch` and storage) for §5.2's new rows,
§5.2a and §5.13a.

| Section | Change | Rests on |
|---|---|---|
| Header table | the accounts row (P9.1); Backend HTTP names S0.5's files and S0.7's `appstore/*`; SQL through `027`; `check-native-auth.mjs` | #173, S0.5, S0.7 |
| §1.1 | `_inSession`, `_readAccounts`/`_writeAccounts`/`_emitAccounts`; `switchTo` answers `same` | `oauth-client-backend.js` |
| §1.5 | #172's reveal mark (`tracker-update-reveal`, `CARRY_MS`, `wantsUpdateReveal`): not ported | `updateGate.js` (#172) |
| §1.20 | `startCheckout` posts `plan` and `session_token`; `supporter.sources`; `readSupporterSet` reads 027's view; iOS is 24's (C-93) | `supporterService.js`, S0.7 |
| §1.22 | login, callback and step-up take the native address (S0.5); logout also serves `signOutAccount`; checkout session-bound; the Stripe POSTs not on iOS (C-93); the three `/api/appstore/*` rows, not rewritten (O3) | S0.5, S0.7, P9.1 |
| §1.23 (new) | `identityService.js`: the two timeouts, the three exports | `identityService.js` (new) |
| §1.24 (new) | `accounts.js` and `signInIdentity.js`'s exports; who ports which (C-196) | both new |
| §2.1 | items 8 and 9: `JSText.trim`; the built `Array.stableSorted(by:)` | 00 §5, K1.2 |
| §2.2 | step-up's native return holds since S0.5 | `step-up.js` |
| §2.2a | checked against the code and completed: `active` is `_inSession`; only a listed account is marked; the re-sort; `switchTo`'s no DID, wrong DID (nothing changed), `pending`, `leavePending`, `to`; `checkAccounts`' DID check; `signOutAccount`'s `clock` (every call until `discardClock`, no window); `forgetAccount`, `nextAccount`, `updateProfiles`; `signOutEverywhere` → `{ ok, next }`; the sign-in lookup in three steps; the iOS paragraph (a token per DID, the active pointer for the store, widget, intents and Health, the in-process swap rebinding the same stores, writes sent as their own account, 11 §11.3 for the sheet, the `canLeave()` ask) | `oauth-client-backend.js`, `useAuth.js`, `identityService.js`; node; C-127, C-128, I-79 |
| §2.4.1 | `isAllowedRedirect`; a native redirect passes no params on; the scheme kind's consent check (`NATIVE_CONSENT_UNSUPPORTED`, 500 when unresolved); the authorize options per kind; 307 | S0.5 `login.js` |
| §2.4.2 | every redirect 307 (the `OPTIONS` preflight 200); a denial through the library when a native list is set; `isAllowedRedirect` on success and replay; failures after the state was read go back to the app; what is logged | S0.5 `callback.js`, `oauth-client.js` |
| §2.4.4 | `logout.js` logs the token's first 20 characters (removed in PR #175, open then; merged on main at `42a9fe7`, the 2026-12-17 merge); the Swift client logs no part of a token | `logout.js` line 48 |
| §2.4.10 | checkout session-bound (`plan` only, the session's DID, 401 and 503); the portal's 404 for an App Store or Patreon supporter; the status's `appStoreConfigured` and `sources`; the webhook's secret; the App Store endpoints (`not_configured` also without Supabase) | S0.7 |
| §2.4.11 | `isAllowedFrontend`'s guards (opaque origin, http(s) only, null-origin entries skipped); the two native lists, `nativeRedirectKind`, `isAllowedRedirect` | S0.5 `config.js` |
| §2.4.13 | `isAllowedRedirect`; a native address adds no prompt or consent check (O2) | S0.5 `step-up.js` |
| §2.5 | rewritten as built: why, the two kinds and their entry rules, the exact match, Login, Callback, Step-up from the app, the callback address (I-61, O1, O4), the code exchange not built (I-10), the native flow on `AppConfig.nativeCallback`, the binding per kind, the remaining risks | S0.5; deviations 1 to 11, O1 to O4 |
| §2.6 | `trackerapp_supporters` is a view since 027 (`did`, `status` always `active`) | `sql/027` |
| §2.8.14 | `startCheckout`, `sources`, `readSupporterSet`'s view; iOS under C-93 | S0.7 |
| §2.9 | the planner on 04's model and `occurrenceRkey(checkinId:date:n:)`; an account change removes every `checkin.*` request and plans the new account's | C-11, C-197 |
| §2.11 | rewritten: 24 owns supporters; what stays here | C-93 |
| §3.1 | `AppConfig` and `HTTPTransport` (its built part); `BFFClient`'s `proxyCallData` and accounts; `Services/IdentityService.swift`, `Util/Auth/AccountList.swift`, `Util/Checkin/LocalReminderPlanner.swift`; "Built elsewhere, used here"; `Platform/Notifications/ReminderCenter.swift`; `JSEncoding`, `JSONBody`, `MockTransport` (to Tests/Support), `TrackerCollections`, `ReminderMath`, `SupportLinks` gone | 00 §4, §5; C-11, C-93; C-196; TrackerKit |
| §3.2 | `AppConfig`: no `patreonURL`; `termsURL` (Apple's EULA by default), `privacyPolicyURL`; `nativeCallback: NativeCallback?` replaces `callbackScheme`; the default callback `app.ethogram://oauth/callback`, listed exactly; the Info.plist keys | 00 §4, C-93, S0.5; C-135 |
| §3.3 | the built `URIComponent` and `FormURLEncoding`; `QueryValue` is `Hashable` with `.text` | K1.1 |
| §3.4 | `SessionTokenStore`: `dropToken(for:)`, `setActive(_:)`, `tokenDids()`; `BFFClient`: the accounts, `signOut() -> String?`, `proxyCallData`; `AccountSwitch`; `AccountList`, `AccountEntry`, `DeviceAccount`; `resolveAuthURL`'s code; `WebAuthenticator.authenticate(url:callback:)`; `AuthSession`: `accounts`, `login(_:redirectPath:)`, `unsyncedChanges`, `switchAccount`, `signOutAccount`, `forgetAccount`, `checkAccounts`, `logout` swapping to `next`; `SignOutCoordinator`: `resetAfterSignOut(carryOn:)`, `flushPending`, `switchStores(to:)`, `deviceClock(of:)`, `forgetAccountOnDevice`; `SignOutResult.next`; the Keychain's `tokenDids`; `proxyCall` and `uploadBlob` `as did`, `agent(as:)`, and the `ACCOUNT_CHANGED` answer; the screens' `canLeave()` ask before a switch or sign-out | P9.1, S0.5, C-33; C-127, C-128, C-196, C-197, 13; I-79 (b); C-135 to 8 |
| §3.5 | `RepoAgent.queryOrdered`; `XRPCAgent.did` | C-33, C-128 |
| §3.7 | `AccountProfile`; `IdentityService` (8 s and 4 s, three calls); cancellation and URLs | `identityService.js`; C-196 |
| §3.8 | the built `TrackerCollection` and record builders named, not redeclared; `updateTracker(patch:)`, `logNumber(value: Int, visibility: TrackerVisibility)`, `appendEntry(did:_:)`; `mutateProject`'s `(inout TrackerValue) -> Void`; `TrackerSort`, `stripLinkedDone`, `projectPercent` gone (01's); `SampleFields` on `OrderedJSON?` and `[SamplePath]`; `EngagementCounts`; the report types 06's; `previewConnection(connection: ConnectionConfig)`, `ConnectionPreview`, `ComposedPost` and `sendComposedPost(did:post:)` as 00 §3.7; `Mention`, `PostResult`, `SampleFields` `Hashable`; `SupporterService` per 24 §6.6; `LiveStoreServices`' writes as their own DID | 00 §3.7, §5, C-6, C-29; K1.2; 24 §6.6; C-128 |
| §3.9 | `PlannedReminder` and `LocalReminderPlanner` on 04's model (`fireAt: Int`, `JSCalendar`); `ReminderCenter`'s path; `removeAll` on an account change | C-11, 00 §5, C-197 |
| §4 | steps 1 to 5, 9, 10, 12: `JSText.trim`, the built query types, `AccountList`, S0.5 built and the owner's part left (I-61), `IdentityService`, the App Store calls, the planner; a P9.1 note for intents and Health | as above |
| §5.1 | `FormURLEncodingTests` (built) and the built names; the login vector's `app.ethogram` callback; an https row | K1.1, S0.5; node |
| §5.2 | rows 2 and 7 (the `tracker-accounts` entry; listed signed out, no profile cache left; unlisted, nothing left); row 20 (`signOut` answers the next DID or nil); row 21 (`NATIVE_CONSENT_UNSUPPORTED`); new rows 32 to 36 (`switchTo`, `checkAccounts`, `forgetAccount` and `signOutAccount`; the `AuthSession` design rows, `logout` then `switchStores(to:)`; writes as their own account) | node over `oauth-client-backend.js`; C-127, C-128 |
| §5.2a (new) | `AccountListTests` | node over `accounts.js` |
| §5.5 | C-29 and the built suites; the `dayKey` row | K1.2; `swift test` |
| §5.12 | `readSupporterSet` on the view; `fetchSupportInfo` with `sources`, `appStoreConfigured`, lenient decoding | S0.7 |
| §5.13a (new) | `IdentityServiceTests` (the lookup's order, timeouts and errors; 25 at most) | node over `identityService.js` |
| §5.14 | `ReminderPlannerTests`; how the old rows map onto C-11's model | 00 §5, C-11 |
| §5.15 | rewritten as built: 262 checks, 307s, the entries of both kinds, the first rows as built, what S0.5 added | S0.5; `npm run check` |
| §5.16 | `completeSignIn(app.ethogram://…)` | 00 §5 |
| §5.17 | the vectors marked "before S0.5"; 302 → 307; the native step-up, callback and login rows | S0.5 |
| §6 | Q1 rewritten (I-61); Q5 decided (C-93); Q9 updated | S0.5, C-93 |

Checked and unchanged: `constants/spaces.js`'s and `shareText.js`'s
Atmosphere sentences (nothing here quotes them); `app/useBootReveal.js`
(#172, named in §1.5, not ported) and `constants/legal.js` (§2.4.11 names
the pages, quotes none of their words); `trackerStore.js`'s
`resetTrackers({ keepDeviceSubscription })`, `forgetAccountOnDevice`,
`deviceClockOf`, `spaceStore.js#forgetSpacesCacheOf` and
`checkinDevice.js` (02's; named here only through `SignOutCoordinator`);
`check-preview-social.mjs` and `check-social-models.mjs` (nothing quoted);
session, proxy, upload-blob, spaces/read, push and moderation (S0.5 and
S0.7 leave them as they were).

Not verified: the Swift accounts API (`BFFClient`, `AuthSession`,
`SignOutCoordinator`, the writes `as did`), `AccountList`,
`IdentityService`, `AppConfig`, `NativeCallback` and
`LocalReminderPlanner` are specified, not compiled; §5.2 rows 35 and 36
are designs with no JS counterpart; nothing ran against a
real authorization server (bsky.social's `consent` is the backend
report's); the https callback end to end needs the owner's host, its
`apple-app-site-association` file, the Team ID and a Mac (O4).

### For 00 and the README

**New Swift files (00 §4)**

| Canonical path | Contents | Owner | Suite |
|---|---|---|---|
| `Net/BFF/WriteAccess.swift` | `grantAllowsWrite(_:_:)`, `RequestAccessOutcome`, `AccessWords.words(for:)` (#166; `oauth-client-backend.js#grantAllowsWrite`, `useWriteAccess.js#accessWords`) | 03 | `Tests/TrackerKitTests/Net/WriteAccessTests` (new; §5.17), plus `BFFClientTests` rows 22 to 31 (§5.2) |

Existing files that gain declarations: `Net/BFF/BFFModels.swift`
(`BFFGrants`, `StepUpAnswer`, `SignInReason.scope`, `SessionResponse.grants`),
`Net/BFF/BFFClient.swift` (`grants`, `hasWriteAccess(_:)`,
`requestAccess(collections:)`; 00 §3.6's "03 §3.4 verbatim" list should name
them), `Net/BFF/AuthSession.swift` (`requestAccess(_:)`, `hasWriteAccess(_:)`),
`Net/XRPCError.swift` (C-130). 00 §4.6's `Tests/TrackerKitTests/Net/`
row gains `WriteAccessTests`.

**Renames and removals (00 §5)**

| Spec | Old | New |
|---|---|---|
| 03 | `RepoAgent.getProfileViaProxy(actor:)` (§3.5) | removed: no caller, and since #166 it would need an `rpc:` grant sign-in never asks for |

**Proposed rulings**

- **C-130** `XRPCError` (00 §3.5, still `Hashable`) gains `collection: String?`,
  `actions: [String]`, `base: Bool` and `retryAfter: Int?`, each defaulted, set
  only by the BFF client's failure mapping (a 403 `SCOPE_MISSING`: all three
  scope tags; a step-up failure: `retryAfter` and `collection`). 02's
  `retryable` keeps an op on `code == "SCOPE_MISSING" && base` (web
  `trackerStore.js#retryable`), so 00 §3.5's sentence "`retryable` reads
  `XRPCError.status` only" becomes "reads `status`, `code` and `base`" (it
  already reads `code` for the three session codes).
- **C-131** `SpaceBundle` (00 §3.7, owner 02) gains
  `parts: [RepoRecord]` and `folderParts: [RepoRecord]` (rows
  `{ uri, cid, rkey, space, value }`, as `folders`); `SpaceService` fills
  them only for a space whose type declares `entryPart`/`folderPart` (the
  personal one), never names them in `failed` otherwise, and names a failed
  part read in `failed` so 02's merge keeps the parts it holds.
- **C-132** `AuthSession.requestAccess` returns `RequestAccessOutcome`:
  it always runs `completeSignIn(callbackURL:)` on the sheet's return (the
  session state is then the web's exactly), and reports `.granted` only when
  the return carries `session` and `did`, `.refused(<error>)` when it carries
  only `error` (the callback's other-account sentence), `.cancelled` for a
  closed sheet. The web has no outcome (it navigates away and its
  `initialize` drops the `?error=` once the old session checks out); this is
  an addition, not a change of behaviour. It takes no `returnPath` (the web's
  `{ returnPath }` builds a page address; the native return is the bare
  callback and the screen that asked stays put), so 11's line naming
  `requestAccess([nsid], returnPath:)` (§11's opening paragraph) should
  read `requestAccess([nsid])`.
- **C-133** `SignInReason` (03 §3.4, read by 11's sign-in prompt) gains
  `.scope`: raised by a `SCOPE_MISSING` with `base`, never cleared by a
  successful call (`noteSuccess` clears `.reauth` only), cleared by any
  confirmed session answer and by sign-out. 11 already quotes its words.
- **C-134** 06's `FeedItem` carries `dimension`, `unitOverride`,
  `entryMode`, `sport` and `route` (`String?` each, absent when they don't
  apply) and treats `fields` as already the broadcast subset; 01's
  `TrackerCollection` has `.entryPart` and `.folderPart` (no `repo:` grant is
  ever asked for either).

**Owner questions**

- **I-60** Write access to another app's records on iOS (#166). The web
  ships `requestAccess` and `useWriteAccess` with no caller. Options: (a) port
  the API and its tests only, no screen asks (default: the web's behaviour);
  (b) also a screen that asks when a tracker writes another app's lexicon;
  (c) leave it out of the app. Under (a) and (b) the backend's native return
  must cover `step-up.js`; under (c) it need not, but (a) costs little once
  S0.5 is in. **Overtaken by #176 (2026-12-17, web `7ad3c23`):** the web now
  calls it from the Books and Films sheet, so the app ports that screen
  too (14 §2.11); see the update at the end.

**Build plan (README)**

- **S0.5 (native sign-in redirect)** must also cover `backend/api/oauth/step-up.js`:
  accept the native callback through the same `isAllowedRedirect` (today it
  answers 400 `BAD_REDIRECT` for `app.ethogram://oauth/callback`), with
  no nonce, so `AuthSession.requestAccess` can work. Its Node checks
  (`check-native-auth.mjs`, §5.15) should add a step-up row (native
  `redirect_uri` → not 400; the callback's state carrying `expect_did` and the
  native redirect → `Location: app.ethogram://oauth/callback?…`).
- **S0.5 against #166, for the reconcile pass over §2.5 and §5.15.** What
  #166 changed under what those sections assumed:
  - `login.js`: the scope is now `signInScope(handle)` (`resolveDid`,
    `wantedBy`, `registeredNsids`, `requestScope`), with one retry on the base
    scope when the AS answers `undeclaredScope`; the caller's `scope` is
    ignored; the redirect check is still `isAllowedFrontend` and its 400 still
    has no code. §2.5's change to `isAllowedRedirect` sits beside this, and
    `stateData` is unchanged.
  - `callback.js`: `stateData` is now parsed into an outer `let stateData = {}`;
    a step-up's `expect_did` mismatch redirects with
    `withError(frontendRedirectUrl, 'You signed in as a different account. Nothing changed; try again with the account you use here.')`
    BEFORE a session is made (with S0.5's change that goes to the native
    callback, which `CallbackQuery` reads as `error`: C-132); then
    `oauthClient.forgetGrant(did)`, `grantedScope(did, session)` and
    `rememberWanted(did, outside)` run before `frontendSessionStore.create`.
    §5.15's stubs must add `grantedScope`, `forgetGrant` and a
    `scope-registry`/`supabase` stand-in for `rememberWanted`; the computed
    Locations keep their form (`…?session=<64 hex>&did=did%3Aplc%3Aalice`).
  - `session.js`: answers `grants` and reads the profile from the public
    AppView (no `rpc:` grant); nothing in §2.5 depends on it.
  - `config.js`: `OAUTH_SCOPE` is the granular base (§2.4.1's old
    `atproto transition:generic` is gone), plus `EXTRA_SCOPE_TOKENS`,
    `legalUris`, `clientMetadataWith`; `NATIVE_REDIRECT_URIS`,
    `isAllowedNativeRedirect` and `isAllowedRedirect` sit beside them.
  - `lib/oauth-client.js#generateLoginUrl` now tags its wrapped error with
    `undeclaredScope` and `cause`; §2.5's `handleCallback` change sits beside it.
  - §5.15's callback examples use `tracker://oauth/callback`; 00 §5 renamed
    the default to `app.ethogram://oauth/callback`.
- **S0.7 (App Store supporters)**: its migration must take the next free
  number, `sql/027_supporters_apple.sql`: `025` is taken twice
  (`025_oauth_scopes.sql`, `025_units.sql`) and `026` by `026_routes.sql`.
  The README's `sql/025_supporters_apple.sql` (S0.7, and its 24 row) is stale.
- **K3.1 (Net)**: add `grants`, the `SCOPE_MISSING` tagging, `requestAccess`
  and `WriteAccess` (§3.4) to the `BFFClient`/`AuthSession` work, tested by
  §5.2 rows 22 to 31 and §5.17's `WriteAccessTests`; `WriteAccess` and the
  value types first, then `BFFClient`, then `AuthSession`.
- **K3.2 (Services)**: `SpaceService.loadSpaceBundle`'s parts (§5.6) and
  `FeedService.enrichEntries`' Phase 8 keys (§5.10), after 06's `FeedItem`
  carries them and 02's `SpaceBundle` has the two fields.
- **02 (store) items this spec feeds**: `retryable` and `SCOPE_MISSING`
  (C-130); the space merge's parts (C-131). **06**: `FeedItem`'s
  five keys (C-134).

**Added by the reconcile:**

**New Swift files (00 §4)**

| Canonical path | Contents | Owner | Suite |
|---|---|---|---|
| `Util/Auth/AccountList.swift` | `AccountEntry`, `DeviceAccount`, `enum AccountList` (P9.1; `utils/accounts.js`, its words included; §3.4) | 03 (C-196; 11's row agrees) | `Tests/TrackerKitTests/Util/AccountListTests` (§5.2a) |
| `Services/IdentityService.swift` | `IdentityService`, `AccountProfile` (P9.1; `services/identityService.js`; §3.7), on 11's `Util/Auth/SignInIdentity.swift` | 03 (C-196) | `Tests/TrackerKitTests/Services/IdentityServiceTests` (§5.13a) |

Existing files that gain declarations: `Net/AppConfig.swift`
(`nativeCallback`, `NativeCallback`, `termsURL`, `privacyPolicyURL`,
`standardEULA`; no `patreonURL`), `Net/BFF/SessionTokenStore.swift`
(`dropToken(for:)`, `setActive(_:)`, `tokenDids()`), `Net/BFF/BFFModels.swift`
(`AccountSwitch`), `Net/BFF/BFFClient.swift` (the accounts: `accounts()`,
`accountUpdates`, `switchTo`, `checkAccounts`, `signOutAccount`,
`forgetAccount`, `nextAccount`, `updateProfiles`; for 02's
C-128, `proxyCall(…, as:)`, `uploadBlob(…, as:)` and
`agent(as:)`; 00 §3.6's "03 §3.4 verbatim" list should name them),
`Net/BFF/XRPCAgent.swift` (`did`, C-128), `Net/BFF/AuthSession.swift`
(the accounts, `SignOutCoordinator`'s four new members, `SignOutResult.next`),
`Services/ConnectionService.swift` (`ConnectionPreview`) and
`Services/PostService.swift` (`ComposedPost`), both as 00 §3.7 already
declares them. 00 §4's `Util/Auth/` rows gain `AccountList.swift`; the
Tests rows gain `AccountListTests` (`Util/`) and `IdentityServiceTests`
(`Services/`).

00 §4.7's S0.5 rows, as built: `backend/lib/config.js` holds both lists
(`NATIVE_HTTPS_REDIRECTS`, `NATIVE_REDIRECT_URIS`), `nativeRedirectKind`,
`isAllowedNativeRedirect`, `isAllowedRedirect` and `isAllowedFrontend`'s
guards; `backend/lib/oauth-client.js` adds `promptValuesFor` and keeps the
library's `appState` on a failure; `login.js`, `callback.js`
(`stateOfDenial`, `nativeRedirectIn`) and `step-up.js` changed;
`check-native-auth.mjs` has 262 checks; `env.example` names both lists,
the https one first. The S0.7 row's migration is `sql/027_supporters_apple.sql`.

**Renames and removals (00 §5)**

| Spec | Old | New |
|---|---|---|
| 03 | `AppConfig.callbackScheme` | `AppConfig.nativeCallback: NativeCallback?` (`.https(host:path:)` or `.customScheme(_:)`; C-135) |
| 03 | `WebAuthenticator.authenticate(url:callbackScheme:)` | `authenticate(url:callback: NativeCallback)` (23 §6.9's `SwiftUIWebAuthenticator` too) |
| 03 | `AuthSession.login(handle:)` | `login(_:redirectPath:)` (11, 13 and 23 call it so) |
| 03 | `BFFClient.signOut() async` | `@discardableResult signOut() async -> String?` (the DID carried on as) |
| 03 | `SignOutCoordinator.resetAfterSignOut()` | `resetAfterSignOut(carryOn:)` |
| 03 | `SignOutResult { ok, reason }` | adds `next: String?` |
| 03 | `TrackerService.updateTracker(…, fields: JSONObject)` | `updateTracker(…, patch: RecordPatch)` |
| 03 | `TrackerService.appendEntry(did:trackerUri:substrate:date:note:title:…)` | `appendEntry(did:_: RecordBuilders.AppendEntryInput)` (01's builder) |
| 03 | `PostService.sendComposedPost(did:message:mentions:embed:ogImageUrl:langs:)` | `sendComposedPost(did:post: ComposedPost)` (C-6, as `StoreServices`) |
| 03 | `ConnectionService.previewConnection(…, connection: JSONObject, …)` | `connection: ConnectionConfig` (00 §5's lens row) |
| 03 | `AppConfig.patreonURL`, `SupportLinks` | removed (C-93) |

**Pitfalls (00 §6.4)**

- The native callback is one string in two places: `AppConfig.oauthCallbackURL`
  (`TrackerOAuthCallbackURL`) and the backend's `NATIVE_HTTPS_REDIRECTS` or
  `NATIVE_REDIRECT_URIS` entry. The backend matches it character for
  character (a trailing `/`, a case change or a `?` is a 400).
- Never log any part of a session token, only its DID (the backend's
  `logout.js` logged 20 characters until #175 removed that line, merged
  on main at `42a9fe7`).
- The backend's redirects are 307, not 302: a fake or a test expecting 302
  is wrong.
- An `.https` callback needs the host as an associated domain (said to be
  `webcredentials:`, unverified until a Mac checks it, O4) and an
  `apple-app-site-association` file; never list the callback's path under
  `applinks`.
- A scheme sign-in shows the account's consent page every time, and
  `NATIVE_CONSENT_UNSUPPORTED` is an answer to show, never to retry.
- An account change is in process, not a relaunch: `AuthSession` hands the
  new DID to `SignOutCoordinator.switchStores(to:)`, and nothing keyed to
  the old DID may survive it (C-197).
- A store write never uses the active account's token: `LiveStoreServices`
  sends it `as` the DID it names (`client.agent(as:)`), and a DID with no
  token left answers `ACCOUNT_CHANGED` without a request, so the op stays
  queued (02 C-128). An answer to another DID's request never moves
  the active account's sign-in state.

**Proposed rulings**

- **C-135** The native callback is a value with its kind:
  `AppConfig.nativeCallback: NativeCallback?` (`.https(host:path:)` for an
  https `oauthCallbackURL`, `.customScheme(scheme)` for any other, nil only
  without a scheme or an https host) replaces `callbackScheme`, and
  `WebAuthenticator.authenticate(url:callback: NativeCallback)` replaces
  `authenticate(url:callbackScheme:)`; `ASWebAuthenticator` maps it to
  `ASWebAuthenticationSession.Callback`. Release builds set
  `TrackerOAuthCallbackURL` to the https address S0.5 lists in
  `NATIVE_HTTPS_REDIRECTS`; the scheme default stays for development and
  as the fallback. Reason: S0.5 built a claimed https kind as the one to
  use, and a scheme-only API cannot express it. Changes 00 §2's
  OAuth-callback row (`callbackScheme`, `NATIVE_REDIRECT_URIS` only), C-15's
  wording (the scheme is now the fallback; C-15 itself, no URL types,
  stands) and 23 §6.9. Owners 03, 23.
- **C-136** P9.1's Swift API, as §3.4 writes it: `SessionTokenStore`
  gains `dropToken(for:)`, `setActive(_:)` and `tokenDids()`; `BFFClient`
  gains `accounts()`, `accountUpdates`, `switchTo(_:) -> AccountSwitch`,
  `checkAccounts()`, `signOutAccount(_:)`, `forgetAccount(_:) -> Bool`,
  `nextAccount()`, `updateProfiles(_:)`, and `signOut()` returns the DID
  carried on as; `AuthSession` gains `accounts`,
  `switchAccount(_:leavePending:to:)`, `unsyncedChanges()`,
  `signOutAccount(_:discardClock:)`, `forgetAccount(_:)` and
  `checkAccounts()` (C-196's names); `SignOutCoordinator` gains
  `flushPending()`, `switchStores(to:)`, `deviceClock(of:)`,
  `forgetAccountOnDevice(_:)` and `resetAfterSignOut(carryOn:)`, which 02's
  store implements (the web's `unsyncedChanges`, the reload,
  `deviceClockOf`, `forgetAccountOnDevice` and `resetTrackers({
  keepDeviceSubscription })`); `SignOutResult` gains `next`. Owners 03, 02.
- **C-137** `resolveAuthURL` throws `XRPCError(status:code:message:)`
  with the body's `code`, so `400 NATIVE_CONSENT_UNSUPPORTED` reaches
  `AuthSession.login`, which sets `authError` to the backend's sentence.
  11's `signInErrorWords` decides the words shown; 11 has taken it, a
  native-only row (`NATIVE_CONSENT_UNSUPPORTED|consent page`) reading
  "Your account’s host can’t show its consent page, so the app can’t sign
  in to it this way." (11 §11.1). Amended by the fold: `login` never
  throws; every caller (the sign-in and Create an account, 11 §11.1; the
  Accounts sheet, 11 §11.3; SignInPrompt, 11 §2.10; the report sheet's
  Sign in, 13) reads `authError` once it returns, and a prompt or sheet
  that toasts shows `signInErrorWords(authError)` (error), nothing when
  `authError` is nil or reads as cancelled. The web's `Couldn’t start
  signing in.` (a throw with no message, only ever "VITE_BACKEND_URL is
  not set.") has no iOS case: a missing BFF URL reads `Sign-in isn’t set
  up on this copy of the app yet.` Owners 03, 11, 13.

**Owner questions**

- **I-61** The https callback (S0.5's one to use). Options: (a) a
  path on the web app's own host, e.g. `https://<frontend>/oauth/native`,
  safe only while the path is never an `applinks` path and the web page
  there never takes `?session=` without its nonce (O1); (b) another host
  the app claims (`https://login.example/oauth/native` in the check
  script), where nothing else is a redirect. Either needs its
  `apple-app-site-association` file, the Team ID, and a Mac check that an
  `.https` callback needs the `webcredentials:` service (O4). Default (a),
  under O1's two conditions; until it is set, the scheme fallback with its
  forced consent page.

**Build plan (README)**

- **S0.5** is built on this branch (`backend/lib/{config,oauth-client}.js`,
  `api/oauth/{login,callback,step-up}.js`, `check-native-auth.mjs`, 262
  checks): tick the code; rewrite the item and "The two backend changes"
  for the two kinds (`NATIVE_HTTPS_REDIRECTS` first, `NATIVE_REDIRECT_URIS`
  the fallback with forced consent), the exact match, step-up covered and
  307s. What is left is the owner's: I-61 and the env vars on the
  deployed backend, before A4.4. The 2026-12-16 items above for S0.5 and
  S0.7 are done: step-up is covered, §2.5 and §5.15 follow #166, and the
  migration took `027`.
- **S0.6** (first Mac build) gains a check: an `ASWebAuthenticationSession`
  with `callback: .https(host:path:)` reaches the app with the associated
  domain and file I-61 names (O4), logged before 03 and 23 state the
  service type.
- **S0.7**: the migration is `sql/027_supporters_apple.sql` (the README's
  `025` is stale).
- **K3.1** adds P9.1: `AccountList` (§5.2a) first, then the token store's
  new members, `BFFClient`'s accounts (§5.2 rows 32 to 34),
  `AuthSession`'s accounts over a fake coordinator (row 35), the calls
  `as did` and `agent(as:)` (row 36; 02 C-128), and
  `WebAuthenticator`'s `callback:`.
- **K3.2** adds `IdentityService` (§5.13a), after 11's `SignInIdentity`,
  and `LiveStoreServices`' writes through `client.agent(as: did)`
  (02 C-128), which 02's K3.6 needs.
- **The release xcconfig** sets `TrackerOAuthCallbackURL` to the https
  address once I-61 is answered.

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

Scope: packet 03, #176 (P10, D-31: Books and films) as it reaches this
spec, read against `git diff 3ecea517 7ad3c23e` for
`src/hooks/useWriteAccess.js`, `src/hooks/useAuth.js`,
`backend/lib/scopes.js` and `scripts/check-oauth-scopes.mjs`, with the
new `src/services/catalogService.js` (its hosts only),
`src/hooks/useLibrarySheet.js` and `src/screens/library/LibrarySheet.jsx`
(the step-up's caller), and `backend/lib/scope-registry.js` and
`backend/api/oauth/step-up.js` at `7ad3c23` (unchanged, read for how an
integration is treated). #177's rest touches nothing here
(`oauth-client-backend.js` and the backend's OAuth files are unchanged
since `2ac5180` but for #174's S0.5 and S0.7, already carried). Run:
`scripts/check-oauth-scopes.mjs` (62 of 62), `scripts/check-library.mjs`
with `TZ=America/Los_Angeles` (119 of 119); Node 22 harnesses in scratch
over `useWriteAccess.js` (esbuild, React and `useAuth` stubbed;
`writeaccess.mjs`) and over `step-up.js` and `scopes.js` with the
backend's own modules and stubs (`be/stepup176.cjs`).

| Section | Change | Rests on |
|---|---|---|
| Front matter | Web baseline `7ad3c23`; `useWriteAccess.js` has a caller; a Books and films row. | `useLibrarySheet.js` |
| 1.1 | `hasWriteAccess` is per NSID (a list reads through it); `requestAccess` sends several in one trip. | `useWriteAccess.js` |
| 1.22 | `POST /oauth/step-up`'s caller is the Books and Films sheet. | `useLibrarySheet.js` |
| 2.2 (Step-up) | "No web screen calls it yet" replaced: `useWriteAccess`'s list form (`list`, `key`, `allowedFor`, `ask()`'s one trip and three ends), its caller, the sheet's words (14's), and the return difference (the web comes back to the tracker's page with the sheet closed; the app stays on the open sheet). | `useWriteAccess.js`, `useLibrarySheet.js`, `LibrarySheet.jsx` |
| 2.4.11 | `declaredScope`: every integration's collections after the base, in `INTEGRATIONS`' order, then the registered. | `scopes.js` |
| 2.4.13 | `SCOPE_PENDING`'s 600 for any integration's collection. | `step-up.js`, `scope-registry.js` |
| 2.4.14 | `INTEGRATIONS` (Bluesky, Bookhive, Popfeed): declared, never registered, never in the base; 62 checks. | `scopes.js`, `scope-registry.js`; check-oauth-scopes |
| 2.7 | Bookhive's search and Wikidata's SPARQL hosts (rows: what each sends, answers and throws; their defaults and env names; 14 reads the answers); a book's cover fetch and upload (row). | `catalogService.js`, `libraryService.js#uploadCover` |
| 3.1 | `Services/CatalogService.swift`, `Services/LibraryService.swift` listed, owner 14. | names list |
| 3.2 | `AppConfig.bookhiveURL`, `wikidataSparqlURL` and their defaults; Info.plist keys `TrackerBookhiveURL`, `TrackerWikidataSparqlURL`. | `catalogService.js` |
| 3.4 | `AuthSession.hasWriteAccess(_ collections: [String])` (was `String?`); `allowedFor(_:_:)` in `WriteAccess.swift`; "No screen calls it yet" gone; the caller and the empty-list guard are 14's; `SignOutCoordinator.resetAfterSignOut`'s comment names the library store. | `useWriteAccess.js`, `useAuth.js` |
| 3.8 | Where 14's two services sit and what they use from here. | names list |
| 4 | Step 9a (new). | — |
| 5.17 | `allowedFor` and `hasWriteAccess` over lists: 11 rows and 5 precedence cases; `ask()`'s three ends and its guard, with the sheet's `returnPath`; seven step-up rows for Bookhive and Popfeed; the metadata's scope with the five new words; 62 checks. | Node 22 at `7ad3c23`; check-oauth-scopes L79 (L85, L86); check-library L339 |
| 6 | Question 9 settled by P10. | `useLibrarySheet.js` |
| Reconcile's "For 00 and the README" | I-60's entry marked overtaken by #176. | `useLibrarySheet.js` |
| 3.5 | Reconcile: no typed call takes `swapRecord`; 14's `LibraryService`, its one sender, writes through `procedure` and reads through `query`, raw, and the typed `putRecord` and `deleteRecord` stay as they are (decided here; 14 §3.8's sentence holds). | `libraryService.js#runOps`, `#listAll`; 14 §3.8 |
| 3.8 | Reconcile: the comment on 14's services names the catalogue's `HTTPStatusError(status:message:)` and the library's raw `query` and `procedure`. | 14 §3.7, §3.8 |
| 5.2 | Reconcile: row 30 gains check-library L341's two cases (Bookhive granted, Popfeed not), computed again. | `oauth-client-backend.js#grantAllowsWrite`; check-library L339, L341; Node 22 (`r0203/grant.mjs`) |
| 5.17 | Reconcile: the ask rows' pointer names 14 §5.5 rows 13 to 15, and that `redirecting` stays the web's. | 14 §5.5 |
| 2.2, 2.2a | Critic (2026-12-18): §2.2a moved whole, word for word, from the middle of §2.2's tail to just before §2.3, so `hadSession`, Status emission rules, Grants and Step-up end §2.2 and every "§2.2 "Grants"" and "§2.2 "Step-up"" cite lands on its block: here §1.1's `grantAllowsWrite`, `hasWriteAccess` and `requestAccess` rows, §2.3, §3.4's `AuthSession` comments, §5.17 and §6 question 9; elsewhere the README's "Web faults for the owner" lead and its session log's 2026-12-18 entry, and 14's §1.8 `useWriteAccess.js` row and §2.11's step-up bullet. Every "§2.2a" cite (the accounts, `switchTo`, the in-process swap, the sign-in lookup) still lands on §2.2a. No word in either section changed; nothing in them said "above" or "below" of the other. | H12; `git show cd6cab1b^:docs/ios/port/03-services.md` (`hadSession` and Status emission ended §2.2) |
| 2.2, 2.2a | Critic (2026-12-18): the fourth pass. Three sentences state what is, the facts unchanged: §2.2 "Grants" says sign-in asks for the base scope (§2.4.14), never `transition:generic`; the step-up's iOS paragraph says `step-up.js` checks `isAllowedRedirect`, so the exact native address of either kind is accepted (no "since S0.5", no earlier answer; §2.4.13's table keeps the 400 `BAD_REDIRECT` for any other address); §2.2a says `useAuth.signOutEverywhere` (the account you're in) resolves `{ ok, next }`. | J5; `backend/lib/scopes.js` L7-L11 (BASE); `backend/api/oauth/step-up.js` L84-L85; `src/hooks/useAuth.js` L187 |
| Log (the §2.2a move's row) | Critic (2026-12-18): the fourth pass. That row names the outside cites of §2.2 by their blocks (the README's "Web faults for the owner" lead and its session log's 2026-12-18 entry; 14's §1.8 `useWriteAccess.js` row and §2.11's step-up bullet) in place of line numbers, which other edits move; its line numbers had been taken before two lines were added above each. | J3; `grep -nE '03[^0-9]{0,3}§ ?2\.2([^0-9a]\|$)'` over `docs/ios/README.md` (L1393, L1783) and 14 (L325, L1136) as they stand |
| 1.1, 2.4.1, 2.4.13, 3.4, 6 | Critic (2026-12-18), the fifth pass: the step-up's native return is stated as what is (no "since S0.5", no earlier answer), as §2.2 states it; §5.17's vectors keep their "(before S0.5)" answers, which they record | `step-up.js` L84-85 at `7ad3c23` |

A second reading recomputed every added row with the same harnesses
(§5.17's 11 `hasWriteAccess` rows, 5 precedence cases, `ask()`'s four
cases, the seven step-up rows and the metadata's scope) and reran both
benches. One differed and is fixed: the `returnPath` `ask()` sends is
the sheet's `trackerPath(tracker.uri)`, `/profile/<did>/…`, never a
handle. The body's "since #176" asides are gone (the sections say what
the web does at `7ad3c23`), and §2.7's two search rows and the cover's
row say what each sends, answers and throws (`catalogService.js`,
`libraryService.js#uploadCover`).

What the packet had wrong or left out, followed from the code:

- 176-03-writeaccess: `ask()` sends the list as the hook joined it, so
  duplicates in the argument are sent twice (the backend's `new Set`
  folds them); `allowed` is false, not null, signed out or with nothing
  asked.
- An integration's collection is not exempt from `SCOPE_PENDING`: a
  server still holding the metadata from before #176 answers
  `undeclaredScope`, and with no registration date the wait is the whole
  600 s (§2.4.13, §5.17).

### For 00 and the README

- 00 §4.1 (`Net/BFF/WriteAccess.swift`): gains `allowedFor(_:_:)`.
  `AuthSession.hasWriteAccess` takes `[String]` (§3.4). 00 line 771's
  `hasWriteAccess(_:)` names the client's, which is unchanged.
- 00 §4.1: `Services/CatalogService.swift` and
  `Services/LibraryService.swift` are 14's (names list); the
  `Net/AppConfig.swift` row gains `bookhiveURL` and `wikidataSparqlURL`
  with their defaults `defaultBookhive` (`https://bookhive.buzz`) and
  `defaultWikidataSparql` (`https://query.wikidata.org/sparql`) (§3.2).
- 00 §1.4 step 4's Info.plist YAML gains `TrackerBookhiveURL:
  $(TRACKER_BOOKHIVE_URL)` and `TrackerWikidataSparqlURL:
  $(TRACKER_WIKIDATA_SPARQL_URL)`, and §2's `Tracker*` config keys row
  the two keys (unset reads as the default, §3.2).
- 00 §4.6: `WriteAccessTests` gains §5.17's `allowedFor` rows; the
  `AuthSession` rows run with it. No new suite.
- C-132: "11 calls `requestAccess([nsid])`. No screen asks yet (I-60)"
  is out of date: 14's library sheet calls `requestAccess` with Bookhive's
  one collection or Popfeed's four, and `hasWriteAccess` with the same
  list; what the sheet does with `.granted` is 14's.
- I-60 is overtaken by #176 (the web has a caller, so the app ports the
  screen that asks: 14 §2.11). 00 closes it; no new marker.
- No new ruling and no new owner question.
- Build plan: K3.1's write-access item takes `allowedFor` and the list
  form of `AuthSession.hasWriteAccess` with `WriteAccessTests` (its
  "I-60" becomes "the caller is 14's sheet"), and K3.1's `AppConfig` the
  two hosts; the app target's `AppConfig+InfoPlist` reads the two keys.
  14's `CatalogService` and `LibraryService` follow K3.1.
- Reconcile: 00 §3's `RepoAgent` block is unchanged: the typed
  `putRecord` and `deleteRecord` take no `swapRecord:`, and 14's
  `LibraryService` sends its writes through `procedure` (§3.5). No new
  ruling. `BFFClientTests` row 30 gains L341's two cases (§5.2), no new
  suite.

## Update log (2026-12-25: as built)

The services are built (README K3.1, K3.2, N6.5). Corrected in place: §2.2
step 2, §2.5, §2.6, §5.10, §5.11. The rest, where §3 and the files differ:

| Section | As built |
|---|---|
| §2.6, §5.4 | `Content-Range: 0-24/*` gives no count (supabase-js: `NaN`); a `Retry-After` that is no number waits 0 s, as `parseInt(…) || 0` does, and one past 60 s gives the refusal at once (the web waits however long it says) |
| §3.1 | `DescribeRepoOutput`, `ListSpacesOutput` and `ListMembersOutput` are not built: §3.5's signatures return `[String]?` and tuples |
| §3.3 | an answer is read to 32 MB unpacked, then `URLError(.dataLengthExceedsMaximum)`; only http and https are asked; what others wrote passes `JSONValue.foreign` (C-240) |
| §3.4 | `BFFClient` and `AuthSession` take a trailing `clock: any StoreClock`; `proxyCallData` has `as did`; `AuthSession.openPath` carries `switchAccount`'s `to:`; an answer touches the sign-in state only while the token it was sent with is still the session's; `WebAuthError` is in `XRPCError.swift` (00 §3.5) |
| §3.4, §3.6, §3.7 | the value types are `Hashable` |
| §1.8, §2.8, §3.8 | `createGroupSpace` isn't built: `SpaceStore.createGroupSteps` runs `createSpace`, `putMember` and `writeSpaceDescriptor` one at a time, so that one refused can be gone on with |
| §3.6, 05 §2.5.8 | `HTTPResponse.json()` throws `DecodingError.dataCorrupted`, the parse error underneath, so "a page that isn't JSON" reads as failed |
| §3.8 | `ConnectionService.init(agent:clock:)`, `ImageService.init(agent:identity:clock:)`, `LiveStoreServices.init(client:spaces:identity:transport:ids:clock:)`; `createBskyPost(facets: [Facet]?)`; `uploadEntryImages` returns `[EntryImage]` |
| §5.5 | an answer with no record in it throws in `loadSingleton`, `updateTracker` and `mutateProject`; the web merges over `{}` and writes the result back |
| §5.10 | when the read of the trackers fails (500, offline) a feed item's `fields` is nil, so a column kept off its owner's profile isn't shown; a tracker missing from a good answer still keeps them |

Suites: `HTTPTransportTests`, `XRPCErrorTests`, `AppConfigTests`,
`BFFAccountsTests`, `AuthSessionTests`, `RepoAgentTests`, `BFFFaultTests`,
`AuthFaultTests` and `SignInFlowTests` beside those §5 names.

Deliberate differences from the web, beside those above: `submitReport` reads
a 2xx that isn't JSON (a proxy's page) as a failure; `loadBskyFollows` stops
when a host hands back a cursor it gave before (the web's too now); a space's row without its
record fails that collection's read, so the store keeps what it holds; a
card's picture not uploaded in 5 s is cancelled.

## Update log (2026-12-26: the web's faults, mended in both)

`../web-faults.md` §2 has each. Here: "no such record" (§2.3, §3.3, §5.5; 00
C-250), a handle's lookup that a 408 or 429 answered (§2.2a, §5.13a),
`putRecord(…, swap:)` (§3.5, I-122), `ComposedPost.rkey` for a post that waited
(00 C-248), and `createGroupSpace` gone from the web. The web draws every
picture again, follows a cursor to an end, holds what strangers wrote to the
port's limits (`src/utils/foreign.js`, C-240), and gives a host 8 s a list
when it reads a group.

## Update log (2026-12-26: Delete account)

00 I-110 settled, C-258; the contract is `docs/design/account-deletion.md`
(§9 the endpoint and its codes, §14 iOS's files). Here: `POST /account/delete`
(§1.22), `DATA_DELETED`, `issuer` and `capabilities.accountDeletion` (§2.4.3),
Forget (§2.2a, §3.4). As built: `AccountDeletionRunner`
(`Services/AccountDeletionRunner.swift`), one actor for one DID, reads the host
afresh and deletes by `applyWrites` (`RepoAgent.applyDeletes`), then the
spaces, then the server, then the device. It reads two codes the proxy adds
since: `HOST_ERROR` (the host answered and was in trouble) and `HOST_UNCLEAR`
(nothing sure came back, so the same request is safe to send again), and keeps
the host's rate-limit headers (`limit`, `retryAfter`). A signed-out account is
signed in to again by its DID, never its handle, which may be someone else's by
now. Suites: `AccountDeletionRunnerTests`, over `Support/DeletionHost.swift`.
Nothing here has met a real host.

### The second round (the same day)

`../web-faults.md` §2 has it by number. Here: a 404 that doesn't say the record
is missing asks the list (§2.3, §5.5, C-263), the Bluesky profile's read throws
(§2.8.1), only a host's own word that it doesn't know spaces is kept as a no
(§2.8.2, §5.6, C-264), only a lookup that says so finds no account (§2.2a,
§5.13a, C-265), the proxy's `HOST_UNCLEAR` and 502 (§2.4.5, C-259), and what a
group's read may ask (§2.4.7). `lib/spaces.js` no longer needs
`@atproto/identity` stubbed when it is bundled for a test: its DID documents
come through `hosts.js`.

## Update log (2026-12-26: the web's last round)

`../web-faults.md` §2. Here: a read goes as the account it names, as a write
does (§3.4, §3.8 with `SpaceService.of(_:)`, §5.2a row 36; 00 C-128); outside
the store, `SpaceFieldShare.load(space:substrate:did:)` and
`AppServices.posts(of:)`, whose `posts` and `connections` are gone. `logout`'s
second press counts after 0.6 s (§3.4, 00 C-275). `@atproto/identity`, named
above as a thing a test stood in for, has left `backend/package.json`.

## Update log (2026-12-28: your Bluesky follows and blocks)

`27-bluesky-graph.md` §2 is the spec (00 C-284). Here: `BskyGraphService`
(new), `AppViewClient.rpc`, `PostgRESTQuery.range(from:limit:)`, and §2.8.7:
wherever it says `trackerapp_follow_records` or `trackerapp_block_records` the
views `trackerapp_follow_edges` and `trackerapp_block_edges` are asked first,
your blocks and who blocked you are two reads, and lists too long for an address
are split. Suites: `BskyGraphServiceTests`, `FeedEdgesTests`, `FeedServiceTests`.

## Update log (2026-12-27: spaces in the live form, the calls)

00 C-290. §1.1, §1.8, §2.4.5, §2.4.7, §2.8.2, §3.5, §3.8 and §5.6 follow
`src/services/spaceService.js` and `backend/lib/spaces.js` at `fe7dc45` (#185):
a space is made, described, changed and deleted by `com.atproto.space.*`, its
members are `com.atproto.memberspace.*`, a listing names its type, and no
member is put on the personal space. Whether a host serves spaces is kept for
each account. A group's members are read from the list it publishes where the
group isn't yours. `SpaceReadResult.Failure` says which collection, and your
own rows of a read come whole (C-240 is for other people's). `AccountDeletionRunner`
lists by type wherever it lists (`docs/design/account-deletion.md` §6).

`SpaceSupportCache` is a `Mutex` rather than an actor, so that a sign-out
forgets in the turn it happens. The `simplespace` calls, `AppAccess` and
`appAccess` are gone; logs dated before today still name them. C-283's gate went
the same day, `BFFCapabilities.spacesForm` with it: every build sends these where
`capabilities.spaces` is true. None of them has met a real host.

## Update log (2026-12-28: Atmosphere Groups, the network)

D-34, `docs/GROUPS.md`; 00 C-291, C-293 and C-295. New: §1.25, §2.4.15,
§2.8.17 and §5.6a; §2.5 has the second trip through the sign-in's own sheet;
§1.1, §1.22, §2.4.3, §3.1, §3.4 and §3.8 follow. The web is
`oauth-client-backend.js` "Atmosphere Groups", `src/services/groupService.js` and
`backend/api/groups/[action].js`, whose `login` answers where the trip will end
and whose `callback` comes back to a native address since the same day: deploy
the backend before a build that offers Sign in as the group.

Where Swift parts from the web, on purpose: a page of join requests or of invites
sent with no list in it throws, where the web reads none; an invite sent that
names no record is left out, since it couldn't be taken back; a picture that
isn't one is refused. None of it has met a real group host.

With the store, the same day (02's log): `capabilities()`, `leave(_:mayGoOn:)`,
and a group whose own host is silent throws where the web reads an empty one.

## Update log (2026-12-28: Atmosphere Groups, the data layer gone over again)

§3.4: other `capabilities` for the account you're in are told to the stores
(`spacesNeedRefresh()`). §2.8.17: `joinRequests` asks before each further page.

## Update log (2026-12-28: Atmosphere Groups, gone over by others)

00 C-299. §2.8.17: `ownRoster`, and `others:` on the four writes over a record that is
there. §5.6a: the group host the tests stand in with refuses what a real one does.

## Update log (2027-01-01: the account's own records from its own host)

00 C-330. New: §3.5a; §2.8.1 has the cuts, §3.3 `HTTPRequest.idle`, §3.8
`forOneLoad` and `loadCheckinRecords`. A call that gets through a session which
had nothing behind it asks about the session again (§2.2), since the answer that
said so named no host. (`OwnRepoReaderTests`, `OwnReadsTests`)

## Update log (2027-01-01: the terms, the email choices and long boards)

§1.22, §2.4.3 and the new §2.4.16: `POST /account/terms` and `GET|POST
/account/email`, and what `/oauth/session` says of them (00 C-311; `TermsTests`).
§1.14, §2.6, §2.8.8, §3.8, §5.11: `loadChallengeStandings` reads the top of a
board in order, how many it ranks, and the viewer's own place past the ones
read.
