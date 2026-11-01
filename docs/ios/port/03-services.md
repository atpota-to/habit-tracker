# 03 · Services, network and the backend contract (iOS port spec)

Scope: everything the web app uses to talk to the outside world, and the
backend contract it relies on.

| Area | Files read in full |
|---|---|
| BFF auth client | `oauth-client-backend.js` (and its caller `src/hooks/useAuth.js` for the singleton rules) |
| Services | `src/services/{bskyService,challengeService,connectionService,discoveryService,feedService,friendsService,levelingService,notificationService,postService,pushService,referralService,reportService,spaceService,supabase,supporterService,trackerService}.js` |
| Spaces vocabulary the services read | `src/constants/spaces.js`, `src/utils/spaceUri.js` (owned by 01 and 04; named here for `REFUSAL_CODES`, `CLOSED_SPACE_CODES`, `POLICY`, `groupKindOf`, `hostedSpaceUri`, `recordKeyToDid`) |
| Identity / hosts | `src/utils/{appViewService,plcDirectoryService,didResolver,versionService}.js` |
| Backend HTTP | `backend/api/oauth/{login,callback,session,logout,proxy,upload-blob}.js`, `backend/api/spaces/read.js`, `backend/api/groups/host.js`, `backend/api/moderation/report.js`, `backend/api/push/{config,send,subscription}.js`, `backend/api/stripe/{create-checkout-session,create-portal-session,status,webhooks}.js`, `backend/api/{client-metadata,jwks}.js`, `backend/vercel.json` |
| Backend libs the contract depends on | `backend/lib/{config,oauth-storage,oauth-client,restore,spaces,groupHost,stripe,push,push-schedule,push-store,supabase,ttl-cache}.js` |
| SQL the frontend reads | `sql/001`…`sql/024` (every table, view and RPC named below) |
| Check scripts | `scripts/check-moderation.mjs`, `scripts/check-referrals.mjs`, `scripts/check-sharing.mjs` (postService part), `scripts/check-reminders.mjs`, `scripts/check-social-models.mjs` (reportService part), `scripts/check-preview-social.mjs` (PostgREST + hosts parts), `backend/scripts/check-push.mjs` |
| Library behaviour verified at source | `@supabase/postgrest-js@2.108.2` and `@supabase/supabase-js@2.108.2` (the lockfile's resolved versions), `@atproto/oauth-client@0.6.1` (callback/appState) |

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

### 1.1 `oauth-client-backend.js`: `class BackendOAuthClient`

Constants:

| Name | Value | Purpose |
|---|---|---|
| `SESSION_PREFIX` | `'tracker-backend-session-'` | localStorage key prefix: one BFF token per DID |
| `ACTIVE_DID_KEY` | `'tracker-backend-did'` | the active account pointer |
| `PROFILE_PREFIX` | `'tracker-backend-profile-'` | last confirmed `{ session, capabilities }` per DID, for an offline cold launch |
| `SESSION_CHECK_TIMEOUT_MS` | `8000` | `/oauth/session` timeout before launching offline |
| `SIGN_IN_CODES` | `{ FRONTEND_SESSION_INVALID: 'expired', OAUTH_SESSION_MISSING: 'reauth' }` | the two 401 codes that mean "sign in again" |
| `isTransientStatus(s)` | `s >= 500 \|\| s === 408 \|\| s === 429` | a session-check status that is not an answer |
| `SIGN_IN_KEY` | `'tracker-backend-signin'` | the sign-ins this browser started and hasn't seen come back: `[{ nonce, at }]`, newest last; localStorage, else (storage blocked) this tab's sessionStorage |
| `SIGN_IN_KEEP` | `5` | pending sign-ins kept, so two tabs signing in at once both land |
| `SIGN_IN_WINDOW_MS` (exported) | `15 * 60 * 1000` | how long a started sign-in may take to come back before its nonce is refused |
| `CALLBACK_PARAMS` (exported) | `['session', 'did', 'signin', 'error']` | the OAuth trip's params; they never stay on the address |
| `CALLBACK_EXTRA_PARAMS` (exported) | `['error_description']` | the failed sign-in's description the backend sends beside `error` (§2.4.2); dropped from the address the same way |
| `PROXY_TIMEOUT_MS` (exported) | `30 * 1000` | the whole of one `/oauth/proxy` call, headers and body |
| `SPACE_READ_TIMEOUT_MS` (exported) | `45 * 1000` | one `/spaces/read` or `/groups/host` call |
| `UPLOAD_TIMEOUT_MS` (exported) | `120 * 1000` | one `/oauth/upload-blob` call |
| `CLEAR_RECORDS_TIMEOUT_MS` (exported) | `120 * 1000` | `com.atproto.space.clearRecords` through the proxy (Delete what I wrote; the host carries on whether or not anyone waits) |

Pure exports (asserted by the shell checks and `scripts/check-spaces.mjs`):

| Name | Signature | Purpose |
|---|---|---|
| `addPendingSignIn` | `(pending, nonce, now) => pending` | the live entries minus any with the same nonce, plus `{ nonce, at: now }`, the last `SIGN_IN_KEEP` kept |
| `claimPendingSignIn` | `(pending, nonce, now) => { ok, pending }` | `ok` when a live entry has that nonce; `pending` = the live list without it when `ok` (a nonce is good once), else the live list |
| `readCallbackQuery` | `(search) => { session, did, signin, error, found, search, description? }` | the trip's params off a `'?…'` query (each `''` when absent; `found` when any of `CALLBACK_PARAMS` or `error_description` was present), `description` only when `error_description` was non-empty, and the query without all five |
| `normalizeCapabilities` | `(raw) => capabilities` | `/oauth/session`'s `capabilities` read defensively (§2.4.3): `spaces` only `=== true`; `spaceTypes` each `=== true`, or, from an older backend that names no types, `personal` and `group` = `spaces` and `hostedGroup` false; `spacesEnv` the boolean sent, else `spaces`; `spacesRefused`, `spacesWildcard` `=== true`; `groups` `=== true` and only with `spaceTypes.hostedGroup` true; `groupHosts` the strings matching `/^[a-z0-9.-]+$/i`, at most 8; `scopeUnknown: true` present only when sent as `true` |
| `fetchJson` | `(url, init, ms = PROXY_TIMEOUT_MS) => { res, data }` | `fetch` then `res.json()` (`{}` when the body isn't JSON), both inside one `ms` deadline; past it, an `Error('The server didn’t answer in time.')` with `code: 'TIMEOUT'`, `name: 'TimeoutError'` and no `status` (a body the deadline cut off is no answer, not an empty one) |

An entry is live (`isPending`) when its `nonce` is a non-empty string, `at`
is finite, `at <= now + 60_000` and `now - at < SIGN_IN_WINDOW_MS`.
`readCallbackQuery` reads a second `?` inside the query as the start of more
params (`?signin=a?error=b` gives `signin 'a'`, `error 'b'`). A key repeated
before that second `?` keeps its first value (`URLSearchParams.get`); one
after it replaces the earlier value, the last one there winning
(`?signin=a&signin=b` gives `'a'`; `?signin=a?signin=b&signin=c` gives `'c'`).

iOS ports none of the nonce storage (`SIGN_IN_KEY`, `SIGN_IN_KEEP`,
`SIGN_IN_WINDOW_MS`, the pending list, `_startSignIn`, `_claimSignIn`):
`completeSignIn(callbackURL:attempt:)` takes a URL only from the completion
handler of the `ASWebAuthenticationSession` this `AuthSession` started, at
most once and only while that sign-in is in flight, and the `SignInAttempt`
held in memory stands in for the nonce (§2.5, §3.4; 00 C-15, I-10). No other
path calls it. `CALLBACK_PARAMS` and `CALLBACK_EXTRA_PARAMS` survive as the
five names `RouteParser` strips from every address (00 C-15).

Instance state: `backendUrl` (`VITE_BACKEND_URL` with trailing `/` stripped),
`sessionToken`, `userDid`, `session` (`{ did, sub, handle, displayName, avatar }`),
`agent`, `authError` (a failed sign-in's code), `authErrorDescription` (its
description, only beside a code), `capabilities` (`normalizeCapabilities(null)`
by default: everything false, `groupHosts: []`), `_capsConfirmedFor` (the DID
whose capabilities a `/oauth/session` answer confirmed in this process, not a
cached copy), `offline`, `needsSignIn`, `signInReason` (`'expired' | 'reauth' |
null`), `_listeners` (Set), `_revalidating` (single-flight promise).

| Member | Signature | Purpose |
|---|---|---|
| `onChange` | `(fn) => unsubscribe` | subscribe to status changes |
| `_emit` | `() => void` | call every listener with `getStatus()`, swallowing listener errors |
| `getStatus` | `() => { offline, needsSignIn, signInReason, session, capabilities }` | current status snapshot |
| `_setSignIn` | `(reason: 'expired'\|'reauth'\|null) => void` | set needsSignIn/signInReason; emits only on a change |
| `_failure` | `(res, data, fallback) => Error{code,status,bodyless?}` | turn a failed backend response into an Error; raises needsSignIn on the two session 401s (§2.3) |
| `_noteSuccess` | `() => void` | after a successful proxy call, space read or group host call: clear `'reauth'`; if offline, `revalidate()` (fire and forget) |
| `_readProfile` / `_writeProfile` / `_clearProfile` | `(did)` | the per-DID profile cache; `_writeProfile` never stores a `scopeUnknown` answer (it keeps the copy's last known capabilities, or none) |
| `_enterOffline` | `() => { authenticated: true, session, offline: true }` | sign in on the saved token without the backend's word |
| `_applySession` | `(data) => void` | apply a confirmed `/oauth/session` answer |
| `_capabilitiesFrom` | `(raw, did) => capabilities` | the capabilities an answer leaves this client with (§2.2): a known answer as is (and confirmed for `did`); a `scopeUnknown` one keeps what this process confirmed for `did`, else the cached profile's known copy, else the unknown answer |
| `_checkSession` | `() => Promise<{ res, data }>` | `GET /oauth/session` with the 8 s abort timeout; throws on network error/abort |
| `_tokenFor` / `_setToken` / `_clearToken` | `(did[, token])` | token storage with the active pointer |
| `_startSignIn` | `() => nonce` | a fresh 128-bit nonce (32 lowercase hex), added to the pending list in the first store that accepts the write |
| `_claimSignIn` | `(nonce) => bool` | spend a returning nonce in every store; true when either held it live |
| `initialize` | `() => Promise<{ authenticated, session, offline? }>` | consume a callback redirect only when its `signin` nonce is this browser's, else restore the saved token; then validate |
| `revalidate` | `() => Promise<status>` | ask the backend about the saved session again; never signs out |
| `signIn` | `(handle, { redirectPath }?) => void` | navigate to `${backend}/oauth/login?handle&redirect_uri`, the return address carrying `?signin=<nonce>` |
| `signOut` | `() => Promise<void>` | best-effort `POST /oauth/logout`, then clear all local auth state and emit |
| `proxyCall` | `(httpMethod, xrpcMethod, params = {}, body = null, { atprotoProxy, timeoutMs }?) => Promise<data>` | one XRPC call through `/oauth/proxy`, within `timeoutMs` (default `PROXY_TIMEOUT_MS`) |
| `readSpace` | `(space, collections, { dids, record }?) => Promise<{ space, records, writers, partial, truncated, writersTruncated, failures }>` | `POST /spaces/read` (§2.4.7) within `SPACE_READ_TIMEOUT_MS`; a refusal THROWS (§2.3) |
| `groupHost` | `(method, params = {}) => Promise<data>` | `POST /groups/host` (§2.4.13) within `SPACE_READ_TIMEOUT_MS`; a refusal THROWS; resolves `data`, or `{}` when it is null |
| `_buildAgent` | `() => agent` | an object shaped like `@atproto/api`'s Agent (below) |

The agent (`_buildAgent`), every method resolves `{ data }`. The space rows are
the October 29 2026 alpha: `com.atproto.simplespace.*` is gone, and the agent
never offers the credential methods (`getDelegationToken`,
`getSpaceCredential`), which run in the backend only.

| Path | HTTP | NSID |
|---|---|---|
| `com.atproto.repo.createRecord(params)` | POST | `com.atproto.repo.createRecord` |
| `com.atproto.repo.putRecord(params)` | POST | `com.atproto.repo.putRecord` |
| `com.atproto.repo.deleteRecord(params)` | POST | `com.atproto.repo.deleteRecord` |
| `com.atproto.repo.getRecord(params)` | GET | `com.atproto.repo.getRecord` |
| `com.atproto.repo.listRecords(params)` | GET | `com.atproto.repo.listRecords` |
| `com.atproto.repo.describeRepo(params)` | GET | `com.atproto.repo.describeRepo` |
| `com.atproto.space.{putRecord,deleteRecord,createSpace,updateSpace,deleteSpace}` | POST | `com.atproto.space.*` |
| `com.atproto.space.clearRecords(params)` | POST, `timeoutMs: CLEAR_RECORDS_TIMEOUT_MS` | `com.atproto.space.clearRecords` |
| `com.atproto.space.{getRecord,listRecords,listSpaces,getSpace}` | GET | `com.atproto.space.*` |
| `com.atproto.memberspace.{putMember,removeMember}` | POST | `com.atproto.memberspace.*` |
| `com.atproto.memberspace.listMembers(params)` | GET | `com.atproto.memberspace.listMembers` |
| `app.bsky.actor.getProfile(params)` | GET + `X-Atproto-Proxy: did:web:api.bsky.app#bsky_appview` | `app.bsky.actor.getProfile` (unused today, kept) |
| `uploadBlob(bytes, { encoding })` | `POST /oauth/upload-blob` JSON `{ blob: base64, encoding }`, within `UPLOAD_TIMEOUT_MS` | returns `{ data: { blob } }` |

### 1.2 `src/utils/appViewService.js`

| Name | Signature | Purpose |
|---|---|---|
| `DEFAULT_APPVIEW` | `'https://public.api.bsky.app'` | public Bluesky AppView |
| `APPVIEW_KEY` | `'tracker-appview-url'` | user override (localStorage) |
| `getAppViewUrl` | `() => string` | override with trailing `/` stripped, else default |
| `setAppViewUrl` | `(url) => void` | store (trailing `/` stripped) or remove when falsy |
| `buildXrpcUrl` | `(method, params = {}) => string` | `${base}/xrpc/${method}?${URLSearchParams(non-null params)}`; no `?` when empty |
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

`APP_VERSION`/`COMMIT_SHORT`/`BUILD_TIMESTAMP` (build-time globals, defaults
`'0.0.0'`/`'dev'`/`0`), `CHECK_INTERVAL_MS = 10 * 60 * 1000`, `onUpdate(fn)`,
`getVersionInfo() => { version, commit, buildTime: Date|null }` (buildTime =
`BUILD_TIMESTAMP * 1000` ms), `hasPendingReload()`, `reloadForUpdate()`,
`applyPendingReload()`, `setBusy(busy)`, `checkForUpdates() => true|false|null`,
`init()`. Everything except `getVersionInfo` is service-worker machinery with
no iOS equivalent (§2.10).

### 1.6 `src/services/supabase.js`

`supabase = new PostgrestClient('<VITE_SUPABASE_URL>/rest/v1', { schema: 'trackerapp', headers: { apikey, Authorization: 'Bearer <anon>' }, retry: false, fetch: timeoutFetch(fetch, APPVIEW_TIMEOUT_MS) })`
(a bare `@supabase/postgrest-js` client since this branch, §2.6), or `null`
when either value is missing, the URL isn't `http(s)`, or the client can't be
built. `APPVIEW_TIMEOUT_MS = 15_000` (exported); `timeoutFetch(fetchImpl, ms)`
(exported): the request and its whole body within `ms`, else an
`AbortError`. `requireSupabase()` throws
`'Supabase is not configured (set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY).'`
(unused). Hooks only ever test `!!supabase` ("the AppView is configured"); every
query lives in a service.

### 1.7 `src/services/trackerService.js`

| Name | Signature | Purpose |
|---|---|---|
| `NS` | `'to.atpota.tracker'` | the namespace |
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
| `loadBskyProfileRecord` | `(agent, did) => value\|null` | own `app.bsky.actor.profile/self`; any error → null |
| `updateTracker` | `(agent, did, substrate, rkey, fields) => tracker` | read-merge-write (direct path) |
| `deleteTracker` | `(agent, did, substrate, rkey) => void` | deleteRecord (direct path) |
| `logNumber` | `(agent, did, { trackerUri, date, value, note, visibility = 'unlisted' }) => entry` | deterministic day rkey upsert (direct path) |
| `appendEntry` | `(agent, did, { trackerUri, substrate, date, note, title, choice, fields, images, visibility = 'unlisted' }) => entry` | TID rkey (list/dataset; direct path) |
| `loadEntries` | `(agent, did, trackerUri) => entry[]` | every entry, filtered client-side, `byEntryTime` |
| `byEntryTime` | `(a, b) => number` | date, createdAt ascending |
| `loadEntriesByTracker` | `(agent, did) => { [trackerUri]: entry[] }` | one pass over `…entry`, grouped through `entryForStore`, each `byEntryTime` |
| `entryTrackerUri` | `(value) => uri\|null` | the tracker an entry names, read as the consumer reads it: a non-empty string, else a strongRef's non-empty `uri` |
| `entryForStore` | `(r, extra = {}) => { tracker, entry }\|null` | an entry as the store keeps it: filed under `entryTrackerUri`, `value.tracker` rewritten to that string when it was a strongRef, `rkey` = `r.rkey` or the URI's last segment, `extra` (e.g. `{ space }`) spread in; null when it names no tracker |
| `deleteEntry` / `deleteEntryForDate` | `(agent, did, rkey)` / `(agent, did, trackerUri, date)` | direct path |
| `stripLinkedDone` (private) | `(milestones) => milestones` | drop `done`/`doneAt` on rows with `trackerUri` |
| `mutateProject` | `(agent, did, rkey, mutator, { space })` | serialized (module-global chain) read-merge-write |
| `toggleMilestone` | `(agent, did, rkey, milestoneId, opts)` | flip a MANUAL milestone, refuse linked |
| `projectPercent` | `(project, { resolveDone }) => number in [0,1]` | weighted completion fraction |

### 1.8 `src/services/spaceService.js`

The October 29 2026 alpha (`com.atproto.space.*`, `com.atproto.memberspace.*`,
policy objects) and Open Social group hosts (D-24). Everything goes through
the BFF: the agent's space methods for your own repo in a space and for the
spaces themselves, `oauthClient.readSpace` (`/spaces/read`) for another
member's repo, `oauthClient.groupHost` (`/groups/host`) for a group host.

| Name | Signature | Purpose |
|---|---|---|
| `SUPPORT_PREFIX` (private) | `'tracker-spaces-support-'` | the probe cached per DID: `{ v: true }` or `{ v: false, reason: 'pds', at }` |
| `UNSUPPORTED_CODES` (private) | `{'MethodNotImplemented','XRPCNotSupported','NotImplemented'}` | (`InvalidRequest` is NOT one: XRPC's generic 400 proves nothing) |
| `looksUnsupported` | `(err) => bool` | status 404 or 501, or a code above |
| `looksScopeMissing` | `(err) => bool` | code `ScopeMissingError`/`InsufficientScope`, or a 403 whose message matches `/missing required scope\|insufficient.?scope/i` |
| `NO_TTL_MS` (private) | `24 * 60 * 60 * 1000` | a cached "no" from the host expires; a "yes" never does |
| `resetSupportCache` | `(did = null) => void` | forget that DID's probe (all, without one), memory and storage, plus the old browser-wide key `tracker-spaces-support` |
| `capabilityReason` | `(caps) => 'refused'\|'env-off'\|'not-granted'\|null` | why this session can't use spaces before any call, from `/oauth/session`'s capabilities; null when it can try, or when `scopeUnknown` |
| `probeSupport` | `(oauthClient, { force, did }) => { supported, reason, error? }` | the capability gate, then one `listSpaces` for a type the grant covers (§2.8.2) |
| `listSpaces` | `(agent, { spaceType, did }) => uri[]` | every space of one type you hold a repo in or are the authority of; `spaceType` required (throws `'listSpaces needs a spaceType'`); 100 a page, at most `LIST_PAGES = 20` pages |
| `getSpace` | `(agent, space) => { uri, policy }\|null` | the owner's alone on the alpha |
| `createSpace` | `(agent, spaceType, { skey, policy }) => uri\|null` | throws `'createSpace needs a spaceType and a policy'` without both |
| `updateSpace` | `(agent, space, policy)` | replace the policy, whole |
| `deleteSpace` | `(agent, space)` | |
| `clearMySpaceRecords` | `(agent, space, did)` | `clearRecords` on your own repo there (Delete what I wrote) |
| `ensurePersonalSpace` | `(agent, did) => uri` | create-or-name the `self` personal space |
| `createGroupSpace` | `(agent, did, { skey }) => uri\|null` | a new app-made group's space (TID skey from the PDS unless given) |
| `writeSpaceDescriptor` | `(agent, did, space, { name, description, rkey }) => { rkey, value }` | the folder record that names a group |
| `loadSpaceLabel` | `(oauthClient, space, { group }) => string\|null` | an app-made group's name from the AUTHORITY's records only; a hosted group's from the host's view; throws when the read fails |
| `listMembers` / `putMember` / `removeMember` | `(agent, space, …, { me })` | the member list of an app-made group you own (`NotSpaceOwner` otherwise); never the owner |
| `loadGroupMembers` | `(oauthClient, space, { me }) => { members: [{ did, joined, owner }], partial }` | who is in an app-made group, the authority first |
| `putSpaceRecord` / `deleteSpaceRecord` | `(agent, space, did, collection, rkey[, record])` | your own repo in a space |
| `SPACE_LIST_LIMIT` (exported) | `1000` | `listRecords`' page |
| `SPACE_LIST_MAX_PAGES` (exported) | `250` | the safety stop; reaching it marks the read `truncated` |
| `listSpaceRecords` | `(agent, space, did, collection) => rows (+ rows.truncated)` | one collection of one repo in a space, paged to the end |
| `spaceReadClosedCode` | `(err) => code\|null` | the closed code a failed read of your own records names |
| `spaceReadFailureKind` | `(err) => 'definite'\|'transient'` | how sure that failure is |
| `onSpaceRead` | `(fn \| null) => void` | the one listener told `(space, code \| null)` after each read through the backend (`state/spaceStore.js` keeps `refusedBySpace` from it) |
| `readAcrossMembers` | `(oauthClient, space, collections, { dids, record }) => answer` | `/spaces/read` through `oauthClient.readSpace`, `partial` made to agree with what the answer names |
| `readCutShort` | `(out, did, collection) => bool` | did this read stop short of that writer's records of that collection for a reason reading again won't change (`truncated`) |
| `isOwnSpace` | `(spaceUri, did) => bool` | an app-made group whose authority is `did` |
| `hostedPartFrom` | `(view, { host, basic }) => part` | a group host's `getGroup` answer as the group row's hosted part, plus its roster |
| `loadHostedRoster` | `(oauthClient, groupDid) => member[]` | the host's roster for one group |
| `loadHostedGroups` | `(oauthClient, { also, all }) => { rows, truncated, partial }` | the Open Social groups you're in, each with its detail |
| `loadHostedGroup` | `(oauthClient, groupDid) => part` | one group read afresh |
| `addAppToGroup` | `(oauthClient, groupDid) => { uri }` | add the app's space to an Open Social group |
| `loadSpaceTrackers` / `loadSpaceEntriesByTracker` / `loadSpaceFolders` | | the app's data out of one space, in the public loaders' shapes |
| `loadSpaceBundle` | `(agent, did, space) => { space, trackers, entriesByTracker, folders, challenges, participations, failed, failedWhy, failedCode, truncated }` | never throws |
| `SPACE_READ_MAX_DIDS` (exported) | `500` | the most DIDs one `/spaces/read` may name (the backend's `MAX_DIDS`) |
| `readParticipants` (private) | `(oauthClient, space) => answer` | one participants read shared by every board that asks within 400 ms |
| `loadSpaceChallengeField` | `(oauthClient, space, substrate) => { participants, trackers, entriesByTracker, partial, truncated, writers }` | the private league's data, in two reads |

### 1.9 `src/services/connectionService.js`

`PAGE = 100`, `DEFAULT_MAX_PAGES = 40`. `listForeignRecords(agent, did, collection, { maxPages, stopBefore }) => { records: value[], capped, oldest }`
(newest record key first; `stopBefore` (ms) stops once a page ends on a record whose TID key was made before then; `capped` only when the page cap stopped a read that still needed records; `oldest` = `{ at: <its key's TID time or null>, value }` of the last record read, or null);
`listRepoCollections(agent, did) => string[] | null` (never throws; null = couldn't list);
`previewConnection(agent, did, connection, scale = 0) => { records: count, entries, capped }`;
`fetchSampleFields(agent, did, collection) => { sample, fields: [{ path, preview }], count }` (never throws; on error `{ sample: null, fields: [] }` WITHOUT `count`).

### 1.10 `src/services/postService.js`

`BSKY_POST = 'app.bsky.feed.post'`, `MAX_THUMB_BYTES = 976 * 1024`,
`THUMB_WAIT_MS = 5000`. `uploadImageFromUrl(agent, url) => blob|null` (private,
never throws); `createBskyPost(agent, did, { text, facets, embed, langs }) => { uri, cid, rkey }`;
`sendComposedPost(agent, did, { message, mentions, embed, ogImageUrl, langs }) => { uri, cid, rkey }`.

### 1.11 `src/services/bskyService.js`

`searchActorsTypeahead(query, limit = 8, { onError }) => [{ did, handle, displayName, avatar }]` (never throws; `onError` hears a search that didn't answer);
`getProfiles(dids) => Map<did, { did, handle, displayName, avatar, description }>` (never throws).

### 1.12 `src/services/friendsService.js`

`IN_CHUNK = 50`. `loadBskyFollows(did, { max = 200 }) => { follows: [{ did, handle, displayName, avatar }], answered }`;
`loadPublicTrackerNames(dids) => { byDid: Map<did, [{ name, createdAt }]>, answered }`.

### 1.13 `src/services/feedService.js`

Tables: `FEED_VIEW='trackerapp_feed_entries'` (sql/025; was `ENTRY_TABLE`), `TRACKER_TABLE='trackerapp_tracker_records'`,
`FOLLOW_TABLE='trackerapp_follow_records'`, `LIKE_TABLE='trackerapp_like_records'`,
`COMMENT_TABLE='trackerapp_comment_records'`, `SUPPORTER_TABLE='trackerapp_supporters'`,
`BLOCK_TABLE='trackerapp_block_records'`.

| Name | Signature | Purpose |
|---|---|---|
| `loadBlockEdges` | `(viewerDid, { onError }) => { outgoing: Set<did>, incoming: Set<did> }` | the AppView's block rows on either side of the viewer; never throws |
| `loadBlockExclusion` | `(viewerDid, extra = [], { localOutgoing = false, onError }) => Set<did>` | both-direction block set over `loadBlockEdges`; never throws |
| `loadRelationship` | `(viewerDid, ownerDid) => { viewerFollowsOwner, ownerFollowsViewer }` (each bool\|null) | engagement gate input |
| `excludeAuthors` (private) | `(query, set) => query` | `did NOT IN (...)` |
| `loadGlobalFeed` | `({ viewerDid, blockedDids, localOutgoing = false, limit = 40, before, onError }) => item[]` | everyone's public activity |
| `loadFollowingFeed` | `({ did, followees, blockedDids, localOutgoing = false, limit = 40, before, onError }) => { items, followingCount, hasMore }` | `followingCount` null when unknown |
| `loadUserFeed` | `({ did, viewerDid, blockedDids, localOutgoing = false, limit = 30, before, onError }) => item[]` | one actor's public activity |
| `loadUserWeek` | `({ did, from, viewerDid, blockedDids, localOutgoing = false, limit = WEEK_ROWS, onError }) => { items, partial }` | one actor's public entries from a day on, for a profile's tiles (`WEEK_ROWS = 1000`) |
| `feedCursor` | `(row) => '<indexed_at>\|<uri>' \| null` | an item's paging cursor |
| `FOLLOW_CHUNK`, `URI_CHUNK` | `100`, `50` | DIDs per Following read; URIs per whole-row read |
| `loadSupporterSet` | `(dids) => Set<did>` | lenient (empty Set on any failure) |
| `enrichEntries` (private) | `(rows, viewerDid, excludeSet) => item[]` | rows → feed items |
| `loadFollowingDids` | `(did, { onError }) => did[]` | |
| `loadFollowerDids` | `(did, limit = 200, { onError }) => did[]` | newest first |
| `loadPublicTrackers` | `(did, limit = 30, { onError }) => discoveryRow[]` | |
| `loadFollowCounts` | `(did, { onError }) => { followers, following }` | |
| `loadEngagement` | `(subjectUri, viewerDid, blockedDids, { localOutgoing = false, onError }) => { likeCount, likedByMe, comments }` | one thread |
| `FEED_SUBJECT_COLLECTION` | `'to.atpota.tracker.entry'` | |

Every `onError` is optional and hears a read that failed while the call
still answers its empty value, so a screen can tell "couldn't load" from
"nothing yet" (architecture rule 9: a failed load is never read as none).

### 1.14 `src/services/challengeService.js`

`LEADERBOARD='trackerapp_challenge_leaderboard'`, `CHALLENGES='trackerapp_challenge_records'`,
`PARTICIPANTS='trackerapp_challenge_participant_records'`,
`CHALLENGE_COLUMNS='uri,did,handle,name,start_date,end_date,visibility,record'`,
`MAX_IN_LIST = 100`. `challengeReadsConfigured() => !!supabase`; `dark(uri)`
(private) `= !supabase || !uri || isSpaceUri(uri)`;
`loadChallengeStandings(uri, { limit = 200 }) => { rows, answered, failed }`;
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
`referralTier(count = 0) => name|null`; `nextReferralReward(count = 0) => { at, reward }|null`;
`referralPerks(count = 0) => { count, xp, premiumSchemes, supporter, tier }`;
`loadReferralCount(did) => number` (lenient 0); `readReferralCount(did) => number|null` (strict);
`loadReferralStats(did) => perks`; `loadReferralLeaderboard({ limit = 25 }) => [{ did, handle, referrals }]`;
`buildInviteLink({ handle, did, path, params }) => url`; `captureRefFromUrl() => ref|null`;
`getPendingRef() => ref|null`; `clearPendingRef()`.

### 1.19 `src/services/reportService.js`

`reportingEnabled = !!BACKEND_URL`; `REPORT_REASONS` (5 entries, §2.8.13);
`REPORT_DETAILS_MAX = 1000`; `SUBJECT_LABEL = { account:'account', tracker:'tracker', entry:'entry', challenge:'challenge' }`;
`subjectLabel(type) => SUBJECT_LABEL[type] || 'content'`;
`submitReport(oauthClient, subject, reason, details = '') => { id }` (throws with `status`/`code`).

### 1.20 `src/services/supporterService.js`

`PATREON_URL = VITE_PATREON_URL || ''`; `stripeEnabled = !!BACKEND_URL`;
`postForm(action, fields)` (private hidden form POST); `startCheckout(oauthClient, plan)` (throws `'Not signed in.'` without a session token; the form carries `session_token` and `user_handle`, never a DID: the backend reads the account off the token, and answers a form POST only with a 303, to Stripe or back to `/settings?support=error&reason=…` / `?support=already`);
`openBillingPortal(oauthClient)`; `fetchSupportInfo(oauthClient) => { ok, supporter, stripeConfigured }`;
`readSupporterSet(dids) => Set|null` (strict twin of `feedService.loadSupporterSet`).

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
| `GET /oauth/login` | none | `signIn` | yes (needs native redirect, §2.5) |
| `GET /oauth/callback` | none (AS redirect) | the AS | yes (needs native redirect) |
| `GET /oauth/session` | Bearer | `initialize`, `revalidate` | yes |
| `POST /oauth/logout` | Bearer | `signOut` | yes |
| `GET\|POST /oauth/proxy` | Bearer | every XRPC call | yes |
| `POST /oauth/upload-blob` | Bearer | `agent.uploadBlob` | yes |
| `POST /spaces/read` | Bearer | `readSpace` | yes |
| `POST /groups/host` | Bearer | `groupHost` | yes (Open Social groups, D-24) |
| `POST /moderation/report` | Bearer | `submitReport` | yes |
| `GET /push/config` | none | `getPushConfig` | no (local notifications) |
| `POST /push/subscription` | Bearer | `putReminder`/`deleteReminder`/`reminderStatus` | no |
| `GET\|POST /push/send` | `Bearer CRON_SECRET` | the cron | no |
| `POST /api/stripe/create-checkout-session` | form `session_token` or Bearer | `startCheckout` | no (C-93; 24) |
| `POST /api/stripe/create-portal-session` | Bearer or form `session_token` | `openBillingPortal` | no (C-93; 24) |
| `GET /api/stripe/status` | Bearer | `fetchSupportInfo` | yes (read-only) |
| `POST /api/stripe/webhooks` | Stripe signature | Stripe | n/a |
| `GET /oauth-client-metadata.json`, `GET /jwks.json` | none | the AS | n/a |

Note the Stripe routes are NOT rewritten: the client calls `${BACKEND_URL}/api/stripe/...`.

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
   Use the shared `jsTrim` from the utils spec (02-store names it), not
   `.whitespacesAndNewlines` (that set adds U+0085 and misses U+FEFF).
9. **Sorting is stable** in JS (ES2019+). Swift's `sort(by:)`/`sorted(by:)`
   is documented as stable too (the Swift 6.4.1 stdlib doc comment: "The
   sorting algorithm is guaranteed to be stable"), so a plain `sorted(by:)`
   with a STRICT `areInIncreasingOrder` (`<`, never `<=`; `>` for the
   descending loaders) reproduces JS order, ties included. (`TrackerSort.stableSorted`
   may still decorate with the index; it is harmless.) `localeCompare` on the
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
`{ session, capabilities }` as last confirmed. On iOS: tokens in the Keychain
(§3.4), the pointer and profile cache in `KeyValueStore`. Tokens are 64
lowercase hex chars (32 random bytes) and live 30 days from creation on the
server (fixed, not sliding; §2.4.12).

**`initialize()`** (launch; on iOS the same steps run inside
`completeSignIn`, §2.5 and §3.4):

1. No `backendUrl` → `authError = 'VITE_BACKEND_URL is not set.'`, return
   `{ authenticated: false, session: null }`.
2. Callback consumption. Web: `trip = readCallbackQuery(location.search)`
   and `ours = !!trip.signin && _claimSignIn(trip.signin)` (the nonce is
   spent by the claim). A failed sign-in's error is taken when the trip is
   this browser's, or carries no nonce at all (a redirect to the bare
   frontend URL: the backend's when it couldn't recover the app state, such
   as `?error=expired` for an unknown state, or an older backend's):
   `(trip.error || trip.description) && (ours
   || !trip.signin)` → `authError = trip.error || trip.description` and
   `authErrorDescription = trip.error && trip.description ? trip.description
   : null`. The backend now sends every error back to the trip's own return
   address with its nonce kept, `error` a code and `error_description` beside
   it (§2.4.2), so an error on a link carrying someone else's nonce is
   dropped unread like their session. The token is taken only when the trip
   is this browser's: `ours && trip.session && trip.did` →
   `_setToken(did, session)`, adopt as `sessionToken`/`userDid`. Anything
   else carrying `session`/`did` (someone's token in a shared link, a trip
   older than 15 minutes, a nonce already spent) is dropped unread and the
   saved session, if any, stands (step 3). When `trip.found`, the address
   becomes `pathname + trip.search + hash`: the four `CALLBACK_PARAMS` come
   off, and so does `error_description`; any other query param and the
   hash stay. iOS: the launch
   `initialize()` reads no URL at all; this step exists only in
   `completeSignIn(callbackURL:attempt:)`, with the attempt standing in for
   the nonce (§2.5 "Only the app's own sign-in completes one").
3. No token yet → restore the active DID's token (`ACTIVE_DID_KEY` →
   `SESSION_PREFIX + did`).
4. Still no token → `{ authenticated: false, session: null }` (authError kept).
5. Known offline (`navigator.onLine === false`; iOS: the path monitor says
   unsatisfied) → `_enterOffline()`.
6. `_checkSession()` throws (network/timeout 8 s) → `_enterOffline()`.
7. `isTransientStatus(res.status)` → `_enterOffline()`.
8. `!res.ok || !data.authenticated` → the session is over: `_clearToken(userDid)`,
   `sessionToken = null`, `session = null`, return `{ authenticated: false, session: null }`.
   (`userDid` is NOT cleared; the profile cache is NOT cleared; queued outbox
   ops stay keyed by DID.)
9. Else `_applySession(data)`; then `authError = null` and
   `authErrorDescription = null` (a stale `?error=` is dropped when signed in
   anyway); return `{ authenticated: true, session, offline: false }`.

**`_enterOffline()`**: profile from cache; `session = cached.session` only if
`cached.session.did === userDid`, else `{ did: userDid, sub: userDid }`;
`capabilities = normalizeCapabilities(cached?.capabilities)` (all false
without a copy); `offline = true`; `agent` built; returns
`{ authenticated: true, session, offline: true }`. `needsSignIn`/`signInReason`
are not touched.

**`_applySession(data)`**: `u = data.user || { did: userDid }`; `userDid = u.did`;
`capabilities = _capabilitiesFrom(data.capabilities, u.did)`: the answer
normalized; when it is known (no `scopeUnknown`) it is taken and noted as
confirmed for `u.did` (`_capsConfirmedFor`); when the backend couldn't read
the granted scope (`scopeUnknown: true`, §2.4.3) the capabilities this
process already confirmed for `u.did` stand (if they are known), else the
cached profile's copy for `u.did` when it is known, else that unknown answer
(which is never cached: `_writeProfile` keeps the copy's last known
capabilities instead);
`session = { did: u.did, sub: u.did, handle: u.handle, displayName: u.displayName, avatar: u.avatar }`
(the extra profile fields the endpoint returns are dropped); `offline = false`;
`needsSignIn = !!data.oauthSessionMissing`; `signInReason = oauthSessionMissing ? 'reauth' : null`
(set directly, NO emit); `_writeProfile(u.did)`; build the agent if absent.

**`revalidate()`** (after an offline launch, on reconnect, on foreground, the
shell's Retry): no token or no backend → resolve `getStatus()`. Single-flight:
concurrent callers get the same promise. Then:
- network error/timeout → no change, resolve status;
- transient status → no change;
- `res.ok && data.authenticated` → `_applySession`, then `_emit()`;
- anything else → `offline = false`, `needsSignIn = true`,
  `signInReason = SIGN_IN_CODES[data.code] || 'expired'`, `_emit()`.
It NEVER clears the token, the agent or the queue.

**`signIn(handle, { redirectPath })`** (web): redirect path must match
`/^\/(?!\/)/` (a same-origin path, not `//host`), else `window.location.pathname`;
`back = new URL(window.location.origin + path)` (concatenated, never
resolved, so a path is never read as another host); the four
`CALLBACK_PARAMS` are deleted from `back`; `back.searchParams.set('signin',
_startSignIn())`; navigate to
`${backendUrl}/oauth/login?handle=<h>&redirect_uri=<back>` (both set with
`searchParams.set`). Throws `'VITE_BACKEND_URL is not set.'` without a
backend. The nonce never reaches the authorization server: it rides inside
the backend's `appState` (§2.4.1) and comes back on the callback's
redirect, whose existing query is kept (§2.4.2). iOS: §2.5.

**`signOut()`**: if a token, `POST /oauth/logout` with Bearer (errors
swallowed); then `_clearToken(did)`, `_clearProfile(did)`, null token/did/
session/agent, `capabilities = normalizeCapabilities(null)`,
`_capsConfirmedFor = null`, `offline = false`, `needsSignIn = false`,
`signInReason = null`, `_emit()`. The full sign-out
sequence (store resets, the running clock guard, reminder removal) is the
store/screens spec's `AuthSession.logout()`; it calls this.

**`hadSession`** (`useAuth.js`): `localStorage['tracker-had-session'] === '1'`,
written `'1'` after an authenticated initialize and removed otherwise; a
paint hint only.

**Status emission rules**: `_setSignIn` emits only when `needsSignIn` or
`signInReason` actually changes. `_applySession` does not emit (initialize's
caller reads the result; revalidate emits after it). `signOut` always emits.

### 2.3 The error model

`_failure(res, data, fallback)`:

```js
let code = data?.code
if (res.status === 401 && !SIGN_IN_CODES[code] && data?.authenticated === false) code = 'FRONTEND_SESSION_INVALID'
if (res.status === 401 && SIGN_IN_CODES[code]) this._setSignIn(SIGN_IN_CODES[code])
const err = new Error(data?.error || fallback); err.code = code; err.status = res.status
if (!data || typeof data !== 'object' || (data.success === undefined && data.error === undefined && data.code === undefined)) err.bodyless = true
```

**The 401s that end a session, and the ones that don't.** Only a 401 that
names one of the two session codes (`FRONTEND_SESSION_INVALID` → `'expired'`,
`OAUTH_SESSION_MISSING` → `'reauth'`), or a 401 body with `authenticated:
false` and no code (`/spaces/read`'s and `/groups/host`'s check of an unknown
token), ends the session; the last is tagged `FRONTEND_SESSION_INVALID` here
so the outbox keeps the op. Every other 401 is about that one call and leaves
the session alone, because signing in again couldn't fix it: a header-less
401 (`Missing authorization`, which a client with a token never sees), a
writer's host refusing a space credential (that surfaces inside a read's
`failures`, never as a status), an upstream service refusing auth.

**A 503 `VALIDATION_TRANSIENT_ERROR` is never a sign-out.** Every endpoint
answers it when the session store couldn't be asked, or the OAuth session
couldn't be restored just now (§2.4.14), or a backend whose OAuth client
failed to initialize can't restore one: `/oauth/session` (the client launches
offline), `/oauth/proxy`, `/oauth/upload-blob`, `/spaces/read` and
`/groups/host` (the call fails for now and an outbox op stays queued). The
code is only read; `_failure` never raises `needsSignIn` on a 503, whatever
the body says.

**A bodyless failure** (`err.bodyless`): the platform in front of the backend
answered instead of the backend (no JSON, or JSON with none of `success`,
`error`, `code`), such as a response over the function's size limit.
`listSpaceRecords` reads a 413, or a bodyless 500 to 504 with no code, as a
page too large and asks for it again at half the size (§2.8.2).

**Refusals throw.** `/spaces/read` and `/groups/host` answer a definite "no"
with HTTP 200 and `{ success: true, data: { refused: <code> } }`. The client
turns it into an Error, so no caller can read a refusal as an empty answer:

| From | `message` | `code` | `refused` | `status` |
|---|---|---|---|---|
| `readSpace`, `data.refused` | `'Space read refused'` | `'SpaceRefused'` | the code (§2.4.7) | `200` |
| `readSpace`, `data` without a `records` array | `'Space read gave no records'` | `'SpaceReadMalformed'` | `null` | `200` |
| `groupHost`, `data.refused` | `'Group host refused'` | `'GroupRefused'` | the code (§2.4.13) | `200` |

**Timeouts.** Every call through the backend runs inside one deadline that
covers the headers and the body (`fetchJson`): the proxy 30 s, a space read
and a group host call 45 s, an upload 120 s, `clearRecords` 120 s
(`proxyCall`'s `timeoutMs`), the session check 8 s (that one is an abort and
`initialize`'s offline path, below). Past it the call throws `code:
'TIMEOUT'`, `name: 'TimeoutError'`, message `'The server didn’t answer in
time.'` and **no `status`**, which every caller takes for a network failure:
the store's drain keeps the write queued and tries again.

Fallback messages: proxy `Proxy call failed (${status})`, space read
`Space read failed (${status})`, group host `Group host call failed
(${status})`, upload `'uploadBlob failed'`. A body that isn't JSON reads as
`{}` (status still set, `bodyless` true). A thrown fetch propagates as is (no
`status`). `proxyCall`, `readSpace` and `groupHost` without a token throw
`new Error('Not authenticated')` (no status, no code). `uploadBlob` does not
check: without a token it sends `Bearer null` and gets the endpoint's
code-less 401. Swift: throw `XRPCError.notAuthenticated` before sending (same
outcome for every caller: uploads are not outbox ops).

`proxyCall`, `readSpace` and `groupHost` also treat `res.ok` with
`data.success === false` as a failure. On success each calls `_noteSuccess()`
(`uploadBlob` doesn't) and resolves `data.data` (`groupHost`: `data.data ||
{}`).

**What the store depends on** (`trackerStore.js#retryable`, spec 02): an op
stays queued when offline, when `code ∈ {FRONTEND_SESSION_INVALID,
OAUTH_SESSION_MISSING, VALIDATION_TRANSIENT_ERROR}`, when `status == null`
(a timeout included), or when `status >= 500 || 408 || 429`; any other error
drops the op, except a space op the store holds: `code ∈ {ScopeMissingError,
InsufficientScope, MethodNotImplemented, XRPCNotSupported, NotImplemented}`,
status 501, or a 403 whose message matches `/missing required scope/i`
(`trackerStore.js#holdsSpaceOp`, spec 02). The proxy answers every space
NSID with `501 MethodNotImplemented` while the server has spaces off
(§2.4.5), so a queued private write is held there too, not dropped. So the
Swift error MUST carry the backend `code` verbatim, the HTTP status and the
message, and transport failures and timeouts MUST have `status == nil`.

**Record-not-found** (`trackerService#isRecordNotFound`, and the store's copy):
`e.code === 'RecordNotFound' || e.status === 404 || /could not locate record/i.test(e.message)`.
A PDS answers a missing record with HTTP 400 `{ error: 'RecordNotFound', message: 'Could not locate record: at://…' }`;
the proxy forwards status 400 and `code: 'RecordNotFound'`. Public PDS reads
(`getRecordFromPds`) see the raw 400.

### 2.4 The backend HTTP contract

JSON responses carry `success` (except the Stripe POSTs' `{ error }` bodies
and the metadata/JWKS documents). `vercel.json` adds
`Access-Control-Allow-Origin: *` to every route (`/api/*`, `/oauth/*`,
`/moderation/*`, `/spaces/*`, `/groups/*`, `/push/*`) and most handlers also
set it and answer `OPTIONS` with 200 (`/push/send` and `/api/stripe/webhooks`
answer `OPTIONS` with 405). CORS is irrelevant to a native client.
`vercel.json` gives `api/oauth/proxy.js` `maxDuration: 60` s and every other
function 30 s. Every endpoint that needs the user's OAuth session restores it
the same way (§2.4.14).

#### 2.4.1 `GET /oauth/login`

`loginPlan(query, …)` (pure, exported) reads only these params; anything else
is ignored (nothing is passed through to the authorization server any more):

- `handle` (required; trimmed; a handle, a DID, or a PDS/entryway URL for
  Create an account; at most 512 characters) →
  `400 { success:false, error:'Handle is required for OAuth flow' }` when
  empty or longer;
- `redirect_uri`, else `redirect_url` (optional): when given and not a string
  or `!config.isAllowedFrontend(redirect)` →
  `400 { success:false, error:'Invalid redirect_uri. Must be an allowed frontend URL.' }`;
- `prompt`: kept only when one of `login`, `none`, `consent`,
  `select_account`, `create`;
- `spaces`: `'off'` asks for the base scope (it only narrows); any other value
  or none asks for the space grants while the server has spaces on;
- `fallback`: `'scope'` (with `spaces=off`, sent by the callback's retry)
  marks the coming session as one whose authorization server refused the
  space grants (`spacesRefused`, §2.4.3).

The app state the library keeps server side under its own random `state`
key (only that key appears in the URL): `JSON.stringify({ handle,
redirect_uri: redirect || config.frontendUrl, spaces: 'on' | 'off',
fallback?: true, timestamp })`. The callback reads it back on success and on
an error alike (§2.4.2).

The scope requested is `config.buildOAuthScope(…)` (§2.4.11): the base
`atproto transition:generic`, plus the `space:` grants when the server has
spaces on and the plan's `spaces` is `'on'`. When PAR refuses that scope
(`invalid_scope`, `isScopeRefusal`), login asks once more with the base scope
and `{ spaces: 'off', fallback: true }` in its state.

- `Accept` contains `application/json` →
  `200 { success:true, authUrl, handle, message:'Visit the authUrl to complete authentication' }`;
  otherwise `302 Location: authUrl`.
- failure (handle resolution, AS metadata, authorize error) with `Accept:
  application/json` → `500 { success:false, error }`, the message prefixed
  `Failed to initiate OAuth flow: ` by `generateLoginUrl` (the text after
  the prefix is the library's or the backend resolver's message, e.g. its
  DoH + `public.api.bsky.app` fallback throws `Failed to resolve identity: <handle>`;
  show it as is, never parse it). When the OAuth client itself failed to
  initialize (bad client metadata or keys) the init error's message is sent
  UNprefixed (`ensureInitialized` throws before the try). Without that
  `Accept` (a browser, or the auth sheet following the callback's retry), the
  failure is `302 withError(state.redirect_uri, 'server_error', message)`:
  the return address with `error=server_error` and `error_description` = the
  message cut to 300 characters, both set with `searchParams.set`.

#### 2.4.2 `GET /oauth/callback` (the AS redirects the browser here)

Params from the AS: `code`, `state`, `iss` on success; `error`,
`error_description`, `state` on denial.

The handler runs `oauthClient.handleCallback(params)` on success and on an
`error` param alike: the library reads (and spends) its state row and, on
failure, throws an `OAuthCallbackError` whose `state` is the app state
login wrote (the wrapper keeps it as `error.state`, and a failed token
exchange's own code and description as `oauthError` and
`oauthErrorDescription`). Nothing parses the URL's `state`.

- success: `appState` parsed; redirect = `appState.redirect_uri` when
  `isAllowedFrontend`, else `frontendUrl`; `sessionToken =
  frontendSessionStore.create(did)` (30 days); the outcome is recorded for
  replay (`done:<stateKey>`, TTL `OAUTH_CALLBACK_REPLAY_TTL_MS` default
  5 min, with a SHA-256 user-agent fingerprint); with spaces on, the
  account's "spaces refused" flag is set when `appState.fallback === true`
  (kept 400 days) and cleared when `appState.spaces === 'on'`; then `302
  <redirect with searchParams.set('session', token) and searchParams.set('did',
  did)>` (existing query params on the redirect are kept, so the web's
  `?signin=<nonce>` comes back first: `…?signin=<nonce>&session=<token>&did=<did>`).
- one request redeems a code: before redeeming, a request whose state row
  exists writes a `pending:<stateKey>` claim (insert if absent, 5 min). A
  second request for the same state that loses the claim waits for the
  first one's recorded outcome (`callbackReplayStore.recall`, polling every
  500 ms for up to `OAUTH_CALLBACK_REPLAY_WAIT_MS`, default 8 s, same UA
  fingerprint) and replays it; with no outcome and the state row still
  there it redeems the code itself; with neither it redirects as an
  `expired` error to `frontendUrl`.
- any thrown error, with no `error` param, when the state was spent
  (`Unknown authorization session` or `invalid_grant`): the recorded outcome
  is recalled (waited for only while the `pending:` claim says one was in
  flight) and replayed: the same `302 …?session=&did=` to `done.redirect`
  when allowed, else `frontendUrl`. A request carrying `error` never waits
  for a replay.
- otherwise `callbackFailureRedirect({ errorCode, errorDescription,
  appState: parseAppState(error.state), frontendUrl, loginUrl,
  isAllowedFrontend })` (pure, exported) decides. `errorCode`: the `error`
  param, else `'expired'` for an unknown state, else the exchange's
  `oauthError`, else `'server_error'`; any code not matching
  `/^[a-z0-9_]{1,64}$/` becomes `'server_error'`. `errorDescription`: the
  `error_description` param (or the exchange's), control characters made
  spaces, trimmed, at most 300 characters; none for an unknown state.
  - The space grants were refused and the sign-in had asked for them
    (`appState.spaces === 'on'` and a handle): the code is `invalid_scope`,
    or `invalid_scope`/`invalid_request` with a description matching
    `/space declaration|lexicon/i` (a declaration the authorization server
    couldn't look up). → `302 /oauth/login?handle=…&redirect_uri=<the return
    address>&spaces=off`, plus `&fallback=scope` only for a refusal of the
    grants themselves (a failed lookup is a passing condition and records
    nothing, so that session reads as not granted). A `spaces: 'off'` trip
    is never retried, so this cannot loop.
  - Everything else → `302` to the return address (`appState.redirect_uri`
    when `isAllowedFrontend`, else `frontendUrl`) with `searchParams.set('error',
    code)` and `error_description` set when there is one (else removed). So
    a web sign-in error now comes back to the page it started from with its
    `?signin=` nonce kept (§2.2 step 2), not to the bare origin.

Computed with the exported function (node 22, `frontendUrl
https://app.example`):

| Inputs | `location` |
|---|---|
| `access_denied`, `Denied`, return `https://app.example/profile?signin=abc` | `https://app.example/profile?signin=abc&error=access_denied&error_description=Denied` |
| `expired`, no app state | `https://app.example/?error=expired` |
| `invalid_scope`, `Scope not allowed`, spaces on | `https://bff.example/oauth/login?handle=x.test&redirect_uri=https%3A%2F%2Fapp.example%2F%3Fsignin%3Dabc&spaces=off&fallback=scope` |
| `invalid_scope`, `Unable to retrieve space declarations`, spaces on | the same without `&fallback=scope` |
| `invalid_scope`, spaces off | `https://app.example/?signin=abc&error=invalid_scope&error_description=x` |
| `Bad Code!`, `line1\nline2`, return on another origin | `https://app.example/?error=server_error&error_description=line1+line2` |

#### 2.4.3 `GET /oauth/session`

Header `Authorization: Bearer <token>`. Only GET (else `405 { success:false, error:'Method not allowed' }`).

| Status | Body |
|---|---|
| 401 | `{ success:false, error:'Missing or invalid authorization header', authenticated:false }` (no code) |
| 503 | `{ success:false, error:'Session validation temporarily unavailable, please retry', authenticated:false, code:'VALIDATION_TRANSIENT_ERROR' }` (the session store couldn't be asked) |
| 401 | `{ success:false, error:'Invalid or expired session', authenticated:false, code:'FRONTEND_SESSION_INVALID' }` |
| 503 | `{ success:false, authenticated:false, error:'Your session could not be checked just now. Try again.', code:'VALIDATION_TRANSIENT_ERROR' }` (a restore threw; §2.4.14) |
| 200 | `{ success:true, authenticated:true, oauthSessionMissing: bool, capabilities, user: { did, handle?, displayName?, avatar?, description?, followersCount?, followsCount?, postsCount?, banner? } }` |
| 500 | `{ success:false, error, authenticated:false }` |

`oauthSessionMissing: true` (with 200) means the token is good but every
restore try found no PDS grant (§2.4.14): the client sets `needsSignIn` with
`'reauth'`. The profile comes from `agent.getProfile` (retried once after
1.2 s on an "Invalid token" race); missing profile → `user` is `{ did }`
only. The fixed waits alone add up to 4.5 s in the worst case (token
validation 300 + 600 ms, restore 800 + 1600 ms, profile retry 1200 ms) before
any I/O, and each restore can also wait up to 6 s on the cross-instance
refresh lock (§2.4.12), so a slow answer CAN exceed the client's 8 s timeout;
the client then launches offline and `revalidate()` asks again (harmless, by
design).

`capabilities` (`buildCapabilities`, pure, exported) says what this deployment
and this session's GRANTED scope (the stored token set, read without a
refresh) can do with spaces:

| Field | Meaning |
|---|---|
| `spaces` | the granted scope holds a `space:` grant (and the server has spaces on) |
| `spaceTypes` | `{ personal, group, hostedGroup }`: what the grant covers per type (`lib/spaces.js#spaceCoverage`: personal = make, read and write your own; group = make and manage your own groups, read and write anyone's; hostedGroup = read and write any group's `self` space; a `space:*` grant covers all three) |
| `spacesEnv` | `ENABLE_SPACES` is on |
| `spacesRefused` | spaces on, no space grant, and this account's sign-in came from the fallback after its authorization server refused the grants (§2.4.2) |
| `groups` | `spaceTypes.hostedGroup` and `GROUP_HOSTS` names a host |
| `spacesWildcard` | the grant is the wide `space:*` form (`SPACE_SCOPES=wildcard`) |
| `groupHosts` | the configured hosts' names (`opensocial.fyi`), for the words that say which host a lookup asks |
| `scopeUnknown` | present, `true`, only when spaces are on and the granted scope couldn't be read (no OAuth session restored, or its token set unreadable): then `spaces`, each `spaceTypes` entry, `groups` and `spacesWildcard` are `null`, not false, and `spacesRefused` is false (not looked up) |

So a session whose grant was not restored (`oauthSessionMissing: true`)
always carries `scopeUnknown`. With spaces off on the server the answer is a
known no (`spaces: false`, `spacesEnv: false`, everything false, `groupHosts:
[]`), never unknown. The client reads it through `normalizeCapabilities`
(§1.1) and never takes `scopeUnknown` for "no space grant" (§2.2,
§2.8.2).

#### 2.4.4 `POST /oauth/logout`

Header Bearer (optional). Always `200`:
`{ success:true, message:'No session to logout' }` without a header;
`{ success:true, message:'Logged out successfully' }`; or on an internal
error `{ success:true, message:'Logged out (with errors)', error }`.
Effects for a valid token: drop the space credentials (and their keys) and
the group host answers this backend instance holds for the DID (another
instance's copies end on their own, a credential within ten minutes); revoke
the OAuth tokens with the PDS
(`session.signOut()`, falling back to `client.revoke`), force-delete the
OAuth session row, **delete every frontend session of the DID** (every
device and the web app are signed out), delete every push subscription of
the DID. An invalid token: that single token row is deleted. Non-POST → 405.

#### 2.4.5 `GET|POST /oauth/proxy`

Headers: `Authorization: Bearer <token>`, `X-XRPC-Method: <nsid>` (a
`?method=` query param still works when the header is absent, and is then
not forwarded as a param; always send the header), optional `X-Atproto-Proxy:
<did>#<serviceId>` (honoured only for `app.bsky.actor.getProfile`, and only in
the `did:<method>:<id>#<service>` shape). GET carries the XRPC params in the
query string; POST carries the JSON input as the body (`Content-Type:
application/json`).

**Only the app's own methods pass** (`checkProxyCall`, pure, exported; the
Agent's properties are never walked by the header's segments):

- the NSID must match `/^[a-zA-Z][a-zA-Z0-9-]*(\.[a-zA-Z0-9][a-zA-Z0-9-]*)+$/`
  and be at most 317 characters → else `400 InvalidRequest 'X-XRPC-Method
  must be an NSID'`; GET or POST only → else `405 MethodNotAllowed`.
- Agent methods (each a generated `@atproto/api` method called by name):
  `com.atproto.repo.{createRecord,putRecord,deleteRecord}` (POST, a JSON
  object body required, else `400 InvalidRequest 'A JSON body is
  required'`), `com.atproto.repo.{getRecord,listRecords,describeRepo}` and
  `app.bsky.actor.getProfile` (GET). The wrong verb → `405 MethodNotAllowed
  '<nsid> is a GET'`.
- Space methods (any NSID under `com.atproto.{space,memberspace,managedspace,
  personalspace,simplespace}.`): with spaces off on the server, every one →
  `501 MethodNotImplemented 'Spaces are off on this server'` (answered like a
  host without spaces, so a queued private write is held rather than
  dropped, §2.3). Otherwise `lib/spaces.js#checkSpaceCall` allows exactly:

  | NSID | Verb | The rule (`args` = the query for GET, the body for POST) |
  |---|---|---|
  | `com.atproto.space.{createRecord,putRecord}` | POST | `space` one of the app's three types (a bare space URI; personal and hostedGroup only at skey `self`); `repo` = you; `collection` declared by that type; a `record` object |
  | `com.atproto.space.deleteRecord` | POST | as above, no `record` |
  | `com.atproto.space.{getRecord,listRecords}` | GET | `space` as above; `collection`, when sent, readable for that type (its declared ones, plus `com.atproto.memberspace.member` in an app-made group) |
  | `com.atproto.space.clearRecords` | POST | `space` as above; `repo` = you |
  | `com.atproto.space.listSpaces` | GET | `spaceType` one of the three (an unfiltered call is refused); `did`, when sent, a DID |
  | `com.atproto.space.createSpace` | POST | `spaceType` personal or group (a group host makes the hostedGroup one); personal at `skey: 'self'`; `skey`, when sent, a record key; `policy`: personal `{ $type: 'com.atproto.personalspace.policy' }`, group `{ $type: 'com.atproto.memberspace.policy', … }` never with `publicRead` or `publicWrite` true |
  | `com.atproto.space.updateSpace` | POST | `space` as above; the same policy rule |
  | `com.atproto.space.{deleteSpace,getSpace}` | POST, GET | `space` as above, never a hostedGroup one |
  | `com.atproto.memberspace.{putMember,removeMember}` | POST | `space` an app-made group; `did` a DID; `putMember` never for yourself |
  | `com.atproto.memberspace.listMembers` | GET | `space` an app-made group |

  Anything else → `400 MethodNotSupported '<nsid> is not offered through this
  proxy'`, among them every method that mints a token for another service
  (`com.atproto.server.getServiceAuth`, `com.atproto.space.getDelegationToken`,
  `getSpaceCredential`), the migration and notify methods, `applyWrites`, and
  every `com.atproto.simplespace.*`. A refused rule → `400 InvalidRequest`
  with a fixed English message (`'repo must be your own'`, `'that collection
  is not declared by this space type'`, `'spaceType must be one of the app's
  space types'`, `'a group host makes that space'`, `'a group is never open to
  everyone'`, `'only a group has a member list'`, `'the owner is always in
  their group'`, …), never shown to a person.

Query coercion on the server (strings in, typed out):
- booleans `reverse, validate, includeTakedowns, includeItemCount, includePins, excludeValues` → `=== 'true'`;
- numbers `limit, depth, parentHeight` → `Number()`;
- arrays `feeds, uris, actors, dids, handles, members, labelers` → split on `,`, trimmed, empties dropped.

Steps and answers:

| Condition | Status | Body |
|---|---|---|
| no/invalid Authorization header | 401 | `{ success:false, error:'Missing or invalid authorization header' }` (no code) |
| session store transient failure | 503 | `{ success:false, error:'Session validation temporarily unavailable, please retry', code:'VALIDATION_TRANSIENT_ERROR' }` |
| token unknown/expired | 401 | `{ success:false, error:'Invalid or expired session', code:'FRONTEND_SESSION_INVALID' }` |
| no method | 400 | `{ success:false, error:'Missing X-XRPC-Method header or method query parameter' }` |
| `checkProxyCall` refuses | 400 / 405 / 501 | `{ success:false, error, code }` (above) |
| OAuth session not restorable (§2.4.14) | 401 | `{ success:false, error:'OAuth session missing. Automatic re-authentication required.', code:'OAUTH_SESSION_MISSING' }` |
| a restore threw, or no time left before `ANSWER_BY_MS` for a restore wait, a space call or the token retry | 503 | `{ success:false, error:'Your session could not be checked just now. Try again.', code:'VALIDATION_TRANSIENT_ERROR' }` |
| upstream "Invalid token" twice (1.2 s wait and a fresh restore between) | 401 | `{ success:false, error:'OAuth session expired. Automatic re-authentication required.', code:'OAUTH_SESSION_MISSING' }` |
| a space call to your PDS ran out of time | 504 | `{ success:false, error:'<nsid>: no answer in time', code:'UpstreamTimeout' }` |
| upstream XRPC error | upstream status, or 500 | `{ success:false, error: message, code: <upstream error name, e.g. RecordNotFound, InvalidRequest, InvalidSwap, SpaceAlreadyExists, SpaceNotFound, SpaceDeleted, NotSpaceOwner, ScopeMissingError, MethodNotImplemented> }` |
| success | 200 | `{ success:true, data: <the XRPC output> }` |

Space calls bypass the Agent and go out raw through the OAuth session's fetch
handler to your own PDS (`rawXrpc`; GET array values become repeated params).
Each is given up on after 20 s, `clearRecords` after 55 s, and never later
than `ANSWER_BY_MS = 58 s` after the request came in; one left under
`MIN_CALL_MS = 1 s` isn't made (503 above). After an "Invalid token" the
proxy waits `TOKEN_RETRY_WAIT_MS = 1.2 s` and restores afresh only while
3.2 s remain before the 58 s (`RESTORE_MIN_LEFT_MS` 2 s on top), else the
503. Agent calls and the restore tries have no timeout of their own and run
up to the function's 60 s; the client gives up on any call at 30 s (§2.3). A
GET with a custom, non-Bluesky `X-Atproto-Proxy` that fails with a 5xx or a
network error is retried once against `did:web:api.bsky.app#bsky_appview`.
Writes are never retried by the proxy except on the "Invalid token" race.

Outputs the app reads (`data`; the alpha's lexicons):
- `putRecord` / `createRecord` → `{ uri, cid, commit?, validationStatus? }`
- `deleteRecord` → `{ commit? }` (may be `{}`)
- `getRecord` → `{ uri, cid?, value }`
- `listRecords` → `{ records: [{ uri, cid, value }], cursor? }`
- `describeRepo` → `{ handle, did, didDoc, collections: [nsid], handleIsCorrect }`
- `com.atproto.space.listRecords` → `{ records: [{ collection?, rkey, cid, value }], cursor? }` (the alpha's PDS sends a cursor only with a full page)
- `com.atproto.space.listSpaces` → `{ spaces: [{ uri }], cursor? }` (`limit` 1 to 100)
- `com.atproto.space.createSpace` → `{ uri }` (`SpaceAlreadyExists` when it exists); `getSpace` → `{ uri, policy }` (the owner only); `clearRecords` → `{}`
- `com.atproto.memberspace.listMembers` → `{ members: [{ did, read, write }], cursor? }` (the owner only)
- `app.bsky.actor.getProfile` → the profile view.

#### 2.4.6 `POST /oauth/upload-blob`

Header Bearer. Body JSON `{ blob: <standard base64 with padding>, encoding: <mime> }`
(the client sends `opts.encoding || 'application/octet-stream'`). Vercel's
request-body limit (4.5 MB) caps the raw blob at ~3.3 MB; the app sends at
most 976 KB (post thumbs) / 950 KB (entry images). Session failures answer in
the proxy's shapes and codes (since this branch: no more code-less 401 or
`SESSION_EXPIRED`).

| Condition | Status | Body |
|---|---|---|
| non-POST | 405 | `{ success:false, error:'Method not allowed' }` |
| no header | 401 | `{ success:false, error:'Missing or invalid authorization header' }` |
| session store transient failure | 503 | `{ success:false, error:'Session validation temporarily unavailable, please retry', code:'VALIDATION_TRANSIENT_ERROR' }` |
| invalid token | 401 | `{ success:false, error:'Invalid or expired session', code:'FRONTEND_SESSION_INVALID' }` |
| missing blob / encoding | 400 | `'Missing blob data'` / `'Missing encoding/content-type'` |
| a restore threw, or no time left (restores answer within 25 s, §2.4.14) | 503 | `{ success:false, error:'Your session could not be checked just now. Try again.', code:'VALIDATION_TRANSIENT_ERROR' }` |
| OAuth session not restorable | 401 | `{ success:false, error:'OAuth session not found or expired. Please re-authenticate.', code:'OAUTH_SESSION_MISSING' }` |
| the PDS rejects the token twice (a 401 with `InvalidToken`, `ExpiredToken`, `invalid_token` or "invalid token"; 1.2 s and a fresh restore between) | 401 | `{ success:false, error:'OAuth session expired. Automatic re-authentication required.', code:'OAUTH_SESSION_MISSING' }` |
| other upload error | the PDS's HTTP status (100 to 599), else 500 | `{ success:false, error, code: <the PDS's XRPC error, e.g. BlobTooLarge, InvalidMimeType> }` |
| success | 200 | `{ success:true, data: { blob: { $type:'blob', ref: { $link: <cid> }, mimeType, size } } }` |

The server retries the PDS upload up to 3 times on no status, `>= 500`, 408
or 429 (waits 1 s, 2 s); the token retry doesn't spend one of them. Blob
uploads are content-addressed, so a client retry is safe.

#### 2.4.7 `POST /spaces/read`

Reading another member's repo in a space needs a space credential, which the
space's authority mints in exchange for a delegation token from your own PDS,
bound to a P-256 key the backend holds and signs every request with (RFC
9421). The key, the credential and the token never leave the backend
(`lib/spaces.js`), so a native client reads other members through this
endpoint exactly as the web does. Your OWN repo in a space is read through the
proxy (§2.4.5, `com.atproto.space.listRecords`), never here.

Header Bearer. Body JSON, one of two forms:

- a space across its writers: `{ space, collections: [nsid] | collection: nsid, dids?: [did] }`;
- one record: `{ space, record: { did, collection, rkey }, collections?: [collection], dids?: [did] }`.

`validateReadRequest` (pure, exported): `space` trimmed, a bare space URI of
one of the app's three types (`at://{did}/space/{type}/{skey}`; the personal
and hostedGroup types only at skey `self`; a record URI is refused);
collections de-duplicated, at least one, each readable for that type (its
declared collections, plus `com.atproto.memberspace.member` in an app-made
group only); `record` a DID, a collection the type declares and a record key,
`collections` (when sent) only its collection, its `did` one of `dids` (when
sent); `dids` an array of at most 500 DIDs (`MAX_DIDS`; the client's
`SPACE_READ_MAX_DIDS`), de-duplicated. `dids` narrows the writers read; it
never widens them.

| Condition | Status | Body |
|---|---|---|
| non-POST | 405 | `{ success:false, error:'Method not allowed' }` |
| no header | 401 | `{ success:false, error:'Missing authorization' }` (no code: no sign-in) |
| session store transient failure | 503 | `{ success:false, authenticated:false, code:'VALIDATION_TRANSIENT_ERROR' }` (never a sign-out) |
| invalid token | 401 | `{ success:false, authenticated:false }` (the client tags it `FRONTEND_SESSION_INVALID`) |
| spaces off on the server | 404 | `{ success:false, code:'not_configured', error:'Spaces are off on this server' }` |
| more than 120 reads a minute for this account | 429 | `{ success:false, code:'rate_limited', error:'Too many reads. Try again in a minute.' }` |
| a request `validateReadRequest` refuses | 400 | `{ success:false, code:'bad-request', error }` (e.g. `'space must be a space of one of the app's types'`, `'At least one collection is required'`, `'A collection is not one this space type declares'`, `'dids must be at most 500 DIDs'`, `'record must be { did, collection, rkey }'`, `'The record's did must be one of dids'`, `'With a record, collections names only its collection'`) |
| no OAuth session after every restore try | 401 | `{ success:false, error:'OAuth session missing. Automatic re-authentication required.', code:'OAUTH_SESSION_MISSING' }` |
| a restore threw, or a token rotated under the read with under 10 s left to read again | 503 | `{ success:false, error:'Your session could not be checked just now. Try again.', code:'VALIDATION_TRANSIENT_ERROR' }` |
| a host failed | 502 | `{ success:false, code }`, `code` ∈ `host-unreachable` (a timeout, a network failure, the call budget), `host-unresolved` (a DID that didn't lead to a usable host, a host the outbound rules refuse), `host-error`, `bad-response` (an answer that isn't what was asked, or too large), `roster-unavailable` (a hosted group's roster couldn't be read), `pds-error` (your own PDS answered an error), or a group host's own code from the roster read (`host-auth`, `host-misconfigured`, `service-auth`, §2.4.13) |
| the group host refused service auth on scope | 403 | `{ success:false, code:'scope' }` |
| anything else | 500 | `{ success:false, code:'internal' }` |
| a refusal | **200** | `{ success:true, data: { space, refused } }` |
| an answer | 200 | `{ success:true, data: { space, records, writers, partial, truncated, writersTruncated, failures } }` |

A code, never a remote host's message. `refused` is one of
`lib/spaces.js#REFUSAL_CODES` (the client mirrors them as
`constants/spaces.js#REFUSAL_CODES`):

| `refused` | Means | From |
|---|---|---|
| `unsupported` | your PDS (or the authority's) doesn't serve spaces | `getDelegationToken` 404/501/`MethodNotImplemented`, `getSpaceCredential` 404/501 |
| `scope` | the session's grant doesn't cover the space: sign in again | `getDelegationToken` 403 `ScopeMissingError`/`InsufficientScope` |
| `not-member` | the authority won't issue you a credential (the alpha says `SpaceNotFound` to a refused reader, so it doesn't say whether the space exists) | `SpaceNotFound`, older hosts' `UserNotAuthorized`/`NotAuthorized`; a hosted group whose host doesn't list you as a member |
| `deleted` | the space was deleted | `SpaceDeleted` |
| `app-refused` | the space admits only certain apps | `AppNotAuthorized`, `InvalidClientAttestation` |
| `version` | the hosts disagree on the alpha's shape | `InvalidDelegationToken` twice (a fresh token is minted once first), or the authority still answering 401 to a freshly minted credential |
| `deactivated` | an Open Social group that is switched off | the host's `getGroup` |
| `unknown-host` | a hosted group's authority isn't a group on a configured host (or no host is configured) | `GROUP_HOSTS` |

Of these, `not-member`, `deleted` and `deactivated` mean the group is gone
for you (`GONE_REFUSALS`); the client's closed set (`CLOSED_SPACE_CODES`, a
write there reaches nobody) adds `unknown-host`, `app-refused`, `version` and
its own `closed-to-members` (a host that lists you but refused the read);
`scope` and `unsupported` are about this sign-in or your host, not the group.
A refusal other than `scope` or `unsupported` evicts that cached credential.

The answer:

| Field | Meaning |
|---|---|
| `records` | `[{ uri, did, collection, rkey, cid, value }]`, `uri` = `${space}/${did}/${collection}/${rkey}`, in writer DID order; within a writer, a record from each asked-for collection in turn (so a heavy writer's entries never crowd out their tracker or participant record), each collection's in page order. A writer named in `failures` may still have records here (what was read before it stopped). Never rely on the order; key by `uri` |
| `writers` | the writer set: the DIDs the authority's `listRepos` names (after a hosted group's roster filter), in its order; `dids` doesn't narrow this list. Readers who never wrote are never in it |
| `partial` | some writer's records are missing or incomplete, or a cap was hit: say so, never present the list as the whole group |
| `truncated` | a cap was hit (writers, records, bytes, pages or the call budget): a failure coded `truncated` or `budget`, or `writersTruncated` |
| `writersTruncated` | the authority listed more writers than are read (they can't be named) |
| `failures` | `[{ did, code, collections }]`, one per writer whose records are missing or incomplete; `collections` the asked-for ones not read to the end (all of them when the repo was listed unfiltered) |

Failure `code`s (`lib/spaces.js#READ_FAILURE_CODES`): `unresolved` (the DID
didn't lead to a usable PDS), `timeout` (its PDS didn't answer in time, or the
read's deadline came first, begun or not), `unreachable` (a network failure
or a 5xx), `refused` (its PDS answered 401 or 403 to the credential: that
writer's host, not the space; the cached credential is kept), `error`
(another 4xx, or something unexpected), `bad-response`, `too-large` (one
record over the per-request byte cap), `truncated` (read in part: its share,
or the page cap, ran out) and `budget` (not read at all: the call budget had
no room for it). A failure is always a partial read, never a refusal of the
space; a code this build doesn't know is treated the same (§2.8.2).

How the backend reads (so the port knows what "partial" can mean; nothing
here is the client's to do):

- The writer set: `com.atproto.space.listRepos` on the authority's PDS (its
  DID document's `#atproto_pds`), 1000 a page, at most 5 pages (`MAX_WRITERS`
  1000; more sets `writersTruncated`). In an app-made group the authority is
  read too even when it wrote nothing else (its repo holds the published
  members). For a hosted group the backend first reads the roster from the
  group host (`getGroup`, §2.4.13, before any token goes out) and drops
  writers not on it (the host keeps people who left in the writer set); a
  roster that can't be read fails the request (502 `roster-unavailable`),
  never "everyone"; a host that says you're not a member answers `refused:
  'not-member'`, a switched-off group `deactivated`.
- Each writer on its own PDS, in DID order, 8 at a time: up to 3 asked-for
  collections are listed one by one (`collection=`), more as one unfiltered
  listing filtered in the backend; `listRecords` 1000 a page (a page over the
  byte cap is asked again at half the size, down to 1), at most 10 pages per
  writer and collection. `RepoNotFound` or `[]` is no records, not a failure.
- One read has 200 outbound calls (`OUTBOUND_BUDGET`), 20,000 records and
  ~3.5 MB of records, shared out equally between the writers (then up to 3
  rounds hand what the others left to those cut short), so a slow or a heavy
  writer never crowds out the rest, and the same space reads the same way each
  time. Every request has a 10 s timeout and a 5 MB byte cap, `https:` only on
  the default port to a public name (no IP literals, no local or private
  addresses, no redirects; `SPACES_ALLOW_INSECURE_HOSTS=true` lifts that
  outside production only).
- The whole request has `READ_DEADLINE_MS = 20 s` from its start (under the
  function's 30 s): writers not read by then are named `timeout` and what was
  read comes back, partial. The client waits up to 45 s (§2.3).
- The credential is cached per (you, space) until a minute before it expires
  (600 s by default) and reused across reads. Only the authority's 401
  (`listRepos`) mints it again, once per read; a 401 or 403 that stays evicts
  it. Sign-out evicts all of yours (§2.4.4).
- A token that rotated under the read (a concurrent refresh) is read again
  with a fresh restore when at least 10 s (`MIN_SECOND_RUN_MS`) remain, else
  503.

The one-record form runs after the same credential, writer-set and roster
checks, then asks that writer's PDS for the record alone
(`com.atproto.space.getRecord` with the credential and the alpha's
`Atproto-Space-Want-Mac` header). The answer has the usual shape: `records`
holds that record, or nothing when it isn't there (the DID isn't in the
writer set or isn't the app-made group's owner, or the host says
`RecordNotFound`/`RepoNotFound`), with a failure for that writer when it
couldn't be read (a writer list cut short before reaching that DID names it
`truncated`). `partial` and `truncated` then speak of that record only, and
`writersTruncated` of the listing. (An account the alpha's KEM-key backfill
hasn't reached can't serve a credentialed `getRecord`; that read names the
writer `unreachable`, while list reads of the same writer still work.)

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

- `POST /api/stripe/create-checkout-session` and `POST
  /api/stripe/create-portal-session` (rewritten on this branch; iOS calls
  neither, C-93, and 24 owns supporters there). The account is the session's:
  the frontend session token as a form field `session_token` (a form POST
  can't set a header) or `Authorization: Bearer`; never a DID the client
  sends (checkout's body is `{ plan: 'monthly'|'yearly', session_token,
  user_handle }`, the handle only shown). One account, one paying
  subscription: checkout refuses an account whose row tracks a subscription
  Stripe says still pays, reuses the customer Stripe has, and records each
  Checkout Session (`stripe_checkout_session`, sql/025) so the next one
  settles it first. Every answer to a FORM caller is a `303`: to Stripe, or
  back to `${FRONTEND_URL}/settings` with `support=error&reason=<unavailable|
  signed_out|not_found|failed>` (plus `from=checkout|manage` and `plan`) or
  `support=already`; a BEARER caller gets JSON instead (`{ success: false,
  error, code: <reason> }`, `409 { code: 'already_supporter' }`, `503
  unavailable` with `'Stripe did not answer in time. Try again.'`). Either
  answers within 25 s; Stripe calls give up after 8 s without a byte and are
  tried once more. `success_url`, `cancel_url` and the portal's `return_url`
  stay the WEB app's `/settings`. Both answer a non-POST with `405 { error:
  'Method not allowed' }`.
- `GET /api/stripe/status`: Bearer.
  `401 { success:false, authenticated:false, error:'Missing authorization' }`;
  `401`/`503 { success:false, authenticated:false }`;
  `503 { success:false, authenticated:true, error:'Supporter status unavailable' }`;
  `200 { success:true, authenticated:true, stripeConfigured: bool, supporter: { active, tier: 'monthly'|'yearly'|null, source } | null }`;
  `500 { success:false, error }`. `supporter: null` with 200 means "not a supporter".
- `POST /api/stripe/webhooks`: Stripe only. Active statuses
  `active, trialing, past_due`.

#### 2.4.11 `backend/lib/config.js`

- `FRONTEND_URL` default `http://localhost:5173`; `allowedFrontendUrls = [frontendUrl]`.
- `isAllowedFrontend(url)`: `new URL(url).origin === new URL(allowed).origin`
  for some allowed; parse failure → false. **A custom-scheme URL has the
  opaque origin `"null"`**; today that fails only because FRONTEND_URL is
  https. If FRONTEND_URL were ever a custom scheme, every custom scheme would
  match. See §2.5 for the fix.
- Client metadata: `client_id = OAUTH_CLIENT_ID || https://${VERCEL_URL}/oauth-client-metadata.json`,
  `redirect_uris = [OAUTH_REDIRECT_URI || https://${VERCEL_URL}/oauth/callback]`,
  `grant_types ['authorization_code','refresh_token']`, `response_types ['code']`,
  `application_type 'web'`, `dpop_bound_access_tokens: true`,
  `token_endpoint_auth_method 'private_key_jwt'` (ES256, `jwks_uri ${baseUrl}/jwks.json`)
  when keys exist, else `'none'`, `scope` = the union of everything a
  sign-in may request (`OAUTH_SCOPE`, below), `client_name 'tracker'` (until
  D-14 names the app). The AS only ever redirects to the BFF's https
  callback, so a native app needs NO change here (§2.5).
- Spaces (`config.js`, a literal copy of the three space declarations that
  `backend/scripts/check-spaces.mjs` asserts against the lexicons):
  `ENABLE_SPACES === 'true'` is the master switch (`spacesEnabled`).
  `SPACE_TYPES` = `to.atpota.tracker.{personal,group,hostedGroup}`;
  `SPACE_COLLECTIONS`: personal = the six substrates, `entry`, `folder`;
  hostedGroup = `challenge`, `challengeParticipant`, the same eight,
  `comment`; group = hostedGroup's plus `membership`.
  `SPACE_SCOPES` = `typed` (the default and the only production setting;
  any other value warns and reads typed) or `wildcard` (development).
  `GROUP_HOSTS`: comma-separated origins (bare names take `https://`), unset =
  `https://opensocial.fyi` while spaces are on, empty or `off`/`none`/`false`
  = Open Social groups off; each must be a plain https origin that passes the
  outbound rules. `SPACES_ALLOW_INSECURE_HOSTS=true` lifts those rules outside
  production only. `PLC_URL` (default `https://plc.directory`) resolves every
  `did:plc` for spaces and reminders and must pass the same rules. `APP_NAME`
  (default `[App name]`) is the name a group host shows for the space the app
  adds.
- `buildOAuthScope({ spacesEnabled, mode, groupHosts, spaces })` (pure):
  without spaces, or `spaces: 'off'`, the base `atproto transition:generic`;
  typed, the base plus
  `space:to.atpota.tracker.personal?manage=create&manage=update&manage=delete`,
  `space:to.atpota.tracker.group?authority=*&manage=create&manage=update&manage=delete`
  and, only while `GROUP_HOSTS` names a host, `space:to.atpota.tracker.hostedGroup?authority=*`
  (no `collection=`: the authorization server fills in each declaration's
  collections when it issues and refreshes the token, so the declarations
  must be published at `_lexicon.tracker.atpota.to` first, or consent fails
  with `invalid_scope` and the callback falls back, §2.4.2); wildcard, the
  base plus one `space:*?authority=*&collection=…` grant naming every
  collection of the three types with `action=read|create|update|delete` and
  `manage=create|update|delete`, which lets the app read every space you can
  read and manage every space you own, in any app (the proxy and
  `/spaces/read` still refuse every type but the three).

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

#### 2.4.13 `POST /groups/host`

An Open Social group (D-24) is an atproto account whose PDS is a group host
(opensocial.fyi); the host is the authority of the group's spaces and decides
who reads them. The app asks the host only through this endpoint, which
mints standard service auth for each call (`com.atproto.server.getServiceAuth`
through your OAuth session, covered by `transition:generic`, fresh every call,
audience `<host DID>#opensocial`, `lxm` the one method), sends it as a Bearer
token straight to the host, and answers with codes, never the host's text.
Only hosts in `GROUP_HOSTS` are ever called; a group DID is never resolved to
find a host. Calling a host tells it who you are and that you use this app,
so the client asks only once the person has turned the lookup on, or your
PDS already lists a hosted group space (spec 02's `SpaceStore`).

Header Bearer. Body JSON `{ method, params }`, only these methods and params
(`validateGroupHostRequest`, pure; any other key is `'<method> takes no
<key>'`):

| `method` | `params` | `data` |
|---|---|---|
| `getActorGroups` | `{ cursor? }` (a string ≤ 4096; opaque, the backend's own) | `{ groups: [{ did, handle, displayName?, avatar?, url?, memberCount?, host }], truncated, cursor?, partial, failures: [{ host, code }] }`: every configured host, `fyi.opensocial.getActorGroups?actor=<you>&limit=100`, at most 3 pages a host (`truncated` and a `cursor` to go on when one had more), de-duplicated by DID; `host` the host's name; `partial` when a host failed (its code in `failures`), and every asked host failing is an error with the first one's code |
| `getGroup` | `{ group }` (a DID) | `{ host, group: { did, handle, displayName?, description?, url?, avatar?, deactivated?, viewer?: { member, roles, actions } }, members?: [{ actor: { did, handle?, displayName?, avatar? }, roles }], spaces?: [{ uri, type, name?, readableBy?, writableBy?, credentialScopes? }] }` from the first configured host that has the group (`GroupNotFound` = not on that host); `members` and `spaces` only when the host shows them (to members), `spaces` only the app's exact `at://<group>/space/to.atpota.tracker.hostedGroup/self`; or `{ refused: 'unknown-host' }` when no configured host has it. Kept 60 s per (you, group) in the backend |
| `createSpace` | `{ group }` | add the app's space to the group (`fyi.opensocial.createSpace { group, type: 'to.atpota.tracker.hostedGroup', skey: 'self', name: APP_NAME, readableBy: ['member'] }`, for a member holding `space.create`): `{ uri }`, or `{ refused }` with `unknown-host`, `deactivated` (the group is switched off), `forbidden` (the host said `Forbidden`) or `stuck` (the host says it exists but the group's index doesn't list it, after one read now and one 3 s later: half made, or removed on the group's site). Already listed is success |

Answers cut down to the fields the app shows: a handle matching
`/^[a-zA-Z0-9.-]{1,253}$/`, names ≤ 640 characters, a description ≤ 3000,
`url` and an actor's `avatar` only as `https:` URLs without credentials, a
group's `avatar` only as a CID-shaped string, `roles` and `actions` lists of
strings.

| Condition | Status | Body |
|---|---|---|
| non-POST | 405 | `{ success:false, error:'Method not allowed' }` |
| no header | 401 | `{ success:false, error:'Missing authorization' }` |
| session store transient failure | 503 | `{ success:false, authenticated:false, code:'VALIDATION_TRANSIENT_ERROR' }` |
| invalid token | 401 | `{ success:false, authenticated:false }` (tagged `FRONTEND_SESSION_INVALID` by the client) |
| spaces off, or no `GROUP_HOSTS` | 404 | `{ success:false, code:'not_configured', error:'Open Social groups are off on this server' }` |
| more than 60 calls a minute for this account | 429 | `{ success:false, code:'rate_limited', error:'Too many calls. Try again in a minute.' }` |
| a request the check refuses, or a cursor that isn't the backend's | 400 | `{ success:false, code:'bad-request', error }` |
| a restore threw, or no time left (restores answer within 25 s) | 503 | `{ success:false, error:'Your session could not be checked just now. Try again.', code:'VALIDATION_TRANSIENT_ERROR' }` |
| no OAuth session, or service auth refused your token twice (a fresh restore between) | 401 | `{ success:false, code:'OAUTH_SESSION_MISSING' }` (with `error` on the first) |
| service auth refused on scope | 403 | `{ success:false, code:'scope' }` |
| a host failed | 502 | `{ success:false, code }`, `code` ∈ `host-unreachable` (a timeout, a network failure, a 5xx), `host-error`, `host-auth` (the host refused the service auth), `host-misconfigured` (its `/.well-known/did.json` isn't the `did:web` of its own name, or can't be read safely), `bad-response`, `service-auth` (your PDS wouldn't mint the token) |
| anything else | 500 | `{ success:false, code:'internal' }` |
| an answer or a refusal | 200 | `{ success:true, data }` |

The host's DID comes from `{host}/.well-known/did.json` (kept an hour) and
must be `did:web:<the host's own name>` (a port as `%3A<port>`), so a token
is never minted for any other audience. Hosts pass the same outbound rules
as the space reads (§2.4.7), with a budget of 40 calls per request.
`/spaces/read` uses the same `getGroup` read for a hosted group's roster.

#### 2.4.14 Restoring the OAuth session (`backend/lib/restore.js`)

Every endpoint that needs the user's OAuth session for a request
(`/oauth/proxy`, `/oauth/session`, `/oauth/upload-blob`, `/spaces/read`,
`/groups/host`) restores it through `restoreWithRetry`, because one empty
restore is not "the grant is gone": a session store read that failed for a
moment, or a refresh another instance won (the PDS rotates the refresh
token), looks the same. Three tries (`RESTORE_ATTEMPTS`), 800 ms then
1600 ms apart (`RESTORE_WAIT_MS × n`), each in strict mode (the network, a
timeout or an authorization server's 5xx during a refresh is thrown, not
answered "none"; a client that failed to initialize throws too). A wait that
would leave under `RESTORE_MIN_LEFT_MS = 2 s` before the endpoint's own
deadline isn't started (the proxy's 58 s; upload and group host 25 s;
`/spaces/read` its 20 s read deadline; `/oauth/session` has none). The
outcome:

- `{ session }`: go on;
- `{ missing: true }`, every try found none: `401 OAUTH_SESSION_MISSING`
  (the client's `'reauth'`), or `/oauth/session`'s `200 oauthSessionMissing:
  true`;
- `{ transient: true }`, a try threw or the deadline left no time: `503 {
  success: false, error: 'Your session could not be checked just now. Try
  again.', code: 'VALIDATION_TRANSIENT_ERROR' }` (`/oauth/session` adds
  `authenticated: false`). Never a sign-out (§2.3).

### 2.5 Native sign-in: the backend change it needs

**Why a change is needed.** `login.js` and `callback.js` accept a redirect only
when `isAllowedFrontend`, i.e. same origin as FRONTEND_URL. A native callback
`to.atpota.tracker://oauth/callback` has origin `"null"` and is refused (400 at login).
(The callback is `AppConfig.oauthCallbackURL`, `to.atpota.tracker://oauth/callback`,
scheme `to.atpota.tracker`: 00 A1, §2 and §7 C-15 fix it, and every URL in
this file uses it.)
The origin comparison must not simply be extended to custom schemes: every
custom-scheme URL shares the origin `"null"`, so an origin allowlist entry for
one scheme would admit all of them.

**What the AS sees does not change.** The authorization server still redirects
to the BFF's https `/oauth/callback` (the client's only registered
`redirect_uri`); the native scheme is only the BFF's own post-login redirect.
Client metadata, keys, `application_type: 'web'` and the confidential client
all stay as they are.

**Change, `backend/lib/config.js`:**

```js
// Native app redirects: exact URLs, e.g. "to.atpota.tracker://oauth/callback". Comma-separated.
get allowedNativeRedirects() {
  return String(process.env.NATIVE_REDIRECT_URIS || '').split(',').map((s) => s.trim()).filter(Boolean);
}
isAllowedNativeRedirect(url) {
  if (typeof url !== 'string' || !url || url.length > 512) return false;
  let u; try { u = new URL(url); } catch { return false; }
  if (u.protocol === 'http:' || u.protocol === 'https:') return false; // web URLs go through isAllowedFrontend
  if (u.username || u.password || u.search || u.hash) return false;   // the callback adds its own query
  return this.allowedNativeRedirects.some((a) => {
    try { const x = new URL(a); return x.protocol === u.protocol && x.host === u.host && x.pathname === u.pathname; }
    catch { return false; }
  });
}
isAllowedFrontend(url) {
  if (!url) return false;
  try {
    const origin = new URL(url).origin;
    if (origin === 'null') return false;            // opaque origins never match by origin
    return this.allowedFrontendUrls.some((allowed) => new URL(allowed).origin === origin);
  } catch { return false; }
}
isAllowedRedirect(url) { return this.isAllowedFrontend(url) || this.isAllowedNativeRedirect(url); }
```

`backend/env.example`: `NATIVE_REDIRECT_URIS=to.atpota.tracker://oauth/callback`.

**Change, `login.js` and `callback.js`: one line each (re-derived 2026-11-01
from this branch's rewrite).** Both handlers now hand an `isAllowedFrontend`
function to their pure planners, and the callback already does everything the
earlier patch had to add: it runs `handleCallback` on an `error` param, so the
library spends the state row and hands back the app state on its
`OAuthCallbackError` (`lib/oauth-client.js` keeps it as `error.state`); it
sends every error to the trip's own return address through
`callbackFailureRedirect`; and it never waits for a replay when the request
carries `error`. So the native change is only which addresses count:

```js
// api/oauth/login.js, in handler()
const plan = loginPlan(req.query, {
  spacesEnabled: config.spacesEnabled,
  frontendUrl: config.frontendUrl,
  isAllowedFrontend: (u) => config.isAllowedRedirect(u),   // was config.isAllowedFrontend(u)
});
// api/oauth/callback.js, in handler()
const isAllowedFrontend = (u) => config.isAllowedRedirect(u);  // was config.isAllowedFrontend(u)
```

That one callback line covers the three places the return address is
checked: the success redirect, the replay (`done.redirect`) and
`callbackFailureRedirect`. What a native trip then gets (computed with the
exported `callbackFailureRedirect`, node 22, a stand-in `isAllowedFrontend`
admitting the native URL):

- success: `to.atpota.tracker://oauth/callback?session=<64 hex>&did=<did>`
  (`new URL('to.atpota.tracker://oauth/callback')` parses as host `oauth`,
  path `/callback`, and `searchParams.set` works for a non-special scheme);
  `ASWebAuthenticationSession` intercepts a redirect to its callback scheme.
- a denial: `to.atpota.tracker://oauth/callback?error=access_denied&error_description=Denied`.
- the space grants refused (the sign-in asked for them): `302
  https://<backend>/oauth/login?handle=x.test&redirect_uri=to.atpota.tracker%3A%2F%2Foauth%2Fcallback&spaces=off&fallback=scope`.
  The sheet follows it as a browser would: login sees no `Accept:
  application/json`, so it answers `302 authUrl` for the base scope, and the
  trip comes back to the native redirect as usual. A login failure on that
  second leg comes back as `…oauth/callback?error=server_error&error_description=<message>`.
- a callback whose state is unknown (expired after an hour, or spent with no
  outcome to replay) has no app state, so it still lands on `FRONTEND_URL`
  with `?error=expired`, the web app inside the sheet. Nothing names the
  native redirect then; the person closes the sheet (`canceledLogin`, an
  `access_denied` to the app). Rare for a trip the app just started.

Without the change, `login` answers a native `redirect_uri` with the 400
(`resolveAuthURL` throws it, §5.2 row 21), and an error after consent would
strand the sheet on the web app. (A user who closes the sheet never reaches
the callback at all: `ASWebAuthenticationSession` reports `canceledLogin` to
the app, and the state row expires after 1 h.)

**Only the app's own sign-in completes one (required; the web's sign-in
nonce, 2614341).** The web takes a `?session=&did=` only when the trip's
`?signin=` nonce is one its own `signIn()` stored (§2.2), because until P6.19
a shared link carrying someone's session signed its visitor into that
account (decisions.md D-22, note). The native equivalent is the
authentication session itself, and the port must hold to it:

1. A sign-in completes only through `AuthSession.login(_:returnTo:)`, which
   mints a `SignInAttempt` (`BFFClient.beginSignIn()`), presents the web
   sheet, and hands `BFFClient.completeSignIn(callbackURL:attempt:)` the URL
   that the completion handler of the `ASWebAuthenticationSession` started
   for that attempt returned. `beginSignIn` and `completeSignIn` are
   `internal` to TrackerKit, so the app target cannot call them, and nothing
   public takes a callback URL.
2. `completeSignIn` accepts the URL only when `attempt` is the attempt in
   flight, and spends it whatever happens next (at most once per started
   session). The attempt lives in memory only: a relaunch, a second
   `beginSignIn`, a cancelled sheet or a finished completion leaves none in
   flight. With no matching attempt, or a URL whose scheme, host and path
   are not `AppConfig.oauthCallbackURL`'s, the URL is dropped unread: no
   token stored, `authError` unchanged, no request.
3. A URL that reaches the app any other way (`onOpenURL`,
   `onContinueUserActivity`, a universal link once I-7 adds them, a
   notification's `userInfo["url"]`, a widget, control or intent URL) never
   reaches `completeSignIn`, even one shaped
   `to.atpota.tracker://oauth/callback?session=…&did=…`, and is dropped unread. The app
   registers no `CFBundleURLTypes` for the callback scheme (the auth session
   intercepts its own scheme), so another app cannot open it into the app at
   all; the router also strips `session`, `did`, `signin`, `error` and
   `error_description` from any address before routing it (00 §7 C-15,
   C-41).

The check is the session's identity, not a nonce in the URL: the
`isAllowedNativeRedirect` above refuses a query on the native redirect, so the
backend gives the app nothing to compare against. This leaves one case the
web's nonce covers and the auth session does not: a page shown inside the
sheet (the authorization server of the host the person typed) can itself
redirect to `to.atpota.tracker://oauth/callback?session=<a token it holds>&did=…`, and
the sheet hands that URL back as its result. The hardening below closes it.

**Optional hardening (recommended, owner decision):**
- *Nonce on the native redirect.* `login` would send
  `redirect_uri=to.atpota.tracker://oauth/callback?signin=<the attempt's 32-hex nonce>`
  and `completeSignIn` would require that `signin` back. The backend change:
  `isAllowedNativeRedirect` admits a query that is exactly one `signin`
  param matching `/^[0-9a-f]{32}$/` (and nothing else), and the §5.15 vector
  `"to.atpota.tracker://oauth/callback?x=1"` stays false. The nonce rides in the
  backend's `appState`, which the authorization server never sees, so a page
  in the sheet cannot echo it. Since this branch's callback rewrite the
  error redirects keep the return address's query too (§2.4.2), so an
  error would come back with the nonce as well, as the web's does, and the
  spaces fallback's retry passes `redirect_uri` through unchanged. Still an
  owner question (00 §8 I-10); v1 ships without it.
- *Code exchange.* Instead of putting the token in the callback URL, the
  callback could append a one-time `code=<random>` (stored in
  `trackerapp_oauth_state` as `native:<code>` → `{ token, did }`, TTL 2 min)
  and the app would `POST /oauth/native/exchange { code }` →
  `{ success, session, did }`. With `ASWebAuthenticationSession` the callback
  URL is handed to the app only (never to Safari's history), so
  `?session=&did=` is acceptable for v1; the exchange removes the token from
  any redirect log (it does not close the in-sheet case on its own).

**Recommended native flow** (TrackerKit `AuthSession` + app `WebAuthenticator`):
0. `attempt = BFFClient.beginSignIn()` (replaces any earlier attempt). A
   `login` while one is already in flight returns without starting another.
1. `GET ${backend}/oauth/login?handle=<h>&redirect_uri=<encoded to.atpota.tracker://oauth/callback>`
   with `Accept: application/json`. 200 → `authUrl`; 4xx/5xx → show `error`
   in-app without opening a web sheet (bad handle, backend down), and the
   attempt is abandoned.
2. Present `ASWebAuthenticationSession(url: authUrl, callback: .customScheme("to.atpota.tracker"))`
   with `prefersEphemeralWebBrowserSession = false` (reuse the PDS's login
   cookies, like the web). User cancel → the attempt is abandoned and
   `authError = 'access_denied'` (the screens spec maps it to "Sign-in was
   cancelled…").
3. The completion handler's URL → `completeSignIn(callbackURL:attempt:)` =
   §2.2 `initialize()` step 2 in its native form (the rule above), then steps
   3–9, with the URL's `session`, `did`, `error` and `error_description`
   query items: `authError = error ?? description` and
   `authErrorDescription = description` only beside an `error`, as the web
   does (§2.2 step 2; 11's sign-in words read both). `error` is a code now
   (`access_denied`, `expired`, `invalid_scope`, `server_error`, …), never a
   sentence. The backend builds every param with `URLSearchParams`
   (`searchParams.set`), so decode as form data: `+` → space, then
   percent-decode (`URLComponents.queryItems` leaves `+` as is).
4. The web's `redirectPath` (return to the deep link the visitor came from) is
   kept in memory across the sheet (`login(_:returnTo:)` holds it beside the
   attempt, and the app's router takes it once the sign-in completes, §3.4);
   nothing round-trips, so there is nothing to strip from a return address
   either.

`signOut` from iOS still calls `/oauth/logout`, which signs out EVERY session
of the DID including the web app (open question).

### 2.6 The Supabase AppView (PostgREST) contract

**Configuration.** `VITE_SUPABASE_URL` + `VITE_SUPABASE_ANON_KEY`; either
missing, a URL that isn't `http(s)`, or a key that can't be a header value →
the AppView is "not configured" (`supabase === null`) and every service
answers its dark value without a request. Schema `trackerapp`. Since this
branch the web builds a bare `@supabase/postgrest-js` `PostgrestClient` on
`<SUPABASE_URL>/rest/v1` (not supabase-js: the app only reads), with
`retry: false` and a `timeoutFetch` deadline (`APPVIEW_TIMEOUT_MS = 15_000`)
that covers the request AND its whole body, also for a fetch that ignores its
abort signal. **Every AppView read is one attempt**; past 15 s it fails as an
`AbortError` (an error answer, `status 0`), so the screen says it didn't load
with Try again, and the feeds read again once the device is back online.

**Request shape** (postgrest-js 2.108.2, verified at source):
- URL `${SUPABASE_URL}/rest/v1/<table>?<query>`.
- Headers on every request: `apikey: <anonKey>`, `Authorization: Bearer <anonKey>`
  (the same key, whatever its format), `Accept-Profile: trackerapp` (GET/HEAD).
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
Non-2xx → `error` = the parsed JSON body (`{ code, message, details, hint }`),
`data: null`; a non-JSON error body → `error = { message: <body> }` (no code);
two 404 special cases are NOT errors: a 404 whose body is a JSON ARRAY →
`data: []`, `status: 200`; a 404 with an EMPTY body → `error: null`,
`data: null`, `status: 204`. A thrown fetch → `error = { message: '<name>: <message>', code: '', details, hint }`,
`status: 0`. **No retries** (`retry: false`): a GET that fails to fetch, or
answers 503 or 520, is that one answer (before this branch postgrest-js retried
it three times over 1, 2 and 4 s, so an offline read took 7 s to say it didn't
load). Every service checks `error` and maps to its own empty/failed answer.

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
| `trackerapp_feed_entries` | view (025): `trackerapp_entry_records` rows that are public and whose tracker is public now (or isn't indexed) | `*`; the Following keys read `uri,indexed_at`; the week read `uri,tracker_uri,entry_date,value,note,title,choice,fields,created_at,indexed_at` | `backfill=eq.false`, `did=not.in.(…)` / `did=in.(…)` (at most 100 a read) / `uri=in.(…)` (at most 50) / `did=eq.`, `order=indexed_at.desc,uri.desc`, the cursor (§2.8.7), `limit=40` (user feed `30`); week: `entry_date=gte.<from>`, `order=entry_date.desc,uri.desc`, `limit=1000` | feed |
| `trackerapp_tracker_records` | table (010, +014 `source_uri`,`source_did`, +019 `input_method`,`goal`,`rating`,`vocabulary`,`fields`,`rollups`, +021 `engagement`, +022 `categories`, +023 `format`,`round_fields`,`scoring`) | enrich: `uri,name,icon,kind,input_method,unit,scale,color,fields,engagement,record`; savers: `did,handle,created_at` | enrich: `uri=in.(…)`; savers: `source_uri=eq.`, `order=created_at.desc`, `limit=12` | feed, discovery |
| `trackerapp_like_records` | table (014) | `subject,did` / `did` | `subject=in.(…)` / `subject=eq.` | feed |
| `trackerapp_comment_records` | table (013) | `subject,did` / `uri,did,handle,text,created_at,indexed_at` | `visibility=eq.public`, `subject=in.(…)` / `subject=eq.`, `order=indexed_at.asc` | feed |
| `trackerapp_follow_records` | table (014) | `subject_did` / `did` / HEAD count | `did=eq.` / `subject_did=eq.`, `order=indexed_at.desc`, `limit=200`; counts: `did=eq.&subject_did=eq.` | feed |
| `trackerapp_block_records` | table (021) | `did,subject_did` | always `or=(did.eq.<viewer>,subject_did.eq.<viewer>)` (`loadBlockEdges`) | feed |
| `trackerapp_supporters` | table (016; since 025 anon and authenticated read only `did` and `status`, of active rows) | `did` (NEVER `*`) | `status=eq.active`, `did=in.(…)` | feed, supporter |
| `trackerapp_tracker_discovery` | view (014): public, non-archived trackers + `save_count` | `uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record` / `did,name,created_at` | `kind=eq.`, `name=ilike.%t%`, `did=eq.` / `did=in.(…)`, orders below | discovery, feed, friends |
| `trackerapp_levels` | view (017→018→019→022→023→025) | `did,handle,xp,equipped_badge` | `did=eq.` (maybeSingle) / `did=in.(…)` / `order=xp.desc&limit=50` | leveling |
| `trackerapp_notifications` | table (013) | `*` (`id,key,recipient_did,type,actor_did,actor_handle,subject_uri,subject_collection,reason_uri,created_at,indexed_at,record`) | `recipient_did=eq.`, `order=indexed_at.desc`, `limit=50` | notifications |
| `trackerapp_referrals` | view (018→025): `referrer_did, handle, referrals` | `referrals` / `referrer_did,handle,referrals` | `referrer_did=eq.` (maybeSingle) / `order=referrals.desc&limit=25` | referral |
| `trackerapp_challenge_leaderboard` | MATERIALIZED view (rebuilt in 025, one row per challenge and DID): `challenge_uri, participant_did, participant_handle, total, days_logged, rank_by, score` | `participant_did,participant_handle,total,days_logged,rank_by` | `challenge_uri=eq.`, `order=score.desc.nullslast,participant_did.asc`, `limit=200` (so a board past the limit keeps its leaders) | challenge |
| `trackerapp_challenge_records` | table (010, +012 `visibility`,`allowlist`, +020 `substrate`,`goal`,`template`) | `uri,did,handle,name,start_date,end_date,visibility,record` | upcoming: `visibility=eq.public&start_date=gt.<now>&order=start_date.asc&limit=24`; running: `…&start_date=lte.<now>&end_date=gte.<now>&order=start_date.desc&limit=24` | challenge |
| `trackerapp_challenge_participant_records` | table (010) | HEAD count / `did,created_at` | `challenge_uri=eq.`; `did=in.(…)`, `order=created_at.asc`, `limit=1` | challenge |

Notification `type` values: `challenge_invite | challenge_join | comment | follow | like | referral`.
`rank_by` is `'days_logged'` when the challenge goal type is `streak`, else
`'total'`; `score` is `days_logged` for a streak board, else `total`;
SUM-scorable substrates on the board: `number`, `time`, `list`.
The materialized view is stale until refreshed (`REFRESH MATERIALIZED VIEW CONCURRENTLY`).

Backend-only (service role; never from the app): `trackerapp_oauth_sessions`,
`trackerapp_oauth_state`, `trackerapp_frontend_sessions`, `trackerapp_oauth_locks`
+ RPCs `trackerapp_acquire_oauth_lock(p_key, p_holder, p_ttl_seconds) → bool`,
`trackerapp_release_oauth_lock(p_key, p_holder)`, `trackerapp_reports`,
`trackerapp_push_subscriptions`, `trackerapp_push_schedules`, supporter writes.

### 2.7 Public hosts (no auth)

| Call | URL | Answer | Failure |
|---|---|---|---|
| typeahead | `${appView}/xrpc/app.bsky.actor.searchActorsTypeahead?q=<q>&limit=<n>` | `{ actors: [profileViewBasic] }` | `[]` |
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

`appView` = `getAppViewUrl()` (default `https://public.api.bsky.app`, user
override). `plc` = `getPlcDirectoryUrl()` (default `https://plc.directory`).
Never hardcode either at a call site (CLAUDE.md "Identity").

None of these, and none of the Supabase reads in §2.6, needs a session:
they are what a signed-out visitor's public page reads (D-22: a profile, a
tracker and its history, a challenge, a check-in, from the owner's PDS and
the public AppView). Signed out there is no `viewerDid`, so block exclusion
is skipped (§2.8.7: no viewer → `extra` only) and `likedByMe` is false;
nothing in this file writes for a visitor (the store refuses every mutation
without an account, 02).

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

`TRACKER_COLLECTIONS` verbatim (the only place NSIDs are built; `NS = 'to.atpota.tracker'`):

```
number: to.atpota.tracker.number        time: to.atpota.tracker.time
list: to.atpota.tracker.list            dataset: to.atpota.tracker.dataset
game: to.atpota.tracker.game            project: to.atpota.tracker.project
entry: to.atpota.tracker.entry          folder: to.atpota.tracker.folder
challenge: to.atpota.tracker.challenge  challengeParticipant: to.atpota.tracker.challengeParticipant
comment: to.atpota.tracker.comment      follow: to.atpota.tracker.follow
like: to.atpota.tracker.like            block: to.atpota.tracker.block
dashboard: to.atpota.tracker.dashboard  dashboardWidget: to.atpota.tracker.dashboard.widget
preferences: to.atpota.tracker.preferences  progress: to.atpota.tracker.progress
referral: to.atpota.tracker.referral    profile: to.atpota.tracker.profile
timer: to.atpota.tracker.timer          checkins: to.atpota.tracker.checkins
checkin: to.atpota.tracker.checkin      membership: to.atpota.tracker.membership
```

(`membership`, new on this branch: "I joined this group", rkey `self`, written
once into your own repo in an app-made group space you were added to; only
the group type declares it, and it is never in the public repo.)

(`checkins` is the setup singleton, rkey `self`; `checkin` is one record per
occurrence. They differ by one letter: always use the keys.)

- `todayLocalDate(d)`: the device's LOCAL year/month/day of `d`, zero-padded
  (`2026-03-07`). Never UTC.
- Every paged loader: `listRecords({ repo: did, collection, limit: 100, cursor })`,
  first call without `cursor`, loop while the answer has a `cursor`. `rkey` =
  last `/` segment of `r.uri`. Shape `{ uri, cid, rkey, value }` (+ `substrate`
  for trackers). One failed page throws out of the whole loader.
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
- `loadBskyProfileRecord`: `getRecord(app.bsky.actor.profile, 'self')` →
  `value || null`; ANY error → `null`.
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
  `loadEntriesByTracker` files each entry through `entryForStore` (a
  strongRef `{ uri, cid }` tracker reads as its `uri`, and the stored value's
  `tracker` becomes that string, so a later rewrite keeps the lexicon's
  shape) and skips entries that name no tracker.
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

The October 29 2026 alpha and Open Social groups, as built on this branch
(`src/services/spaceService.js`). Nothing may assume a host serves spaces:
the store probes first and degrades to the public network.

**Capability probing** (`capabilityReason`, `probeSupport`):

- `capabilityReason(caps)`: `caps.scopeUnknown === true` → `null` (nothing
  known is no reason); `caps.spacesRefused` → `'refused'` (the sign-in server
  refused the grant: signing in again won't help); `caps.spaces === true` →
  `null`; else `caps.spacesEnv === true ? 'not-granted' : 'env-off'` (so an
  empty object reads `'env-off'`).
- `probeSupport(oauthClient, { force, did })`: `me = did || session.did ||
  userDid`; no agent or no `me` → `{ supported: false, reason: null }`, no
  request. A `capabilityReason` → `{ supported: false, reason }`, no request.
  Unless `force`, the cache for `me`: memory, else storage
  (`tracker-spaces-support-<did>`): `{ v: true }` forever, or `{ v: false,
  reason: 'pds', at }` younger than 24 h; a `'scope'` answer lives in memory
  only, for the process. A hit → `{ supported: v, reason: v ? null : reason }`.
  Then, when the backend couldn't read the granted scope (`scopeUnknown`) and
  nothing was cached → `{ supported: false, reason: null }`: no request,
  nothing cached (the store then treats every type as covered and lets the
  host say, 02). Otherwise one `space.listSpaces({ …, limit: 1 })` for a type
  the grant covers, never unfiltered: `spaceTypes.personal !== false` →
  `{ spaceType: personal, did: me }` (the personal grant's authority is you);
  else `spaceTypes.group` → `{ spaceType: group }`; else
  `spaceTypes.hostedGroup` → `{ spaceType: hostedGroup }`; else `{ supported:
  false, reason: 'not-granted' }`, no request. The answer: success → cache
  `{ v: true }`, `{ true, null }`; `looksUnsupported` (404, 501, or
  `MethodNotImplemented`/`XRPCNotSupported`/`NotImplemented`) → cache `{ v:
  false, reason: 'pds', at: now }`, `{ false, 'pds' }`; `looksScopeMissing`
  → cache `'scope'` in memory only, `{ false, 'scope', error }`; anything else
  (offline, a 5xx, a timeout, an expired session) → `{ false, null, error }`
  and NOTHING cached.
- The reasons the store words (02's `SpaceStore.reason`, 06's gate words):
  `'env-off'`, `'not-granted'`, `'refused'`, `'pds'`, `'scope'`, or `null`
  (unknown: offline, a transient error, an unreadable scope).

**The spaces themselves:**

- `listSpaces(agent, { spaceType, did })`: throws `'listSpaces needs a
  spaceType'` without one. Pages `{ spaceType, did?, limit: 100, cursor? }`
  (the first without `cursor`), keeping each new `uri` string once, until a
  page has no cursor, repeats the cursor it was given, or is empty; at most
  20 pages.
- `getSpace` → `data || null`. `createSpace(agent, spaceType, { skey, policy
  })`: throws `'createSpace needs a spaceType and a policy'` without a
  `spaceType` or a `policy.$type`; body `{ spaceType, skey?, policy }`;
  resolves `data.uri || null`. `updateSpace(agent, space, policy)` (throws
  `'updateSpace needs a policy'`), body `{ space, policy }`: the policy is
  replaced whole. `deleteSpace` `{ space }`. `clearMySpaceRecords(agent,
  space, did)` → `clearRecords({ space, repo: did })` (the 120 s wait).
- `POLICY` (01): personal `{ $type: 'com.atproto.personalspace.policy' }`;
  group `{ $type: 'com.atproto.memberspace.policy', publishMembers: true }`
  (everyone in it can see who else is: the owner's PDS publishes a
  `com.atproto.memberspace.member` record per member in its repo there).
- `ensurePersonalSpace(agent, did)`: `uri = at://${did}/space/to.atpota.tracker.personal/self`;
  `createSpace(personal, { skey: 'self', policy: POLICY.personal })` → its
  uri, else `uri`; `SpaceAlreadyExists` → `uri`; other errors throw. Nobody is
  added (its authority reads and writes it by being it).
- `createGroupSpace(agent, did, { skey })` → `createSpace(group, { skey?,
  policy: POLICY.group })`'s uri, else (with a `skey`) the URI built from it,
  else `null`. No members and no descriptor here (the store's
  `createGroupSteps` adds those step by step).
- `writeSpaceDescriptor` record: `{ $type: folder, name: String(name ||
  '').slice(0, 200), description?: String(description).slice(0, 3000),
  members: [], visibility: 'unlisted', createdAt: now, updatedAt: now }` via
  `space.putRecord({ space, repo: did, collection: folder, rkey: rkey ||
  TID, record })`; resolves `{ rkey, value }`.
- `loadSpaceLabel(oauthClient, space, { group })`: a hosted group →
  `(group.displayName || group.handle || '').trim() || null` from the host's
  view when given, else `null` (no read). An app-made group: ONE read
  through the backend of the authority's repo only, `readAcrossMembers(space,
  [folder, challenge], { dids: [authority] })`, keeping records whose `did`
  is the authority (a member could write a folder too and would rename the
  group for everyone): the first folder with a non-blank `name`, trimmed;
  else the first challenge's name; else `null`. A failed read (a refusal
  too) throws, so a miss is never cached as "no name".

**Membership of an app-made group** (the owner's alone to change or list;
the owner is never on the list):

- `listMembers`, `putMember`, `removeMember` take `{ me }`; when `me` isn't
  the authority of an app-made group (or `space` isn't one) they throw
  `Object.assign(new Error('Only the person who made this group can change
  who’s in it.'), { code: 'NotSpaceOwner' })` (`listMembers` checks only when
  `me` is given). `putMember`/`removeMember` for the authority's own DID do
  nothing. `listMembers`: paged `{ space, limit: 100, cursor? }` (20 pages)
  → `[{ did, read: !!read, write: !!write }]`, each DID once. `putMember`
  sends `{ space, did, read: true, write: true }` (the only access the app
  gives); adding someone tells them nothing. `removeMember` closes the door
  going forward (no new credentials; their repo leaves the writer set) and
  cannot take back what they already read.
- `loadGroupMembers(oauthClient, space, { me })` → `{ members: [{ did, joined,
  owner }], partial }`; throws `'Not a group this app made'` for anything
  but an app-made group. It first reads the published member records,
  `readAcrossMembers(space, ['com.atproto.memberspace.member'], { dids:
  [authority] })` (that read's `writers` is the writer set). Then:
  - the owner (`me === authority`) takes the list from `listMembers` (a
    failure there throws); everyone else takes it from the member records
    whose `did` is the authority, each rkey mapped back with
    `recordKeyToDid` (`did:web:host:8443` → `did:web:host%3A8443`), and
    rethrows a failed read;
  - the authority comes first, `{ did: authority, joined: true, owner: true
    }`; then each DID once (starting `did:`), `joined` three-valued: `true`
    (in the writer set); `false` (the whole writer set was read and they
    aren't in it: added, hasn't joined); `null`, not known, when the writer
    set couldn't be read (the owner's own list) or the backend cut it short
    before them (`writersTruncated`). Non-owners keep only `joined === true`;
    the owner sees everyone. The group page (06's `groups.js#splitMembers`)
    puts only `false` under "Added, hasn’t joined yet" and lists `null` with
    the people in it, the read then being partial;
  - `partial` = the read's `partial`, or (owner) the read failing.

**Your own records in a space** (through the proxy, OAuth only):

- `putSpaceRecord(agent, space, did, collection, rkey, record)` →
  `space.putRecord({ space, repo: did, collection, rkey, record })`,
  `data || null`; `deleteSpaceRecord` → `space.deleteRecord({ space, repo,
  collection, rkey })`.
- `listSpaceRecords(agent, space, did, collection)` reads to the end:
  `{ space, repo: did, collection, limit, cursor? }`, `limit` starting at
  `SPACE_LIST_LIMIT = 1000`; loop while the answer has a cursor. A page the
  backend couldn't hand back whole (a 413, or a 500 to 504 with no `code`
  and `bodyless`, the platform's response cap) is asked again at half the
  limit, floor 100 (`1000 → 500 → 250 → 125 → 100`, then the error is
  thrown). A page that came back counts toward `SPACE_LIST_MAX_PAGES = 250`;
  reaching it, or a host handing back the cursor it was given, stops the
  loop and sets `truncated = true` on the returned array: what it holds was
  read, not all there is. Any other failed page throws. Each row: `{ uri:
  ${space}/${did}/${r.collection || collection}/${r.rkey}, cid, rkey, did,
  space, collection: r.collection || collection, value: r.value ?? null }`.
- `spaceReadClosedCode(err)`: `raw = err.code === 'SpaceRefused' ?
  err.refused : err.refused || err.code || err.error`; the alpha's own
  answers map to the app's codes (`SpaceDeleted` → `'deleted'`,
  `AppNotAuthorized` and `InvalidClientAttestation` → `'app-refused'`, also
  when only `err.error` names them); the result only when it is in
  `CLOSED_SPACE_CODES` (`not-member`, `closed-to-members`, `deleted`,
  `deactivated`, `unknown-host`, `app-refused`, `version`), else `null`. So
  `SpaceNotFound` (the alpha tells a refused reader that too: "not a member"
  or "not there"), `scope`, a 502 and a code this build doesn't know are all
  `null`.
- `spaceReadFailureKind(err)`: `'definite'` when `spaceReadClosedCode(err)`
  names a code, when `code` or `error` is `SpaceNotFound`, or for a 404 whose
  message matches `/space not found/i`; else `'transient'` (a 5xx, 408, 429,
  no network, a timeout, a sign-in that doesn't cover it, a host that doesn't
  serve spaces right now, a plain 404, an unknown refusal code, `null`). A
  transient failure says nothing about what is there.
- `loadSpaceTrackers(agent, did, space, { onError })`: per substrate
  `listSpaceRecords`, shape `{ substrate, uri, cid, rkey, space, value }`, NOT
  sorted; a failed substrate → `onError(substrate, e)` or `[]`.
  `loadSpaceEntriesByTracker`: the entry rows through
  `trackerService#entryForStore(…, { space })` (the public loader's
  reading), grouped by tracker URI, each `byEntryTime`; throws on a failed
  read. `loadSpaceFolders`: `{ uri, cid, rkey, space, value }`; throws.
- `loadSpaceBundle(agent, did, space)` never throws. It reads, in parallel,
  the six tracker collections, `entry` and `folder`, plus `challenge` and
  `challengeParticipant` only in a group of either kind (a personal space's
  type doesn't declare them). A failed collection reads as empty and is
  named: `failed` (NSIDs in that asked order: the six substrates, entry,
  folder, challenge, challengeParticipant), `failedWhy` (`{ [nsid]:
  spaceReadFailureKind }`), `failedCode` (`{ [nsid]: code }`, only for a
  definite failure that named its closed code, so the store need not ask the
  backend which it was; the alpha's `SpaceNotFound` names none) and
  `truncated` (NSIDs whose listing stopped before its end, in the same
  order). Shape `{ space, trackers, entriesByTracker, folders, challenges,
  participations, failed, failedWhy, failedCode, truncated }`; challenges and
  participations `[]` in a personal space. Vector (node 22): `time` a 503,
  `entry` `SpaceDeleted`, `folder` `SpaceNotFound` → `failed: [time, entry,
  folder]`, `failedWhy: { time: 'transient', entry: 'definite', folder:
  'definite' }`, `failedCode: { entry: 'deleted' }`, `truncated: []`.

**Reads across members** (through the backend, §2.4.7):

- `readAcrossMembers(oauthClient, space, collections, { dids, record })`:
  no `readSpace` → throws `'Space reads are not available'`; a space URI that
  isn't one of the three types → throws `{ message: 'Not one of this app’s
  spaces', code: 'SpaceRefused', refused: 'app-refused', status: 200 }`
  without a request. Otherwise `oauthClient.readSpace(space, collections, {
  dids, record })` and the answer normalized (`readAnswer`): `failures` keeps
  only object entries; `truncated = !!out.truncated`; `partial = !!out.partial
  || truncated || failures.length > 0`, so a failure with a code this build
  doesn't know (a newer backend's, or `refused`, a writer's own host
  refusing) is a partial read, never a refusal of the space. Every other
  field passes through. After the read the one `onSpaceRead` listener hears
  `(space, null)` for an answer, `(space, refused)` for a `SpaceRefused`, and
  nothing for any other failure (offline, a 5xx).
- `readCutShort(out, did, collection)`: a failure for that `did` with code
  `'truncated'` whose `collections` is absent or includes `collection`
  (reading again won't change it); false for a timeout, an unreachable host,
  `budget` or an unknown code.
- `isOwnSpace(spaceUri, did)`: `groupKindOf === 'own'` and the authority is
  `did`.

**Open Social groups** (through the backend, §2.4.13):

- `hostedPartFrom(view, { host, basic })`: the group row's hosted part plus
  its roster, from `getGroup`'s answer (`basic` = the same group as
  `getActorGroups` listed it, when it did). `did` = `view.group.did ||
  basic.did`; `uri = hostedSpaceUri(did)`; the app's space is the entry of
  `view.spaces` with exactly that `uri` (never one of the same type under
  another skey). Fields: `handle`, `name` (`displayName || basic.displayName
  || handle`, trimmed), `url` (the group's `https:` URL, else
  `https://<handle>`), `host` (`host || view.host || basic.host`), `canAdd`
  (`viewer.actions` includes `'space.create'`), `added` (the space is
  listed), `private` (added, `readableBy` known and without `'public'`),
  `open` (`readableBy` includes `'public'`), `access` (`{ readableBy,
  writableBy, credentialScopes }` or `null`), `memberCount`
  (`basic.memberCount`, else the roster's length, else `null`),
  `deactivated`, `vouched` (`viewer.member`, `null` when the host gave no
  viewer), `roster` (`[{ did, handle, name, roles, joined: true }]`, DIDs
  only).
- `loadHostedRoster(oauthClient, groupDid)` → `hostedPartFrom(getGroup).roster`.
- `loadHostedGroups(oauthClient, { also = [], all = true })`: with `all`,
  `getActorGroups {}` (its failure throws); `also` adds DIDs to read the
  detail of even when the host doesn't list them (a hosted space your own
  PDS lists: a group you may have left on its site, or one switched off);
  `all: false` reads only those, without asking which groups you're in.
  Each group's `getGroup`, at most 4 at a time: `{ ...hostedPartFrom(view, {
  basic }), listed, detail: 'ready' }`, or on a failure the list's part with
  `detail: 'refused'` and `refused` (a `GroupRefused`, e.g. `unknown-host`) or
  `detail: 'error'`. Resolves `{ rows, truncated, partial }` (`partial`: a
  configured host didn't answer, so groups of yours on it may be missing, not
  an answer that you left them).
- `loadHostedGroup(oauthClient, groupDid)` → `{ ...hostedPartFrom(getGroup),
  listed: false, detail: 'ready' }` (a group page opened from a link).
- `addAppToGroup(oauthClient, groupDid)` → `{ uri: out.uri ||
  hostedSpaceUri(groupDid) }`; a refusal throws (`GroupRefused`, `refused:
  'stuck'`, `'forbidden'`, `'deactivated'`, `'unknown-host'`).

**The private group board** (`loadSpaceChallengeField(oauthClient, space,
substrate)`), two reads so a big group's board doesn't pull every member's
every entry:

1. The participant records of every member: `readParticipants(space)` =
   `readAcrossMembers(space, [challengeParticipant])`, shared by every board
   that asks within `PART_SHARE_MS = 400` ms of the first and while it is
   out, for the same client (a group page draws a board per challenge, and
   boards of different substrates need the same first read: N substrates make
   N + 1 reads, not 2N).
2. Who counts: a participant whose `value.tracker` parses as a record in this
   same space, written by that participant (`did` = the record's `did`), in
   this substrate's collection. When anyone counts, one more read of `[entry,
   <substrate collection>]` with `dids` = their sorted DIDs (or no `dids` at
   all past `SPACE_READ_MAX_DIDS = 500`); nobody counts → no second read.

Kept from the second read: records whose `did` counts; trackers whose URI's
author is the record's `did`; entries whose `value.tracker` is in this space
and authored by the entry's own `did` (a member can't log onto someone
else's tracker, as the public board's SQL has `e.did = p.did`), grouped by
tracker URI and sorted `byEntryTime`. Resolves `{ participants, trackers,
entriesByTracker, partial, truncated, writers }`: `partial`/`truncated` when
either read was, `writers` the first read's. A refusal or failure of either
read throws (the board's refusal or failure).

#### 2.8.3 `connectionService`

- `listForeignRecords(agent, did, collection, { maxPages = 40, stopBefore = null })`:
  empty collection → `{ records: [], capped: false, oldest: null }`; pages of
  100 (`listRecords`' default order, newest record key first) while a cursor
  exists and `pages < maxPages` (≈ 4000 records); `records` are the raw
  `value`s. After each page, with `stopBefore` set and a cursor left: when the
  page's last record's rkey is a TID whose time (`utils/connection.js#tidTime`,
  04/05) is before `stopBefore`, the cursor is dropped and the read ends there
  (every later record is older still: a forward sync from `connectedAt` needs
  nothing older). `capped = !!cursor` after the loop, so it is true only when
  the page cap stopped a read that still needed records (the store then never
  treats a day it may have seen in part as whole: 05's `partialReadFloor`).
  `oldest` = `{ at: tidTime(<last record's rkey>), value }` of the last record
  read, or null.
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
  `text = String(text || '').trim()`; empty throws `'empty post'`; rkey = TID;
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

- `searchActorsTypeahead(query, limit = 8, { onError })`: `q = (query || '').trim()`,
  empty → `[]` without a request (and no `onError`); `!ok` →
  `onError?.(new Error(\`HTTP ${status}\`))`, `[]`; a throw (offline, a bad
  body) → `onError?.(e)`, `[]`; actors mapped to
  `{ did, handle, displayName: displayName || '', avatar: avatar || '' }`.
  The pickers pass `onError` so "nobody matches" and "the search didn't
  answer" read differently (`hooks/useActorSearch.js`'s `failed`, with Try
  again); the sign-in field's suggestions ignore it.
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

- `loadBlockEdges(viewer, { onError })`: no AppView or viewer →
  `{ outgoing: ∅, incoming: ∅ }` without a request. Else always the one
  query `select=did,subject_did&or=(did.eq.<viewer>,subject_did.eq.<viewer>)`.
  For each row: `did === viewer && subject_did` → `outgoing.add(subject_did)`
  (you blocked them); else `subject_did === viewer && did` →
  `incoming.add(did)` (they blocked you). Error answer or throw →
  `onError?.(e)` and the empty edges.
- `loadBlockExclusion(viewer, extra, { localOutgoing = false, onError })`:
  start from the truthy `extra` (the store's own blocks); no AppView or viewer
  → that set. Else `loadBlockEdges(viewer, { onError })`; add every
  `incoming` DID, and every `outgoing` DID only when NOT `localOutgoing`. So
  `localOutgoing` drops the AppView's outgoing half (the store is
  authoritative for your own blocks once it has loaded them, and an AppView
  row can be stale after an Unblock); it no longer changes the query. A
  failed block read still answers `extra` and tells `onError`.
- **Blocks fail closed** (owner decision, spec.md "Blocks fail closed"). The
  caller's `blockedDids` and `localOutgoing` come from one place (the web's
  `hooks/useOwnRecords.js#ownBlockRead()`): the store's blocks, and
  `localOutgoing: true` only once the own-records state reads `known`
  (05's `ownRecordsState`: a load this session came back complete, or an
  offline snapshot with no load yet). After a failed first load the store
  holds no blocks, so the AppView's rows of who you blocked count. Every
  read below that leaves blocked accounts out treats a failed block read as
  a failed read (`onError`, its empty answer), never as "nobody is blocked".
- `loadRelationship(viewer, owner)`: `{ null, null }` when no AppView, a DID
  missing, or `viewer === owner`. Two HEAD counts in parallel
  (`did=viewer&subject_did=owner`, `did=owner&subject_did=viewer`):
  `(count || 0) > 0` each. NOTE: an error ANSWER has `count: null` → reads
  `false`, not unknown; only a thrown request returns the nulls.
- `excludeAuthors`: only when the set is non-empty:
  `did=not.in.(<dids joined by ','>)` (no quoting).
- **The feed view and its order (this branch, `sql/025`).** The three feeds
  read `trackerapp_feed_entries` (a public entry whose tracker is public now,
  or isn't indexed), always `backfill=eq.false`, newest first by
  `(indexed_at, uri)`: `order=indexed_at.desc,uri.desc` (`newestFirst`).
  Each item carries `cursor = feedCursor(row)` = `"<indexed_at>|<uri>"` (null
  without either); the next page passes the last item's `cursor` as
  `before`. `parseCursor(before)`: the part before the first `|` is `at`, the
  rest `uri`; a part holding `,` `(` `)` `"` or `\` (PostgREST logic syntax)
  is no part (`at` bad → no cursor at all; `uri` bad → `at` alone). With both:
  `indexed_at=lte.<at>&or=(indexed_at.lt.<at>,and(indexed_at.eq.<at>,uri.lt.<uri>))`;
  with `at` only (a bare `indexed_at` from an older caller):
  `indexed_at=lt.<at>`. In memory (merging Following's parts) the same order
  is `compareNewestFirst`: `Date.parse(indexed_at)` descending (unparsable
  = 0), then the raw `indexed_at` strings descending, then `uri` descending.
- `loadGlobalFeed({ viewerDid, blockedDids, localOutgoing = false, … })`: no
  AppView → `[]`. Exclusion first (`loadBlockExclusion(viewerDid,
  blockedDids, { localOutgoing })`); a failed block read →
  `onError?.(thatError)`, `[]`, no entry query. Query `select=*`,
  `backfill=eq.false`, the order and cursor above, `limit`, then the
  exclusion. Error → `onError?.(error)`, `[]`. Throw → `onError?.(e)`, `[]`.
- `loadFollowingFeed({ did, followees, blockedDids, localOutgoing = false, … })`
  → `{ items, followingCount, hasMore }`. `local` = the unique truthy
  `followees`. No AppView → `{ items: [], followingCount: local.length,
  hasMore: false }`. `known` = `local.length || null` (the count when a read
  fails: the local list's, else unknown, never 0). Exclusion over `did`; a
  failed block read → `onError`, `{ [], known, false }`, no entry query.
  Targets: `local` when non-empty, else `loadFollowingDids(did, { onError })`;
  a failed graph read → `onError`, `{ [], followingCount: null, false }`.
  Minus the exclusion set; none → `{ [], 0, false }`. Then `followingRows`:
  - up to `FOLLOW_CHUNK = 100` targets: one read, `select=*`,
    `backfill=eq.false`, `did=in.(targets)`, the order, `limit`, the cursor;
    `more` = a full page came back;
  - more targets: per part of 100, the KEYS only (`select=uri,indexed_at`,
    same filters, order, limit and cursor), all in parallel; any failure is
    the read's error. The keys are merged in `compareNewestFirst` order. A
    part that answered `limit` keys may hold older ones it didn't send, so the
    merged list is whole only down to the newest of those parts' last keys
    (`whole`). Then the page's own rows whole, `URI_CHUNK = 50` URIs a read
    (`uri=in.(…)`, `backfill=eq.false`), taking keys in order up to `whole`,
    at most two passes until `limit` rows (a row that left the feed between
    the two reads leaves a gap the next keys fill); `more` = some part sent
    `limit` keys, or keys are left that this page didn't take (never from how
    many rows came back). Rows sorted `compareNewestFirst`, the first `limit`.
  An error → `onError`, `{ [], followingCount: targets.length, false }`; a
  throw → `onError`, `{ [], known, false }`. Else `{ items:
  enrichEntries(rows), followingCount: targets.length, hasMore: !!more }`.
- `loadUserFeed({ did, viewerDid, blockedDids, localOutgoing = false, …, onError })`:
  no AppView or did → `[]`; exclusion over `viewerDid`, a failed block read →
  `onError`, `[]`; the profile on either side of a block → `[]` (no entry
  query); `select=*&did=eq.<did>&backfill=eq.false`, the order, cursor and
  `limit`; error or throw → `onError?.(e)`, `[]`.
- `loadUserWeek({ did, from, viewerDid, blockedDids, localOutgoing = false,
  limit = WEEK_ROWS (1000), onError })` (new, for a profile's tiles,
  13's `usePeopleWeek`) → `{ items, partial }`. No AppView, did or `from` →
  `{ [], false }`; exclusion as `loadUserFeed` (a failure → `onError`, the
  empty answer; `did` excluded → empty). One read: `select=uri,tracker_uri,
  entry_date,value,note,title,choice,fields,created_at,indexed_at`,
  `did=eq.`, `backfill=eq.false`, `entry_date=gte.<from>`,
  `order=entry_date.desc,uri.desc`, `limit`. Items `{ id: uri, uri,
  trackerUri: tracker_uri, date: entry_date, value, note: note || '', title:
  title || '', choice: choice || '', fields: fields || null, createdAt:
  created_at || indexed_at, indexedAt: indexed_at }` (no enrichment);
  `partial` when `limit` rows came back.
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
  fieldSchema: t.fields || null, fields: e.fields || e.record?.fields || null,
  name: t.name || 'a tracker', icon: t.icon || '', color: t.color || tr.color || '',
  unit: t.unit || tr.unit || '', scale: t.scale || tr.scale || 0,
  goal: tr.goal || null, rating: tr.rating || null,
  date: e.entry_date, value: e.value, title: e.title || '', note: e.note || '', choice: e.choice || '',
  startedAt: e.started_at || e.record?.startedAt || null, endedAt: e.ended_at || e.record?.endedAt || null,
  images: e.record?.images || [], createdAt: e.created_at || e.indexed_at, indexedAt: e.indexed_at,
  likeCount: likeCount[e.uri] || 0, likedByMe: !!likedByMe[e.uri], commentCount: commentCount[e.uri] || 0
  ```
  Order = the query's order (newest `indexed_at` first). `||` is JS
  truthiness: `0`, `''`, `false`, `null` all fall through (so a stored
  `scale: 0` falls to `tr.scale`).
- Pagination: the next page passes the last item's `cursor` (feedCursor) as
  `before`; each enriched item carries `cursor` beside the keys above.
- The four profile reads take `{ onError }` the same way (no AppView or did →
  their empty answer, no request, no `onError`):
  - `loadFollowingDids(did, { onError })`: `select=subject_did&did=eq.` → unique truthy; error or throw → `onError`, `[]`.
  - `loadFollowerDids(did, limit = 200, { onError })`: `select=did&subject_did=eq.&order=indexed_at.desc&limit=200` → unique truthy; error or throw → `onError`, `[]`.
  - `loadPublicTrackers(did, limit = 30, { onError })`: discovery view, `did=eq.`, `order=created_at.desc`, `limit=30`; error or throw → `onError`, `[]`.
  - `loadFollowCounts(did, { onError })`: two HEAD counts in parallel;
    either answer's error → `onError?.(followers.error || following.error)`
    (once), and the result is still `{ followers: count || 0, following: count || 0 }`;
    throw → `onError`, zeros. The caller, not the service, decides not to
    print a count that came back with an error.
- `loadEngagement(subject, viewer, blocked, { localOutgoing = false, onError })`:
  no AppView/subject → `{ likeCount: 0, likedByMe: false, comments: [] }`.
  Exclusion and the two reads in parallel: likes `select=did&subject=eq.`;
  comments
  `select=uri,did,handle,text,created_at,indexed_at&visibility=eq.public&subject=eq.&order=indexed_at.asc`.
  The first failure among the block read, the likes answer and the comments
  answer (in that order of hearing) → `onError?.(it)` once and the zero
  answer, so a thread says it couldn't load instead of reading as nobody
  having answered. A throw → `onError`, the zero answer. Else excluded DIDs
  dropped from both; `likedByMe = !!viewer && likes.some(did === viewer)`;
  `comments: [{ uri, did, handle, text, createdAt: created_at || indexed_at }]`.

#### 2.8.8 `challengeService`

Every call returns, never throws. `answered` = the AppView replied; `failed` = it errored.

- `loadChallengeStandings(uri, { limit = 200 })`: dark → `{ rows: [], answered: false, failed: false }`;
  error or non-array → `{ rows: [], answered: false, failed: true }`; else
  the raw rows `{ participant_did, participant_handle, total, days_logged, rank_by }`
  (scaled ints for number; seconds for time), leaders first since this branch:
  `order=score.desc.nullslast,participant_did.asc` (`score`, sql/025, is
  `days_logged` for a streak board, else `total`), so a board past `limit`
  keeps its top rows. The caller still ranks the rows itself by `rank_by`.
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
- `loadLevel(did, { onError })`: no AppView or did → `null`, no request;
  `did=eq.` maybeSingle; error or throw → `onError?.(e)`, `null`; no row →
  `null` (no level yet, no `onError`).
- `loadLevels(dids)`: unique truthy; `did=in.(…)`; Map by `row.did`; failure → empty Map (no `onError`).
- `loadLeaderboard({ limit = 50, onError })`: `order=xp.desc&limit`; mapped,
  filtered `xp > 0`; error or throw → `onError?.(e)`, `[]`, so the
  leaderboard can tell "couldn't load" from "not running yet". (The comment
  promises a DID tiebreak; the query has none. Keep the query.)
- XP weights live in the SQL view (parity with `utils/leveling.js#XP`):
  manual entries ×12, auto ×3, active days ×4, manual milestones ×30,
  trackers ×20, folders ×8, challenges created ×50, joined ×30, follows ×6,
  likes ×2, referrals ×100; time/list/dataset/game entries collapse per
  `(tracker, date)`; `backfill = true` never scores.

#### 2.8.11 `notificationService`

`loadNotificationsResult(did, limit = 50, blocked = [], { localOutgoing })`:
no AppView/did → `{ ok: false, items: [] }`. In parallel the query
(`select=*&recipient_did=eq.&order=indexed_at.desc&limit`) and
`loadBlockExclusion(did, blocked, { localOutgoing, onError })`. Query error
OR a failed block read → `{ ok: false, items: [] }` (it can't say whom to
leave out, so the caller keeps what it already shows); else
`{ ok: true, items: rows minus those whose actor_did is excluded }` (only
filtered when the set is non-empty). Throw → `{ ok: false, items: [] }`.
`localOutgoing` defaults on the web to `ownRecordsNow() === 'known'` (the
service reads the store); the Swift service takes it as a parameter and
`NotificationStore` passes the own-records state (§3.8). The store's call
(`state/notificationStore.js`) passes only `blockedDids()`, so it gets that
default. `loadNotifications` passes no options either. Read-state is
client-side (store spec).

#### 2.8.12 `referralService`

- `referralTier(count)`: the last tier whose `min <= count` (tiers ascending), else `null`.
- `nextReferralReward(count)`: `< 3` → `{ at: 3, reward: 'all premium color schemes' }`;
  `< 10` → `{ at: 10, reward: 'supporter perks, free' }`; else `null`.
  (The invites page must not print these: `scripts/check-referrals.mjs` "honesty".)
- `referralPerks(count)`: `c = Math.max(0, Number(count) || 0)`;
  `{ count: c, xp: c * 100, premiumSchemes: c >= 3, supporter: c >= 10, tier: referralTier(c) }`.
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
  and stripped from the address bar; no param → the stored one. iOS: the same
  on an incoming universal/custom URL with `?ref=` (before sign-in);
  `getPendingRef()` / `clearPendingRef()` over `KeyValueStore`.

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
  `plan`, `user_did: session?.did || ''`, `user_handle: session?.handle || ''`
  (a null/undefined field is omitted); the browser follows the 303 to Stripe.
- `openBillingPortal(oauthClient)`: form POST
  `${backend}/api/stripe/create-portal-session` with `session_token`; throws
  `'Not signed in.'` without a token; both throw
  `'Support is not configured (VITE_BACKEND_URL).'` without a backend.
- `fetchSupportInfo`: unknown = `{ ok: false, supporter: null, stripeConfigured: null }`
  for: no backend/token, a thrown fetch, `!res.ok` (incl. 503), a non-JSON or
  non-object body, `success === false`. Else
  `{ ok: true, supporter: data.supporter || null, stripeConfigured: typeof boolean ? it : null }`.
- `readSupporterSet(dids)`: unique strings that are truthy; NO AppView → `null`
  (checked before the empty-list case); none → empty Set; error/throw → `null`.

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
`hasPendingReload`, `reloadForUpdate`, `init` have no port.

### 2.11 Stripe and Patreon on iOS

App Store Review Guideline 3.1.1 requires in-app purchase for digital perks
(the supporter badge, "advanced features"), so the iOS build should not offer
Stripe Checkout as is (screens spec 13 §12.7 hides Monthly/Yearly/Patreon and
names StoreKit 2 as the long-term answer). What ports cleanly now:
`fetchSupportInfo` (`GET /api/stripe/status`) to show an existing supporter's
badge and status read-only, and the public `readSupporterSet`. If the owner
decides to link out (where the storefront allows it), the native client
cannot submit an HTML form: POST the form body with redirects disabled and
open the 303 `Location` (Checkout or portal URL) in Safari; the success and
cancel URLs land on the WEB app's `/settings`, so a return into the app needs
a backend parameter (open question).

---

## 3. Swift mapping

TrackerKit compiles and tests on Linux: Foundation, FoundationNetworking
(`URLSession` on Linux), Observation. No CryptoKit (SHA-256 comes from the
pure-Swift helper in the utils spec), no AuthenticationServices, no Security
(Keychain), no UserNotifications. Those live in the app target behind the
protocols below.

### 3.1 File layout

```
ios/Packages/TrackerKit/Sources/TrackerKit/
  Net/
    AppConfig.swift              AppConfig (backend, Supabase, web origin, Patreon, callback URL)
    JSEncoding.swift             encodeURIComponent, form (URLSearchParams) encoding, QueryValue
    HTTPTransport.swift          HTTPRequest/HTTPResponse, HTTPTransport protocol, URLSessionTransport
    MockTransport.swift          (in TrackerKitTesting or Tests/Support) scripted responses + request log
    XRPCError.swift              XRPCError (status/code/message), isRecordNotFound, isTransientStatus
    JSONBody.swift               JSONValue <-> Data helpers, lenient number/ISO-date accessors
    BFF/
      BFFClient.swift            actor: token, session, status, initialize/revalidate/signIn/signOut,
                                 proxyCall, readSpace, groupHost, uploadBlob, status stream, the call deadlines
      BFFModels.swift            BFFSessionInfo, BFFCapabilities, AuthStatus, SignInReason, InitializeResult,
                                 SignInAttempt, SessionResponse (Decodable), SpaceReadResult, SpaceReadRecord,
                                 SpaceReadFailure, SpaceRecordKey, GroupHostMethod
      SessionTokenStore.swift    protocol + InMemorySessionTokenStore
      WebAuthenticator.swift     protocol (implemented in the app with ASWebAuthenticationSession)
      AuthSession.swift          @MainActor @Observable: the useAuth.js state the UI observes
      RepoAgent.swift            protocol RepoAgent (the primitives) + typed extensions (repo/space/memberspace/bsky)
      XRPCAgent.swift            struct XRPCAgent: RepoAgent over BFFClient
      AtprotoOutputs.swift       GetRecordOutput, ListRecordsOutput, WriteOutput, DescribeRepoOutput,
                                 SpaceListRecordsOutput, SpaceMember
    AppView/
      PostgRESTQuery.swift       query builder value type (select/eq/gt/gte/lt/lte/ilike/in/not/or/order/limit/maybeSingle/head count)
      AppViewClient.swift        executes queries; PostgRESTResponse, PostgRESTError; one attempt, 15 s deadline
    Public/
      HostSettings.swift         AppView URL + PLC URL overrides (KeyValueStore keys)
      PublicAppView.swift        buildXrpcUrl + GET helpers against the Bluesky AppView
      IdentityResolver.swift     didResolver.js + plcDirectoryService.js (actor: the handle cache)
  Services/
    TrackerCollections.swift     NS, TrackerCollections, trackerSubstrates
    TrackerService.swift         trackerService.js (loaders, singletons, direct writes, sorts, projectPercent)
    ProjectWriteChain.swift      actor serializing mutateProject
    SpaceService.swift           spaceService.js (+ SpaceSupportCache, SpaceReadNotes, ParticipantReadShare,
                                 the hosted-group parts, SpaceReadFailureKind)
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
    SupporterService.swift       supporterService.js (status + strict set + optional link-out URLs)
    LiveStoreServices.swift      StoreServices conformance (02-store §3.3) built from the above
  Util/Reminders/
    ReminderMath.swift           push-schedule.js pure maths (or a thin wrapper over the check-in model's)
    LocalReminderPlanner.swift   the plan the app hands to UNUserNotificationCenter
  Util/AppVersion.swift          getVersionInfo port (values injected by the app)

ios/Tracker/                      (app target, Apple-only)
  Platform/Auth/ASWebAuthenticator.swift   WebAuthenticator over ASWebAuthenticationSession
  Platform/Auth/KeychainTokenStore.swift   SessionTokenStore over the Keychain
  Platform/ReminderCenter.swift            UNUserNotificationCenter scheduler + delegate (shared with 02-store)
  Platform/SupportLinks.swift              optional Stripe link-out (owner decision)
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
  public var patreonURL: URL?          // VITE_PATREON_URL
  public var oauthCallbackURL: URL     // default URL(string: "to.atpota.tracker://oauth/callback")!; must be in the backend's NATIVE_REDIRECT_URIS
  public var supabaseSchema: String = "trackerapp"
  public init(backendURL: URL?, supabaseURL: URL?, supabaseAnonKey: String?, webAppURL: URL?, patreonURL: URL?, oauthCallbackURL: URL)
  public var appViewConfigured: Bool { supabaseURL != nil && !(supabaseAnonKey ?? "").isEmpty }
  public var callbackScheme: String { oauthCallbackURL.scheme! }
}
```

App: Info.plist keys `TrackerBackendURL`, `TrackerSupabaseURL`,
`TrackerSupabaseAnonKey`, `TrackerWebAppURL`, `TrackerPatreonURL`,
`TrackerOAuthCallbackURL`, `TrackerCommit`, `TrackerBuildTimestamp`, set from
per-environment `.xcconfig` files. Empty strings read as nil.

### 3.3 Net primitives

```swift
// JSEncoding.swift
public enum QueryValue: Sendable, Equatable { case string(String), int(Int), bool(Bool), list([String]) }
public typealias QueryItems = [(String, QueryValue?)]          // ordered; nil = dropped (JS v != null)
public enum JSEncoding {
  public static func encodeURIComponent(_ s: String) -> String  // unreserved A-Za-z0-9 -_.!~*'()
  public static func formComponent(_ s: String) -> String       // URLSearchParams: A-Za-z0-9 *-._ kept, " " → "+"
  public static func formQuery(_ items: QueryItems) -> String   // "k=v&k2=v2" (list → comma-joined, bool → "true"/"false")
  public static func formQuery(pairs: [(String, String)]) -> String
}

// HTTPTransport.swift
public enum HTTPMethod: String, Sendable { case GET, POST, HEAD }
public struct HTTPRequest: Sendable {
  public var method: HTTPMethod
  public var url: URL
  public var headers: [String: String] = [:]
  public var body: Data? = nil
  public var timeout: TimeInterval? = nil       // a whole-call deadline (headers AND body): 8 s session check,
                                                // 30 s proxy, 45 s space read and group host, 120 s upload and clearRecords
  public var followRedirects: Bool = true       // false only for the Stripe link-out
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

// XRPCError.swift  (the shape 02-store §3.3 expects; 00 §3.5 binds it)
public struct XRPCError: Error, Sendable, Hashable, CustomStringConvertible {
  public var status: Int?      // nil = no response, a timeout, or "Not authenticated"
  public var code: String?     // backend code verbatim ("SpaceRefused", "GroupRefused", "TIMEOUT", …)
  public var message: String
  public var refused: String?  // a refusal's code (§2.3), nil otherwise
  public var bodyless: Bool    // no JSON answer of the backend's own (§2.3)
  public init(status: Int?, code: String?, message: String, refused: String? = nil, bodyless: Bool = false)
  public static let notAuthenticated = XRPCError(status: nil, code: nil, message: "Not authenticated")
  public static let timeout = XRPCError(status: nil, code: "TIMEOUT", message: "The server didn’t answer in time.")
  public var isRecordNotFound: Bool   // code == "RecordNotFound" || status == 404 || message ~ /could not locate record/i
  public var description: String { message }
}
public func isTransientStatus(_ s: Int) -> Bool   // s >= 500 || s == 408 || s == 429
```

### 3.4 The BFF client and auth

```swift
public enum SignInReason: String, Sendable, Codable { case expired, reauth }
/// /oauth/session's `capabilities`, normalized (§1.1 normalizeCapabilities, §2.4.3). Equality is the web's
/// JSON.stringify comparison: AuthSession re-asks the spaces store when a new answer differs.
public struct BFFCapabilities: Codable, Sendable, Hashable {
  public struct SpaceTypes: Codable, Sendable, Hashable { public var personal = false, group = false, hostedGroup = false
                                                          public init() {} }
  public var spaces = false
  public var spaceTypes = SpaceTypes()
  public var spacesEnv = false
  public var spacesRefused = false
  public var groups = false
  public var spacesWildcard = false
  public var groupHosts: [String] = []        // /^[a-z0-9.-]+$/i, at most 8
  public var scopeUnknown = false             // encoded only when true; never written to the profile cache
  public init()
  public static func normalized(_ raw: JSONValue?) -> BFFCapabilities   // normalizeCapabilities: lenient, never throws
}
public struct BFFSessionInfo: Codable, Sendable, Equatable {
  public var did: String; public var sub: String
  public var handle: String?; public var displayName: String?; public var avatar: String?
}
public struct AuthStatus: Sendable, Equatable {
  public var offline: Bool; public var needsSignIn: Bool; public var signInReason: SignInReason?; public var session: BFFSessionInfo?
  public var capabilities: BFFCapabilities                          // getStatus() carries it since this branch
}
public struct InitializeResult: Sendable, Equatable { public var authenticated: Bool; public var session: BFFSessionInfo?; public var offline: Bool? }
/// One sign-in the app started (the web's `?signin=` nonce, held in memory instead of storage). Opaque outside TrackerKit.
public struct SignInAttempt: Sendable, Equatable { let id: String }   // 32 lowercase hex from SystemRandomNumberGenerator
/// The GET /oauth/session body (fields beyond these are ignored).
struct SessionResponse: Decodable {
  var success: Bool?; var authenticated: Bool?; var oauthSessionMissing: Bool?; var code: String?; var error: String?
  var capabilities: JSONValue?                                      // read through BFFCapabilities.normalized
  var user: User?; struct User: Decodable { var did: String; var handle: String?; var displayName: String?; var avatar: String? }
}

public protocol SessionTokenStore: Sendable {
  func token(for did: String) -> String?            // tracker-backend-session-<did>
  func setToken(_ token: String, for did: String)   // writes the token AND the active pointer
  func clearToken(for did: String?)                 // removes that token (when did) AND the active pointer
  func activeDid() -> String?                       // tracker-backend-did
}

public actor BFFClient {
  public init(config: AppConfig, transport: any HTTPTransport, tokens: any SessionTokenStore,
              kv: any KeyValueStore,                         // profile cache: tracker-backend-profile-<did>
              isKnownOffline: @escaping @Sendable () -> Bool) // NWPathMonitor says unsatisfied (navigator.onLine === false)

  public private(set) var sessionToken: String?
  public private(set) var userDid: String?
  public private(set) var session: BFFSessionInfo?
  public private(set) var capabilities: BFFCapabilities          // _capabilitiesFrom's rule (§2.2): a scopeUnknown answer keeps
                                                                  // what this process confirmed for the DID, else the cached copy
  public private(set) var authError: String?                      // the failed sign-in's code
  public private(set) var authErrorDescription: String?           // its description, only beside a code
  public private(set) var offline: Bool
  public private(set) var needsSignIn: Bool
  public private(set) var signInReason: SignInReason?

  public nonisolated let statusUpdates: AsyncStream<AuthStatus>   // onChange / _emit
  public func status() -> AuthStatus                              // getStatus

  public func initialize() async -> InitializeResult                       // §2.2 steps 1, 3–9 (launch; reads no URL)
  func restoreEarly() -> (session: BFFSessionInfo, capabilities: BFFCapabilities)?   // internal: AuthSession.start step 2 (below);
                                                                           // the saved token and the cached profile, no request
  func beginSignIn() -> SignInAttempt                                      // internal: the attempt in flight (replaces any earlier one; memory only)
  func abandonSignIn(_ attempt: SignInAttempt)                             // internal: cancel or a failed resolveAuthURL; no-op for another attempt
  func completeSignIn(callbackURL: URL, attempt: SignInAttempt) async -> InitializeResult
      // internal: §2.5 "Only the app's own sign-in completes one". attempt == the one in flight →
      // spend it (none in flight afterwards); then, when scheme/host/path == config.oauthCallbackURL's,
      // §2.2 step 2 (error / error_description → authError, authErrorDescription; session + did → setToken)
      // and steps 3–9. A stale or unknown
      // attempt, or a URL that is not the callback: drop the URL unread (no token, authError unchanged,
      // no request) and return the state as it stands:
      // InitializeResult(authenticated: sessionToken != nil && session != nil, session: session, offline: offline).
  public func revalidate() async -> AuthStatus                             // single-flight (a stored Task)
  public func loginURL(handle: String) throws -> URL                       // ${backend}/oauth/login?handle=&redirect_uri=<oauthCallbackURL>
  public func resolveAuthURL(handle: String) async throws -> URL           // the same with Accept: application/json → authUrl (§2.5)
  public func signOut() async

  public func proxyCall(_ method: HTTPMethod, _ nsid: String, params: QueryItems = [],
                        body: JSONObject? = nil, atprotoProxy: String? = nil,
                        timeout: TimeInterval = BFFClient.proxyTimeout) async throws -> JSONValue
  public func readSpace(space: String, collections: [String], dids: [String]? = nil,
                        record: SpaceRecordKey? = nil) async throws -> SpaceReadResult      // a refusal throws (§2.3)
  public func groupHost(_ method: GroupHostMethod, params: JSONObject = [:]) async throws -> JSONValue   // data, or [:] when null
  public func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue   // returns data (`{ blob }`)
  public static let sessionCheckTimeout: TimeInterval = 8, proxyTimeout: TimeInterval = 30,
                    spaceReadTimeout: TimeInterval = 45, uploadTimeout: TimeInterval = 120,
                    clearRecordsTimeout: TimeInterval = 120

  public nonisolated var agent: XRPCAgent { get }
}
```

Implementation notes (all §2.2/§2.3 rules hold verbatim):
- `failure(status:body:fallback:)` reproduces `_failure` (the `authenticated:
  false` tag, the two sign-in codes, `bodyless`) and calls the sign-in setter
  (which yields on `statusUpdates` only on a change). A 503 never touches the
  sign-in state.
- Deadlines: every call except the session check runs inside one deadline
  that covers the request and the whole body (the web's `fetchJson`): race
  `transport.send` against `Task.sleep(for:)` in a task group and cancel the
  loser; set `HTTPRequest.timeout` to the same value so `URLSession` doesn't
  stop first with another error, and map a `URLError.timedOut` to the same
  outcome. Past it, throw `XRPCError.timeout` (status nil, code `"TIMEOUT"`),
  which the store retries. `/oauth/session` keeps its 8 s abort and the
  offline path (§2.2 step 6).
- `proxyCall` GET: `URL = backend + "/oauth/proxy" + ("?" + JSEncoding.formQuery(params) when non-empty)`,
  headers `Authorization`, `X-XRPC-Method`, optional `X-Atproto-Proxy`; POST:
  `Content-Type: application/json`, body `body ?? [:]`. Decode the reply as
  JSON (non-JSON → `[:]`, `bodyless`); `!(200..<300) || success == false` →
  throw the failure; else `noteSuccess()` (clears `.reauth`; when offline,
  starts a detached `revalidate()`), return `data["data"] ?? .null`.
- `readSpace`: `POST backend + "/spaces/read"`, JSON `{ space, collections,
  dids? (only when given), record? (only when given) }`, within 45 s. A
  failure as above (fallback `Space read failed (<status>)`); then
  `data.refused` (a non-empty string) → throw `XRPCError(status: 200, code:
  "SpaceRefused", message: "Space read refused", refused: <code>)`; `data` not
  an object or without a `records` array → `XRPCError(status: 200, code:
  "SpaceReadMalformed", message: "Space read gave no records")`; else
  `noteSuccess()` and decode `SpaceReadResult` leniently (below).
- `groupHost`: `POST backend + "/groups/host"`, JSON `{ method, params }`,
  within 45 s; fallback `Group host call failed (<status>)`; `data.refused` →
  `XRPCError(status: 200, code: "GroupRefused", message: "Group host
  refused", refused: <code>)`; else `noteSuccess()` and `data ?? [:]`.
- `uploadBlob`: `{ blob: bytes.base64EncodedString(), encoding: encoding ?? "application/octet-stream" }`, within 120 s.
- `signOut`: best-effort POST `/oauth/logout`, then local clears and yield.
- Single-flight `revalidate`: store `Task<AuthStatus, Never>?`; callers await
  the same task; clear it when done.
- The attempt in flight is one `SignInAttempt?` on the actor, never written to
  `KeyValueStore` or the Keychain: a sign-in the app did not start in this
  process cannot complete. `signOut` clears it too. Tests reach the internal
  methods with `@testable import TrackerKit`.

```swift
// BFFModels.swift (space reads and group hosts)
public struct SpaceRecordKey: Sendable, Hashable, Codable { public var did: String; public var collection: String; public var rkey: String
                                                            public init(did: String, collection: String, rkey: String) }
public struct SpaceReadRecord: Sendable, Hashable, Codable {
  public var uri: String; public var did: String; public var collection: String; public var rkey: String
  public var cid: String?; public var value: JSONObject?
}
public struct SpaceReadFailure: Sendable, Hashable, Codable {
  public var did: String?; public var code: String?; public var collections: [String]?   // codes kept verbatim, known or not
}
public struct SpaceReadResult: Sendable, Hashable, Codable {
  public var space: String?
  public var records: [SpaceReadRecord]
  public var writers: [String]            // the backend's `writers` (was `members` before this branch)
  public var partial: Bool                // as sent; SpaceService.readAcrossMembers makes it agree with the rest
  public var truncated: Bool
  public var writersTruncated: Bool
  public var failures: [SpaceReadFailure] // non-object entries dropped while decoding
}
public enum GroupHostMethod: String, Sendable { case getActorGroups, getGroup, createSpace }
```

Decoding is lenient, as the JS reads it: a missing array is `[]`, a missing
boolean `false`, a record without a `value` object keeps `value == nil`.

```swift
public protocol WebAuthenticator: Sendable {
  /// Present the system web auth sheet and return the callback URL. Throws WebAuthError.cancelled on user cancel.
  /// The URL returned is the one the completion handler of the session started by THIS call delivered, and only that:
  /// an implementation never resumes the call from any other source (no shared continuation an onOpenURL path could reach).
  @MainActor func authenticate(url: URL, callbackScheme: String) async throws -> URL
}
public enum WebAuthError: Error, Sendable, Equatable { case cancelled, failed(String) }

@MainActor @Observable
public final class AuthSession {     // hooks/useAuth.js
  public private(set) var isReady = false
  public private(set) var isAuthenticated = false
  public private(set) var session: BFFSessionInfo?
  public private(set) var authError: String?
  public private(set) var authErrorDescription: String?    // beside authError, for 11's signInErrorWords(code, description)
  public private(set) var offline = false
  public private(set) var needsSignIn = false
  public private(set) var signInReason: SignInReason?
  public private(set) var capabilities: BFFCapabilities?   // nil signed out; what this session's sign-in covers (§2.4.3)
  public var hadSession: Bool { get }                       // kv "tracker-had-session" == "1"
  public let client: BFFClient
  public init(client: BFFClient, web: any WebAuthenticator, kv: any KeyValueStore, coordinator: any SignOutCoordinator)
  public func start() async                                 // ensureInit + watchClient + the early sign-in (below)
  public var signedOut: Bool { isReady && !isAuthenticated } // useSignedOut: false while the session resolves (11 §2.15)
  public private(set) var returnTo: String?                 // the page a completed sign-in lands on; see the note below
  public func takeReturnTo() -> String?                     // the router reads it once after a sign-in; nil afterwards
  public func login(_ handle: String, returnTo: String? = nil) async   // the only way a sign-in completes (§2.5): a login in flight → return;
                                                            // attempt = client.beginSignIn() → resolveAuthURL → web.authenticate →
                                                            // client.completeSignIn(callbackURL: <that call's URL>, attempt:);
                                                            // cancel → client.abandonSignIn(attempt), authError = "access_denied"
                                                            // (no public API takes a callback URL)
  public func logout(discardClock: Bool = false) async -> SignOutResult   // signOutEverywhere (store spec owns the coordinator steps)
  public func revalidate() async
  public func connectivityRestored()                        // window 'online' → revalidate when offline
  public func didBecomeActive()                             // visibilitychange 'visible' → revalidate when offline
}
public protocol SignOutCoordinator: Sendable {
  @MainActor func settleLocalClock() -> Bool                // store
  @MainActor func resetAfterSignOut() async                 // resetTrackers(forgetSnapshot) + resetSpaces(forgetCache) + device.settleSignOut (reminders removed)
  @MainActor func spacesNeedRefresh()                       // refreshSpaces: after leaving offline, or when the capabilities changed
  @MainActor func holdLoadsUntilAnswered() -> @MainActor (Bool) -> Void   // 02's holdLoadsUntil: no load reads or writes until
                                                            // the returned closure is called with the session's answer
  @MainActor func resetAfterEarlySignIn() async             // the early sign-in was wrong: resetTrackers() + resetSpaces(), caches kept
}
public struct SignOutResult: Sendable, Equatable { public var ok: Bool; public var reason: String? }   // reason "clock"
```

The 60 s discard-clock confirmation window and its toast text are the
store/screens spec's (`useAuth.js#signOutEverywhere`); `AuthSession.logout`
follows it exactly.

**`start()`** (`useAuth.js#ensureInit`, `watchClient`, `signInEarly`,
`settleEarly`, from this branch's store hardening):
1. Watch `client.statusUpdates`. While authenticated, each status replaces
   `offline`, `needsSignIn`, `signInReason`, `session` (kept when the status
   has none) and `capabilities`; when this one left offline, or its
   capabilities differ from the ones held (`!=`, the web's `JSON.stringify`
   compare), call `coordinator.spacesNeedRefresh()`.
2. **The early sign-in.** A device signed in before is taken as signed in at
   once, on the profile and capabilities it last confirmed, while
   `/oauth/session` answers, so the snapshot paints first. Only when there is
   a saved token for the active DID, the path monitor isn't unsatisfied, the
   client holds no session yet, and the profile cache has a `session` whose
   `did` is that DID (`BFFClient.restoreEarly() -> (session, capabilities)?`,
   internal: it restores the token and sets the client's capabilities to the
   cached copy, normalized, with no request). Then: `hold =
   coordinator.holdLoadsUntilAnswered()`; `isReady = true`, `isAuthenticated
   = true`, that `session` and `capabilities`, `authError = nil`, every flag
   false. (The web also skips it for a sign-in coming back; on iOS the launch
   reads no URL, so that case doesn't arise.)
3. `await client.initialize()`; `rememberSession(authenticated)`; apply the
   result: `isReady`, `isAuthenticated`, `session`, `authError`,
   `authErrorDescription`, and `offline`, `needsSignIn`, `signInReason` and
   `capabilities` only when authenticated (else false/nil).
4. After an early sign-in: `hold(authenticated)`. Not authenticated (the
   session was over) → `await coordinator.resetAfterEarlySignIn()`.
   Authenticated with capabilities that differ from the early ones →
   `coordinator.spacesNeedRefresh()` (the spaces store probed on the
   cached ones).
5. A throw from `initialize` (it shouldn't) reads as signed out with
   `authError = error.message`, and releases an early hold with `false`.

`login(_:returnTo:)` is the web's `login(handle, { redirectPath })` (11 §11:
`auth.login(cleanHandle(handle), returnTo:)`; the sign-in prompt calls it
with no `returnTo`). `returnTo` is the page to land on, in `returnPathFor`
form; one that fails `signIn`'s same-origin path rule (`/^\/(?!\/)/`, §2.2)
is taken as nil. It is held in memory beside the attempt and never sent to
the backend, so nothing round-trips through the callback (§2.5 item 4). When
that attempt completes signed in it becomes `returnTo`, which the app's
router takes once (`takeReturnTo()`) and lands on; a cancel, a failed
`resolveAuthURL`, a dropped URL or a sign-out clears it. `signedOut` is what
the public pages and the gate read (11 §2.15): never infer signed out from
the store being idle, since signed out the store never starts (02 §3.9).

App target:

```swift
@MainActor final class ASWebAuthenticator: NSObject, WebAuthenticator, ASWebAuthenticationPresentationContextProviding {
  // @MainActor: the session and its presentation anchor are main-actor UI objects, and the
  // isolation makes the class Sendable (WebAuthenticator: Sendable) under Swift 6.
  // Keep a strong reference to the running ASWebAuthenticationSession until it completes.
  // ASWebAuthenticationSession(url:, callback: .customScheme(scheme), completionHandler:); the
  // completion handler resumes this call's continuation and nothing else does (§2.5).
  // prefersEphemeralWebBrowserSession = false; presentationContextProvider = key window
  // ASWebAuthenticationSessionError.canceledLogin → WebAuthError.cancelled
}
final class KeychainTokenStore: SessionTokenStore {
  // kSecClassGenericPassword, service "to.atpota.tracker.bff-session", account = did; the active DID under account "active"
  // kSecAttrAccessibleAfterFirstUnlock (App Intents and background refresh can read it while locked)
  // access group shared with any extension that makes authed calls (widgets / intents extension)
}
```

### 3.5 XRPC agent

```swift
public protocol RepoAgent: Sendable {
  func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue   // GET via proxy
  func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON   // 00 C-33
  func procedure(_ nsid: String, input: JSONObject, timeout: TimeInterval?) async throws -> JSONValue     // POST via proxy; nil = 30 s
  func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue                       // { blob }
}
public extension RepoAgent {
  func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue { try await procedure(nsid, input: input, timeout: nil) }
}
public struct XRPCAgent: RepoAgent { let client: BFFClient }

public struct WriteOutput: Sendable, Equatable { public var uri: String?; public var cid: String? }
public struct GetRecordOutput: Sendable, Equatable { public var uri: String?; public var cid: String?; public var value: JSONObject? }
public struct ListedRecord: Sendable, Equatable { public var uri: String; public var cid: String?; public var value: JSONObject }
public struct ListRecordsOutput: Sendable, Equatable { public var records: [ListedRecord]; public var cursor: String? }
public struct SpaceListedRecord: Sendable, Equatable { public var collection: String?; public var rkey: String; public var cid: String?; public var value: JSONValue? }
public struct SpaceListRecordsOutput: Sendable, Equatable { public var records: [SpaceListedRecord]; public var cursor: String? }

public extension RepoAgent {
  // com.atproto.repo
  func createRecord(_ input: JSONObject) async throws -> WriteOutput
  func putRecord(repo: String, collection: String, rkey: String, record: JSONObject) async throws -> WriteOutput
  func deleteRecord(repo: String, collection: String, rkey: String) async throws
  func getRecord(repo: String, collection: String, rkey: String) async throws -> GetRecordOutput
  func listRecords(repo: String, collection: String, limit: Int = 100, cursor: String? = nil) async throws -> ListRecordsOutput
  func describeRepo(repo: String) async throws -> [String]?          // collections
  // com.atproto.space (the Oct 29 alpha): your own repo in a space, and the spaces you own
  func spacePutRecord(space: String, repo: String, collection: String, rkey: String, record: JSONObject) async throws -> JSONObject?
  func spaceDeleteRecord(space: String, repo: String, collection: String, rkey: String) async throws
  func spaceGetRecord(space: String, repo: String, collection: String, rkey: String) async throws -> JSONObject?
  func spaceListRecords(space: String, repo: String, collection: String, limit: Int = 1000, cursor: String? = nil) async throws -> SpaceListRecordsOutput
  func spaceClearRecords(space: String, repo: String) async throws  // procedure(…, timeout: BFFClient.clearRecordsTimeout)
  func listSpaces(spaceType: String, did: String? = nil, limit: Int = 100, cursor: String? = nil) async throws -> (uris: [String], cursor: String?)
  func createSpace(spaceType: String, skey: String? = nil, policy: JSONObject) async throws -> String?   // data.uri
  func updateSpace(space: String, policy: JSONObject) async throws
  func deleteSpace(space: String) async throws
  func getSpace(space: String) async throws -> JSONObject?           // { uri, policy }, the owner only
  // com.atproto.memberspace (an app-made group you own)
  func putMember(space: String, did: String, read: Bool, write: Bool) async throws
  func removeMember(space: String, did: String) async throws
  func listMembers(space: String, limit: Int = 100, cursor: String? = nil) async throws -> (members: [SpaceMember], cursor: String?)
  // app.bsky (through the proxy, X-Atproto-Proxy did:web:api.bsky.app#bsky_appview)
  func getProfileViaProxy(actor: String) async throws -> JSONObject
}
public struct SpaceMember: Sendable, Equatable, Codable { public var did: String; public var read: Bool; public var write: Bool }
```

There is no `com.atproto.simplespace` extension and nothing that reaches
`getDelegationToken`, `getSpaceCredential`, `getServiceAuth` or any method the
proxy refuses (§2.4.5): the port must not add them. `listSpaces` always names
its `spaceType` (the proxy refuses an unfiltered call).

Test double: `FakeRepoAgent` (an in-memory repo per collection with TID-ish
ordering and cursors, scripted errors, an in-memory space repo per space that
refuses an unfiltered `listSpaces` as typed grants do) in the test support
target.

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
  public func execute(_ q: PostgRESTQuery) async -> PostgRESTResponse    // never throws; ONE attempt within 15 s (body included), §2.6
}
```

Services hold `AppViewClient?`; `nil` is the dark AppView.

### 3.7 Public hosts and identity

```swift
public struct HostSettings: Sendable {        // appViewService.js + plcDirectoryService.js
  public static let defaultAppView = "https://public.api.bsky.app"
  public static let defaultPLC = "https://plc.directory"
  public static let appViewKey = "tracker-appview-url"
  public static let plcKey = "tracker-plc-directory-url"
  public static let appViewProxyHeader = "did:web:api.bsky.app#bsky_appview"
  public init(kv: any KeyValueStore)
  public func appViewURL() -> String
  public func setAppViewURL(_ url: String?)
  public func plcDirectoryURL() -> String
  public func setPLCDirectoryURL(_ url: String?)
  public func xrpcURL(_ method: String, _ params: QueryItems = []) -> URL      // buildXrpcUrl
  public func plcURL(did: String, subPath: String = "") -> URL                 // buildPlcDirectoryUrl
}
public struct PublicAppView: Sendable {
  public init(hosts: HostSettings, transport: any HTTPTransport)
  public func get(_ method: String, _ params: QueryItems) async throws -> (status: Int, json: JSONValue?)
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
```

### 3.8 Services

All are `Sendable` structs (no mutable state) except where an actor is named.

```swift
// TrackerCollections.swift
public enum TrackerNS { public static let ns = "to.atpota.tracker" }
public enum TrackerCollections {
  public static let number = "to.atpota.tracker.number"   // …every key of §2.8.1, one static let each
  public static func collection(for s: Substrate) -> String
  public static let substrates: [Substrate] = [.number, .time, .list, .dataset, .game, .project]
}
public func buildAtUri(did: String, collection: String, rkey: String) -> String
public func todayLocalDate(_ date: Date = Date(), calendar: Calendar = .current) -> String

// TrackerService.swift
public struct TrackerService: Sendable {
  public init(agent: any RepoAgent, ids: any IDSource, clock: any StoreClock)
  public func createTracker(did: String, substrate: Substrate, fields: JSONObject) async throws -> RepoRecord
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
  public func loadBskyProfileRecord(did: String) async -> JSONObject?
  public func updateTracker(did: String, substrate: Substrate, rkey: String, fields: JSONObject) async throws -> RepoRecord
  public func deleteTracker(did: String, substrate: Substrate, rkey: String) async throws
  public func logNumber(did: String, trackerUri: String, date: String, value: Int64, note: String?, visibility: String = "unlisted") async throws -> RepoRecord
  public func appendEntry(did: String, trackerUri: String, substrate: Substrate, date: String, note: String? = nil, title: String? = nil,
                          choice: String? = nil, fields: [JSONValue]? = nil, images: [JSONValue]? = nil, visibility: String = "unlisted") async throws -> RepoRecord
  public func loadEntries(did: String, trackerUri: String) async throws -> [RepoRecord]
  public func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]]
  public func deleteEntry(did: String, rkey: String) async throws
  public func deleteEntryForDate(did: String, trackerUri: String, date: String) async throws
  public func mutateProject(did: String, rkey: String, space: String? = nil, _ mutator: @escaping @Sendable (JSONObject) -> JSONObject?) async throws -> RepoRecord   // @escaping: it is captured by ProjectWriteChain.run
  public func toggleMilestone(did: String, rkey: String, milestoneId: String, space: String? = nil) async throws -> RepoRecord
}
public enum TrackerSort {                                  // exported comparators (stable-sort helpers)
  public static func byNewest(_ a: RepoRecord, _ b: RepoRecord) -> Bool
  public static func byEntryTime(_ a: RepoRecord, _ b: RepoRecord) -> Bool
  public static func byOccurrence(_ a: RepoRecord, _ b: RepoRecord) -> Bool
  public static func stableSorted(_ xs: [RepoRecord], by less: (RepoRecord, RepoRecord) -> Bool) -> [RepoRecord]
}
public func stripLinkedDone(_ milestones: [JSONValue]) -> [JSONValue]
public func projectPercent(_ project: JSONObject?, resolveDone: ((JSONObject) -> Bool?)? = nil) -> Double
public func entryTrackerUri(_ value: JSONObject?) -> String?                      // trackerService.js#entryTrackerUri
public func entryForStore(uri: String, cid: String?, rkey: String?, value: JSONObject,
                          space: String? = nil) -> (tracker: String, entry: RepoRecord)?   // #entryForStore; nil = names no tracker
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

// SpaceService.swift (spaceService.js; §2.8.2)
public enum SpaceProbeReason: String, Sendable, Codable { case envOff = "env-off", notGranted = "not-granted", refused, pds, scope }
public struct SpaceProbe: Sendable, Equatable { public var supported: Bool; public var reason: SpaceProbeReason?; public var error: XRPCError? }
public enum SpaceSupportAnswer: Sendable, Equatable { case yes, no(SpaceProbeReason, at: Date) }   // .no(.pds) or .no(.scope)
public actor SpaceSupportCache {      // memory + kv "tracker-spaces-support-<did>" ({v:true} | {v:false,reason:"pds",at})
  public init(kv: any KeyValueStore, now: @escaping @Sendable () -> Date)
  public func cached(did: String) -> SpaceSupportAnswer?      // yes forever; .no(.pds) under 24 h; .no(.scope) this process only
  public func store(_ answer: SpaceSupportAnswer, did: String) // .no(.scope) is never written to kv
  public func reset(did: String?)                             // nil = every DID; also removes the old key "tracker-spaces-support"
}
public actor SpaceReadNotes {         // spaceService.js#onSpaceRead: the one listener (SpaceStore sets it)
  public init()
  public func listen(_ fn: (@Sendable (_ space: String, _ refused: String?) -> Void)?)
  func note(_ space: String, _ refused: String?)
}
actor ParticipantReadShare {          // readParticipants: one participants read per space within 400 ms, while it is out
  func participants(_ space: String, read: @escaping @Sendable () async throws -> SpaceReadResult) async throws -> SpaceReadResult
}
public enum SpaceReadFailureKind: String, Sendable, Codable { case definite, transient }
public struct SpaceRecordPage: Sendable, Equatable { public var records: [SpaceRecord]; public var truncated: Bool }
public struct GroupMember: Sendable, Hashable, Codable {   // a membersBySpace entry (02's SpaceStore holds them)
  public var did: String; public var joined: Bool?; public var owner: Bool
  public var handle: String?; public var name: String?; public var roles: [String]
}
public struct GroupMembersRead: Sendable, Equatable { public var members: [GroupMember]; public var partial: Bool }
public struct HostedAccess: Sendable, Hashable, Codable { public var readableBy: [String]?; public var writableBy: [String]?; public var credentialScopes: [JSONValue]? }
public enum HostedDetail: String, Sendable, Codable { case ready, refused, error }
public struct HostedGroupPart: Sendable, Hashable, Codable {   // hostedPartFrom (+ listed/detail/refused from loadHostedGroups)
  public var did: String?; public var uri: String?; public var handle: String?; public var name: String
  public var url: String?; public var host: String?
  public var canAdd: Bool; public var added: Bool
  public var isPrivate: Bool          // JS `private` (a Swift keyword; 00 §5)
  public var isOpen: Bool             // JS `open`
  public var access: HostedAccess?; public var memberCount: Int?; public var deactivated: Bool
  public var vouched: Bool?           // the host listed you as a member; nil = it didn't say
  public var roster: [GroupMember]
  public var listed: Bool = false; public var detail: HostedDetail = .ready; public var refused: String? = nil
}
public struct HostedGroupsRead: Sendable, Equatable { public var rows: [HostedGroupPart]; public var truncated: Bool; public var partial: Bool }
public struct SpaceService: Sendable {
  public init(agent: any RepoAgent, client: BFFClient, cache: SpaceSupportCache, notes: SpaceReadNotes,
              ids: any IDSource, clock: any StoreClock)
  public static let listLimit = 1000, listMaxPages = 250, readMaxDids = 500   // SPACE_LIST_LIMIT, SPACE_LIST_MAX_PAGES, SPACE_READ_MAX_DIDS
  // capability
  public static func looksUnsupported(_ e: any Error) -> Bool
  public static func looksScopeMissing(_ e: any Error) -> Bool
  public static func capabilityReason(_ caps: BFFCapabilities) -> SpaceProbeReason?
  public func probeSupport(capabilities: BFFCapabilities, did: String?, force: Bool = false) async -> SpaceProbe
  public func resetSupportCache(did: String? = nil) async
  // spaces
  public func listSpaces(spaceType: String, did: String? = nil) async throws -> [String]
  public func getSpace(_ space: String) async throws -> JSONObject?
  public func createSpace(spaceType: String, skey: String? = nil, policy: JSONObject) async throws -> String?
  public func updateSpace(_ space: String, policy: JSONObject) async throws
  public func deleteSpace(_ space: String) async throws
  public func clearMySpaceRecords(_ space: String, did: String) async throws
  public func ensurePersonalSpace(did: String) async throws -> String
  public func createGroupSpace(did: String, skey: String? = nil) async throws -> String?
  public func writeSpaceDescriptor(did: String, space: String, name: String?, description: String?, rkey: String? = nil) async throws -> (rkey: String, value: JSONObject)
  public func loadSpaceLabel(_ space: String, group: HostedGroupPart? = nil) async throws -> String?
  // an app-made group's members
  public func listMembers(_ space: String, me: String? = nil) async throws -> [SpaceMember]
  public func putMember(_ space: String, did: String, me: String) async throws          // read and write; never the owner
  public func removeMember(_ space: String, did: String, me: String) async throws
  public func loadGroupMembers(_ space: String, me: String?) async throws -> GroupMembersRead
  // your own records in a space
  public func putSpaceRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws -> JSONObject?
  public func deleteSpaceRecord(space: String, did: String, collection: String, rkey: String) async throws
  public func listSpaceRecords(space: String, did: String, collection: String) async throws -> SpaceRecordPage
  public static func spaceReadClosedCode(_ e: any Error) -> String?
  public static func spaceReadFailureKind(_ e: (any Error)?) -> SpaceReadFailureKind
  public func loadSpaceTrackers(did: String, space: String, onError: (@Sendable (Substrate, any Error) -> [RepoRecord])? = nil) async -> [RepoRecord]
  public func loadSpaceEntriesByTracker(did: String, space: String) async throws -> [String: [RepoRecord]]
  public func loadSpaceFolders(did: String, space: String) async throws -> [RepoRecord]
  public func loadSpaceBundle(did: String, space: String) async -> SpaceBundle   // never throws (00 §3.7's shape)
  // reads across members (the backend)
  public func readAcrossMembers(space: String, collections: [String], dids: [String]? = nil,
                                record: SpaceRecordKey? = nil) async throws -> SpaceReadResult      // partial made to agree
  public static func readCutShort(_ out: SpaceReadResult, did: String, collection: String) -> Bool
  public static func isOwnSpace(_ spaceUri: String, did: String?) -> Bool
  public func loadSpaceChallengeField(space: String, substrate: Substrate) async throws -> SpaceChallengeField
  // Open Social groups (the backend)
  public static func hostedPartFrom(_ view: JSONObject, host: String? = nil, basic: JSONObject? = nil) -> HostedGroupPart
  public func loadHostedRoster(groupDid: String) async throws -> [GroupMember]
  public func loadHostedGroups(also: [String] = [], all: Bool = true) async throws -> HostedGroupsRead
  public func loadHostedGroup(groupDid: String) async throws -> HostedGroupPart
  public func addAppToGroup(groupDid: String) async throws -> String   // the space URI
}
public struct SpaceRecord: Sendable, Equatable, Codable { public var uri: String; public var cid: String?; public var rkey: String; public var did: String; public var space: String; public var collection: String; public var value: JSONValue? }
public struct SpaceChallengeField: Sendable, Equatable {
  public var participants: [SpaceReadRecord]; public var trackers: [SpaceReadRecord]
  public var entriesByTracker: [String: [SpaceReadRecord]]
  public var partial: Bool; public var truncated: Bool
  public var writers: [String]        // the first read's (was `members`)
}
```

Porting notes for `SpaceService`:
- Every rule is §2.8.2's. The web's module-level state becomes the two
  actors: `SpaceSupportCache` (the probe) and `SpaceReadNotes` (the
  `onSpaceRead` listener; `readAcrossMembers` awaits `notes.note(space,
  nil)` after an answer and `notes.note(space, refused)` after a
  `SpaceRefused`, and nothing after another failure), plus
  `ParticipantReadShare` (stores `(at, Task)` per space; a call within
  400 ms of the stored one, while its task is out, awaits that task; the
  entry is dropped when its task settles).
- `NotSpaceOwner`: throw `XRPCError(status: nil, code: "NotSpaceOwner",
  message: "Only the person who made this group can change who’s in it.")`
  (U+2019), as the JS throws a coded Error without a status, so the store's
  `retryable` would keep it queued were it ever an op (it isn't: membership
  is network only).
- `loadGroupMembers`' `joined` is three-valued: `true`, `false`, `nil` (not
  known: the writer set couldn't be read, or was cut short before them).
  Never coerce `nil` to `false` (the group page lists `nil` with the people
  in it and only `false` as "Added, hasn’t joined yet", 06, 13).
- `readAcrossMembers` on a URI that isn't one of the three types throws
  `XRPCError(status: 200, code: "SpaceRefused", message: "Not one of this
  app’s spaces", refused: "app-refused")` without a request.

```swift
// ConnectionService.swift
public struct ConnectionService: Sendable {
  public static let page = 100, defaultMaxPages = 40
  public init(agent: any RepoAgent)
  public func listForeignRecords(did: String, collection: String?, maxPages: Int = 40, stopBefore: Date? = nil) async throws -> ForeignRecordsPage
  public func listRepoCollections(did: String) async -> [String]?
  public func previewConnection(did: String, connection: JSONObject, scale: Int = 0) async throws -> ConnectionPreview   // 02-store's type: records count, entries, capped
  public func fetchSampleFields(did: String, collection: String?) async -> SampleFields
}
public struct ForeignRecordsPage: Sendable, Equatable { public var records: [JSONValue]; public var capped: Bool
  public var oldest: ForeignOldest? }                 // the last record read
public struct ForeignOldest: Sendable, Equatable { public var at: Date?; public var value: JSONValue }   // `at`: its TID key's time, nil when not a TID
public struct SampleFields: Sendable, Equatable { public var sample: JSONValue?; public var fields: [FieldPath]; public var count: Int? }   // FieldPath {path, preview} from utils/connection

// PostService.swift
public struct Mention: Sendable, Equatable, Codable { public var did: String; public var handle: String }
public struct PostResult: Sendable, Equatable { public var uri: String; public var cid: String?; public var rkey: String }
public struct PostService: Sendable {
  public static let collection = "app.bsky.feed.post", maxThumbBytes = 976 * 1024, thumbWait: Duration = .seconds(5)
  public init(agent: any RepoAgent, transport: any HTTPTransport, ids: any IDSource, clock: any StoreClock)
  public func createBskyPost(did: String, text: String, facets: [JSONValue]? = nil, embed: JSONObject? = nil, langs: [String]? = nil) async throws -> PostResult
  public func sendComposedPost(did: String, message: String, mentions: [Mention] = [], embed: JSONObject? = nil, ogImageUrl: URL? = nil, langs: [String]? = nil) async throws -> PostResult
}

// BskyService.swift
public struct ActorSummary: Sendable, Equatable, Codable { public var did: String; public var handle: String; public var displayName: String; public var avatar: String }
public struct BskyProfile: Sendable, Equatable, Codable { public var did: String; public var handle: String; public var displayName: String; public var avatar: String; public var description: String }
public struct BskyService: Sendable {
  public init(appView: PublicAppView)
  public func searchActorsTypeahead(_ query: String?, limit: Int = 8, onError: (@Sendable (any Error) -> Void)? = nil) async -> [ActorSummary]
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
public struct FeedItem: Sendable, Hashable, Codable, Identifiable { /* every key of §2.8.7, JS names (`cursor` included); value/goal/rating/fields/fieldSchema/images as JSONValue */ }
public struct FeedWeekItem: Sendable, Hashable, Codable, Identifiable { /* loadUserWeek's keys: id, uri, trackerUri, date, value, note, title, choice, fields, createdAt, indexedAt */ }
public struct Relationship: Sendable, Equatable { public var viewerFollowsOwner: Bool?; public var ownerFollowsViewer: Bool? }
public struct ThreadComment: Sendable, Equatable, Codable { public var uri: String; public var did: String; public var handle: String?; public var text: String?; public var createdAt: String? }
public struct Engagement: Sendable, Equatable { public var likeCount: Int; public var likedByMe: Bool; public var comments: [ThreadComment] }
public struct BlockEdges: Sendable, Equatable { public var outgoing: Set<String>; public var incoming: Set<String> }
public typealias ReadFailure = @Sendable (any Error) -> Void   // the JS `onError`: called at most once, before the call returns
public struct FeedService: Sendable {
  public static let subjectCollection = "to.atpota.tracker.entry"
  public init(db: AppViewClient?, bsky: BskyService, levels: LevelingService, levelCache: UserLevelCache)
  public func loadBlockEdges(viewerDid: String?, onError: ReadFailure? = nil) async -> BlockEdges
  public func loadBlockExclusion(viewerDid: String?, extra: [String] = [], localOutgoing: Bool = false, onError: ReadFailure? = nil) async -> Set<String>
  public func loadRelationship(viewerDid: String?, ownerDid: String?) async -> Relationship
  public func loadGlobalFeed(viewerDid: String?, blockedDids: [String] = [], localOutgoing: Bool = false, limit: Int = 40, before: String? = nil, onError: ReadFailure? = nil) async -> [FeedItem]
  public func loadFollowingFeed(did: String?, followees: [String]? = nil, blockedDids: [String] = [], localOutgoing: Bool = false, limit: Int = 40, before: String? = nil, onError: ReadFailure? = nil) async -> (items: [FeedItem], followingCount: Int?, hasMore: Bool)   // nil count = unknown
  public func loadUserFeed(did: String?, viewerDid: String?, blockedDids: [String] = [], localOutgoing: Bool = false, limit: Int = 30, before: String? = nil, onError: ReadFailure? = nil) async -> [FeedItem]
  public func loadUserWeek(did: String?, from: String?, viewerDid: String?, blockedDids: [String] = [], localOutgoing: Bool = false, limit: Int = 1000, onError: ReadFailure? = nil) async -> (items: [FeedWeekItem], partial: Bool)
  public static func feedCursor(indexedAt: String?, uri: String?) -> String?     // "<indexed_at>|<uri>"; `before` takes the last item's
  public static let followChunk = 100, uriChunk = 50, weekRows = 1000
  public func loadSupporterSet(_ dids: [String?]) async -> Set<String>
  public func loadFollowingDids(_ did: String?, onError: ReadFailure? = nil) async -> [String]
  public func loadFollowerDids(_ did: String?, limit: Int = 200, onError: ReadFailure? = nil) async -> [String]
  public func loadPublicTrackers(_ did: String?, limit: Int = 30, onError: ReadFailure? = nil) async -> [DiscoveryRow]
  public func loadFollowCounts(_ did: String?, onError: ReadFailure? = nil) async -> (followers: Int, following: Int)
  public func loadEngagement(subjectUri: String?, viewerDid: String?, blockedDids: [String] = [], localOutgoing: Bool = false, onError: ReadFailure? = nil) async -> Engagement
  func enrichEntries(_ rows: [JSONObject], viewerDid: String?, exclude: Set<String>) async -> [FeedItem]
}
// Callers pass `blockedDids` and `localOutgoing` together, from the store's one helper over the web's
// hooks/useOwnRecords.js#ownBlockRead (the store's blocks; localOutgoing only while the own-records
// state is `known`, 05). The default `localOutgoing: false` lets the AppView's outgoing rows count: the
// safe side. A caller that needs "did it fail" after the await records the error in a Mutex (C-78).
public actor UserLevelCache {          // hooks/useUserLevel.js module cache
  public func prime(_ levels: [String: UserLevel])
  public func cached(_ did: String) -> UserLevel?? // .none = unknown, .some(nil) = known none
  public func level(for did: String, loader: LevelingService) async -> (level: UserLevel?, failed: Bool)
  // JS parity (hooks/useUserLevel.js on efc5032): prime() sets only the DIDs present in the map (a DID
  // with no level row stays unknown); level(for:) caches what loadLevel ANSWERED, including nil for
  // "no level row", for the process lifetime, but never a failed read (loadLevel's onError fired):
  // that returns (nil, true) uncached, and the next call, a Try again or coming back online reads
  // again. Not loaded at all when the AppView is dark (returns (nil, false) without caching).
}

// ChallengeService.swift
public struct StandingRow: Sendable, Equatable, Codable { public var participantDid: String; public var participantHandle: String?; public var total: Double?; public var daysLogged: Int; public var rankBy: String }   // CodingKeys snake_case
public struct OpenChallenge: Sendable, Equatable { public var uri: String; public var did: String; public var handle: String; public var value: JSONObject; public var joined: Int }
public struct ChallengeService: Sendable {
  public static let maxInList = 100
  public static let columns = "uri,did,handle,name,start_date,end_date,visibility,record"
  public init(db: AppViewClient?)
  public var readsConfigured: Bool { db != nil }
  public func loadChallengeStandings(_ uri: String?, limit: Int = 200) async -> (rows: [StandingRow], answered: Bool, failed: Bool)
  public func countChallengePeople(_ uri: String?) async -> (count: Int?, answered: Bool, failed: Bool)
  public func loadOpenChallenges(exclude: [String] = [], blocked: Set<String>? = nil, viewerDid: String? = nil, limit: Int = 6, page: Int = 24, now: Date = Date()) async -> (items: [OpenChallenge], answered: Bool, failed: Bool)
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
  public func loadLevel(_ did: String?, onError: ReadFailure? = nil) async -> UserLevel?
  public func loadLevels(_ dids: [String?]) async -> [String: UserLevel]
  public func loadLeaderboard(limit: Int = 50, onError: ReadFailure? = nil) async -> [UserLevel]
  static func toLevel(_ row: JSONObject?) -> UserLevel?
}

// NotificationService.swift
public struct NotificationService: Sendable {
  public init(db: AppViewClient?, feed: FeedService)
  public func loadNotificationsResult(did: String?, limit: Int = 50, blockedDids: [String] = [], localOutgoing: Bool = false) async -> (ok: Bool, items: [JSONObject])
  public func loadNotifications(did: String?, limit: Int = 50, blockedDids: [String] = [], localOutgoing: Bool = false) async -> [JSONObject]
  // localOutgoing: no store default in TrackerKit's services (the web reads ownRecordsNow() here);
  // NotificationStore passes the own-records state, as every feed caller does.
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
public enum ReportSubjectType: String, Sendable, Codable, CaseIterable { case account, tracker, entry, comment, challenge }
public struct ReportSubject: Sendable, Equatable { public var type: String; public var uri: String?; public var did: String?; public var collection: String? }
public struct ReportService: Sendable {
  public static let reasons: [ReportReason]              // §2.8.13 verbatim, in order
  public static let detailsMax = 1000
  public static let subjectLabels: [String: String]      // account, tracker, entry, challenge
  public static func subjectLabel(_ type: String?) -> String   // default "content"
  public init(config: AppConfig, transport: any HTTPTransport)
  public var reportingEnabled: Bool { config.backendURL != nil }
  public func submitReport(token: String?, subject: ReportSubject?, reason: String, details: String = "") async throws -> JSONObject   // throws XRPCError{status,code}
}

// SupporterService.swift
public struct SupporterInfo: Sendable, Equatable, Codable { public var active: Bool; public var tier: String?; public var source: String? }
public struct SupportInfo: Sendable, Equatable { public var ok: Bool; public var supporter: SupporterInfo?; public var stripeConfigured: Bool? }
public struct SupporterService: Sendable {
  public init(config: AppConfig, transport: any HTTPTransport, db: AppViewClient?)
  public var patreonURL: URL? { config.patreonURL }
  public var stripeEnabled: Bool { config.backendURL != nil }
  public func fetchSupportInfo(token: String?) async -> SupportInfo
  public func readSupporterSet(_ dids: [String?]) async -> Set<String>?
  public func checkoutURL(plan: String, did: String?, handle: String?) async throws -> URL   // form POST, followRedirects=false, 303 Location
  public func portalURL(token: String?) async throws -> URL                                 // Bearer POST, 303 Location
}

// LiveStoreServices.swift: the 02-store `StoreServices` protocol over the services above
public struct LiveStoreServices: StoreServices { /* TrackerService, ConnectionService, SpaceService, PostService, IdentityResolver */ }
//   repoPds(did:): com.atproto.repo.describeRepo { repo: did } through the agent; its didDoc's first service with id #atproto_pds or type
//     AtprotoPersonalDataServer (extractPdsEndpoint) when it starts http:// or https://, trailing slashes cut, else nil; a failed call throws
//     (trackerStore.js#lookUpRepoPds)
//   latestCommitRev(pds:did:): GET <pds>/xrpc/com.atproto.sync.getLatestCommit?did=<did> straight to the PDS, no
//     session, aborted after 3 s (REPO_HEAD_TIMEOUT_MS); `rev` when a non-empty string, else nil; nil on any
//     failure (trackerStore.js#repoHead)
// LiveSpaceStoreServices (same file): 02 §3.8's SpaceStoreServices over SpaceService and BFFClient
public struct LiveSpaceStoreServices: SpaceStoreServices { /* SpaceService, BFFClient */ }
```

### 3.9 Reminders

```swift
public enum ReminderKind: String, Codable, Sendable { case times, random }
public struct ClockWindow: Codable, Sendable, Equatable { public var from: String; public var to: String }
public struct ReminderSchedule: Codable, Sendable, Equatable {
  public var checkinId: String; public var name: String; public var kind: ReminderKind; public var count: Int
  public var days: [Int]; public var times: [String]; public var window: ClockWindow?; public var timezone: String
  public var paused: Bool; public var pausedUntil: String?
}
public struct ReminderMoment: Sendable, Equatable { public var date: String; public var n: Int; public var at: Int64 }   // epoch ms
public enum ReminderMath {
  public static let maxCount = 24, staleMs: Int64 = 1_800_000, lookaheadDays = 9
  public static let defaultRandomWindow = (start: "10:00", end: "20:00")
  public static func seedFor(_ id: String, _ date: String) -> UInt32
  public struct LCG { public init(seed: UInt32); public mutating func next() -> Double }
  public static func parseClock(_ s: String?) -> Int?
  public static func cleanClock(_ s: String?) -> String?
  public static func isDay(_ day: String) -> Bool
  public static func addDays(_ day: String, _ n: Int) -> String?
  public static func isoWeekday(_ day: String) -> Int?
  public static func isValidTimeZone(_ tz: String?) -> Bool
  public static func offsetAt(_ ms: Int64, _ tz: TimeZone) -> Int64
  public static func localDay(_ ms: Int64, _ tz: TimeZone) -> String
  public static func zonedInstant(_ day: String, _ minutes: Int, _ tz: TimeZone) -> Int64?
  public static func windowMinutes(_ w: ClockWindow?) -> (start: Int, end: Int)
  public static func randomMinutes(id: String, date: String, count: Int?, window: ClockWindow?) -> [Int]
  public static func runsOn(days: [Int], day: String) -> Bool
  public static func momentsForDay(_ s: ReminderSchedule, _ day: String) -> [ReminderMoment]
  public static func nextMoment(_ s: ReminderSchedule, after ms: Int64) -> ReminderMoment?
  public static func isPausedAt(_ s: ReminderSchedule, _ atMs: Int64) -> Bool
  public static func isStale(_ atMs: Int64, now: Int64) -> Bool
  public static func occurrenceRkey(_ id: String, _ date: String, _ n: Int) -> String?
  public static func reminderText(_ name: String?) -> (title: String, body: String)
  public static func payload(_ s: ReminderSchedule, _ m: ReminderMoment) -> JSONObject
  public static func normalizeScheduleInput(_ input: JSONValue?) -> Result<ReminderSchedule, ReminderInputError>
}
/// The refusals of push-schedule.js#normalizeScheduleInput, verbatim, in the order they are checked.
public struct ReminderInputError: Error, Sendable, Equatable {
  public var message: String
  public static let noSchedule   = Self(message: "A schedule is required")          // not an object, or an array
  public static let badId        = Self(message: "Invalid check-in id")             // !CHECKIN_ID_RE
  public static let badKind      = Self(message: "Only check-ins at set times or random moments can remind")
  public static let badZone      = Self(message: "Invalid time zone")
  public static let noTimes      = Self(message: "A check-in at set times needs a time on this device")
  public static let badWindow    = Self(message: "Invalid random window")           // from/to missing, malformed or equal
}
public struct PlannedReminder: Sendable, Equatable {
  public var identifier: String      // "checkin.<id>.<date>.<n>"
  public var fireAt: Int64           // epoch ms
  public var title: String; public var body: String
  public var threadId: String        // "checkin-<id>"
  public var userInfo: JSONObject    // payload()
  public var checkinId: String; public var date: String; public var n: Int
}
public struct LocalReminderPlanner: Sendable {
  public init(horizonDays: Int = 7, limit: Int = 60)
  public func plan(_ schedules: [ReminderSchedule], now: Int64, isFinished: (_ rkey: String) -> Bool) -> [PlannedReminder]   // sorted by fireAt, then identifier
}
```

App `ReminderCenter` (`@MainActor final class`, `UNUserNotificationCenterDelegate`):
`permission() async -> NotificationPermission` (`default|granted|denied`),
`requestPermission() async -> NotificationPermission`,
`apply(_ plan: [PlannedReminder]) async` (diff against pending `checkin.*`),
`cancel(checkinId:) async`, `removeAll() async` (sign-out),
`removeDelivered(checkinId:date:n:)`, `registerCategories()`, the delegate
routing `userInfo["url"]`.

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
   Utils spec: `jsTrim`, UTF-16/code-point helpers, TID, pure SHA-256 +
   `deterministicEntryRkey`, `spaceUri`, `richtext` (`buildRichText`,
   `clampPostText`, `utf8Len`, `postBudget`), `connection`
   (`deriveEntries`, `flattenPaths`), `CHALLENGE_SUBSTRATES`, `appLink`, `og`.
2. **Net primitives**: `JSEncoding`, `HTTPTransport` + `MockTransport`,
   `XRPCError`, `AppConfig`. (Unit-test the encoders first: §5.1.)
3. **BFF**: `SessionTokenStore` (in-memory), `BFFClient`, `RepoAgent` +
   `XRPCAgent`, `AuthSession`. Test the state machine against `MockTransport` (§5.2).
4. **Backend native-redirect change** (§2.5), needed before an end-to-end
   sign-in on a device; it can land in parallel with 2–3.
5. **Public hosts**: `HostSettings`, `PublicAppView`, `IdentityResolver`.
6. **AppView**: `PostgRESTQuery`, `AppViewClient` (§5.4).
7. **TrackerService** + `LiveStoreServices` → unblocks the store spec.
8. **ConnectionService**, **SpaceService** (needs `readSpace` and `groupHost`), **PostService**.
9. **Social reads**: `BskyService` → `LevelingService` + `UserLevelCache` →
   `FeedService` → `NotificationService`; then `ChallengeService`,
   `DiscoveryService`, `FriendsService`, `ReferralService`,
   `SupporterService` (status + set), `ReportService`.
10. **Reminders**: `ReminderMath` (or reuse of the check-in model's maths),
    `LocalReminderPlanner`; app `ReminderCenter`.
11. **AppVersion**.
12. **App target**: `ASWebAuthenticator`, `KeychainTokenStore`,
    `AppConfig+InfoPlist`, `ReminderCenter`, optional `SupportLinks`.

The App Intents / Siri and HealthKit specs (20, 21) call the store, which
calls these services: they need nothing here beyond the Keychain access group
(§3.4) so an intent running while the phone is locked after first unlock can
reach the BFF.

---

## 5. Test vectors (XCTest)

Run TrackerKit tests on Linux with `MockTransport` (scripted responses, a
request log) and a fixed `StoreClock`/`IDSource`. Expected strings are
exact unless marked.

### 5.1 Encoding (`JSEncodingTests`)

| Input | Expected |
|---|---|
| `formQuery([("q","c++ a&b"), ("cursor","2026-10-18T19:20:00.123+00:00"), ("r","did:plc:x")])` | `q=c%2B%2B+a%26b&cursor=2026-10-18T19%3A20%3A00.123%2B00%3A00&r=did%3Aplc%3Ax` |
| `encodeURIComponent("did:plc:abc!*'()~ +")` | `did%3Aplc%3Aabc!*'()~%20%2B` |
| `HostSettings.xrpcURL("m", [("a",.int(1)),("b",nil),("d",.string("x y")),("e",.bool(false)),("f",.string("")),("g",.list(["p","q"]))])` (default host) | `https://public.api.bsky.app/xrpc/m?a=1&d=x+y&e=false&f=&g=p%2Cq` |
| `xrpcURL("m", [])` | `https://public.api.bsky.app/xrpc/m` (no `?`) |
| proxy GET for `listRecords(repo: "did:plc:alex", collection: "to.atpota.tracker.entry", limit: 100, cursor: nil)` | URL `<backend>/oauth/proxy?repo=did%3Aplc%3Aalex&collection=to.atpota.tracker.entry&limit=100`, headers `Authorization: Bearer <t>`, `X-XRPC-Method: com.atproto.repo.listRecords`, no body |
| typeahead `("mira ok", 8)` | `…/xrpc/app.bsky.actor.searchActorsTypeahead?q=mira+ok&limit=8` |
| getProfiles `["did:plc:a", "did:web:ex.com"]` query | `actors=did%3Aplc%3Aa&actors=did%3Aweb%3Aex.com` |
| `BFFClient.loginURL(handle: "alice.bsky.social")` (callback `to.atpota.tracker://oauth/callback`) | `<backend>/oauth/login?handle=alice.bsky.social&redirect_uri=to.atpota.tracker%3A%2F%2Foauth%2Fcallback` |
| uploadBlob body for bytes `[0,1,2,250,251,252,253,254,255]`, no encoding | `{"blob":"AAEC+vv8/f7/","encoding":"application/octet-stream"}` |
| `readSpace(space: "at://did:plc:owner/space/to.atpota.tracker.group/3kgroup", collections: ["to.atpota.tracker.entry"], dids: ["did:plc:a"], record: (did:plc:a, to.atpota.tracker.entry, 3k))` | `POST <backend>/spaces/read`, headers `Authorization: Bearer <t>`, `Content-Type: application/json`, body `{"space":"at://did:plc:owner/space/to.atpota.tracker.group/3kgroup","collections":["to.atpota.tracker.entry"],"dids":["did:plc:a"],"record":{"did":"did:plc:a","collection":"to.atpota.tracker.entry","rkey":"3k"}}` (no `dids`/`record` keys when not given) |
| `groupHost(.getActorGroups)` | `POST <backend>/groups/host`, body `{"method":"getActorGroups","params":{}}` |

### 5.2 BFF state machine (`BFFClientTests`)

Each row: stored state → scripted `/oauth/session` → expected result and state.

1. No `backendURL` → `initialize()` = `{ authenticated: false, session: nil }`, `authError == "VITE_BACKEND_URL is not set."`, no request.
2. `a = beginSignIn()`; `completeSignIn(to.atpota.tracker://oauth/callback?session=abc&did=did:plc:x, attempt: a)`, session 200
   `{ success, authenticated: true, oauthSessionMissing: false, capabilities: { spaces: true }, user: { did: "did:plc:x", handle: "x.test", displayName: "X", avatar: "a", followersCount: 3 } }`
   → `{ authenticated: true, offline: false }`; `tokens.token(for: "did:plc:x") == "abc"`, `activeDid == "did:plc:x"`;
   `session == { did: "did:plc:x", sub: "did:plc:x", handle: "x.test", displayName: "X", avatar: "a" }`;
   `capabilities == BFFCapabilities.normalized({ spaces: true })` (an older backend's answer: `spaceTypes` personal and group true,
   hostedGroup false, `spacesEnv` true, the rest false, `groupHosts` []); profile cache key `tracker-backend-profile-did:plc:x`
   written with those capabilities; `authError == nil`.
3. `completeSignIn(…?error=access_denied, attempt: beginSignIn())` with no stored token → `{ authenticated: false }`, `authError == "access_denied"`,
   `authErrorDescription == nil`, no session request. `…?error=invalid_scope&error_description=Unable+to+retrieve+space+declarations` →
   `authError == "invalid_scope"`, `authErrorDescription == "Unable to retrieve space declarations"` (form decoding);
   `…?error_description=x+y` alone → `authError == "x y"`, `authErrorDescription == nil`.
4. The same with a stored valid token → authenticated, `authError == nil` (stale error dropped).
5. Stored token, `isKnownOffline() == true` → `{ authenticated: true, offline: true }`, NO request; session from cache when `cache.session.did == did`, else `{ did, sub: did }`; capabilities `normalized(cache.capabilities)`, all false without a copy.
6. Stored token, transport throws → offline as 5. Statuses 500, 503 (`VALIDATION_TRANSIENT_ERROR`), 408, 429 → offline as 5.
7. 401 `{ code: "FRONTEND_SESSION_INVALID", authenticated: false }` → `{ authenticated: false, session: nil }`; token AND active pointer removed; `userDid` still `"did:plc:x"`; profile cache kept.
8. 200 `{ authenticated: false }` → as 7.
9. 200 `{ authenticated: true, oauthSessionMissing: true, user: { did } }` → authenticated, `needsSignIn == true`, `signInReason == .reauth`; nothing yielded on `statusUpdates` by initialize itself.
10. `revalidate()`: 401 `{ code: "OAUTH_SESSION_MISSING" }` → `offline false, needsSignIn true, .reauth`, one yield; 401 without code → `.expired`; 400 → `.expired`; 503 or a thrown request → no change, no yield; 200 authenticated → applied, one yield; two concurrent calls → ONE request, both get the same status; no token → returns the status without a request.
11. `proxyCall` 401 `{ success: false, error: "Invalid or expired session", code: "FRONTEND_SESSION_INVALID" }` → throws `XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Invalid or expired session")`; `needsSignIn/.expired`; one yield. The same failure again → no second yield.
12. `readSpace` 401 `{ success: false, authenticated: false }` → `XRPCError(401, "FRONTEND_SESSION_INVALID", "Space read failed (401)")`, `.expired`.
    `readSpace` 401 `{ success: false, error: "Missing authorization" }` → `XRPCError(401, nil, "Missing authorization")`, sign-in state
    unchanged. `groupHost` 401 `{ success: false, code: "OAUTH_SESSION_MISSING" }` → `XRPCError(401, "OAUTH_SESSION_MISSING",
    "Group host call failed (401)")`, `.reauth`. `groupHost` 403 `{ success: false, code: "scope" }` → `XRPCError(403, "scope", …)`, unchanged.
13. `proxyCall` 401 `{ code: "SESSION_EXPIRED" }` → `XRPCError(401, "SESSION_EXPIRED", …)`, sign-in state unchanged (no endpoint sends
    that code since this branch; the row pins the rule for any other 401 code).
14. `proxyCall` 200 while `.reauth` → cleared to nil (yield); while `.expired` → stays.
15. `proxyCall` 200 while offline → a `/oauth/session` request follows (revalidate).
16. `proxyCall` 400 `{ success: false, error: "Could not locate record: at://did:plc:x/to.atpota.tracker.profile/self", code: "RecordNotFound" }` → `isRecordNotFound == true`.
17. `proxyCall` 502 with an HTML body → `XRPCError(502, nil, "Proxy call failed (502)", bodyless: true)`; 502
    `{ success: false, error: "Upstream failed", code: "UpstreamFailure" }` → `bodyless == false`.
18. `proxyCall` 200 `{ success: false, error: "x" }` → throws `XRPCError(200, nil, "x")`.
19. `proxyCall` with no token → `XRPCError.notAuthenticated` (status nil), no request.
20. `signOut()` → one `POST <backend>/oauth/logout` with the Bearer; then token, pointer and profile cache removed, session nil, capabilities `BFFCapabilities()` (all false), all flags false, one yield. A thrown logout request still clears everything.
21. `resolveAuthURL` with `Accept: application/json` → `200 { authUrl }` → that URL; `400 { error: "Invalid redirect_uri. Must be an allowed frontend URL." }` → throws with that message (native redirect missing from `NATIVE_REDIRECT_URIS`).
22. Only the app's own sign-in completes one (§2.5). With no stored token: `a = beginSignIn()`, `b = beginSignIn()`,
    `completeSignIn(to.atpota.tracker://oauth/callback?session=abc&did=did:plc:x, attempt: a)` → `{ authenticated: false }`, no token stored,
    no request (a was replaced by b). `completeSignIn(<same URL>, attempt: b)` → signed in as row 2. Then
    `completeSignIn(to.atpota.tracker://oauth/callback?session=zzz&did=did:plc:evil, attempt: b)` → unchanged (`did:plc:x`, token `abc`),
    no request (b already spent).
23. `a = beginSignIn()`; `completeSignIn(to.atpota.tracker://evil/callback?session=abc&did=did:plc:x, attempt: a)` and
    `(other://oauth/callback?…, attempt: a)` → dropped unread, no token, no request; `a` is spent (a later
    `completeSignIn(<the real callback>, attempt: a)` is dropped too).
24. `a = beginSignIn()`; `abandonSignIn(a)`; `completeSignIn(to.atpota.tracker://oauth/callback?session=abc&did=did:plc:x, attempt: a)` → dropped.
    With a stored valid token, a dropped URL leaves the saved session standing and makes no request.
25. `AuthSession.login("x.test", returnTo: "/profile/x.test")` with a `WebAuthenticator` double returning `to.atpota.tracker://oauth/callback?session=abc&did=did:plc:x`
    → signed in, `signedOut == false`, `takeReturnTo() == "/profile/x.test"` and then nil; the same double throwing `.cancelled` →
    `authError == "access_denied"`, no token, `signedOut == true`, `takeReturnTo() == nil`; `returnTo: "//evil.example"` → signed in,
    `takeReturnTo() == nil`. `AuthSession` has no member taking a URL (the app target cannot complete a sign-in from `onOpenURL`).

26. Never a sign-out on 503: `proxyCall`, `readSpace`, `groupHost` and `uploadBlob` answered 503 `{ success: false, authenticated: false,
    code: "VALIDATION_TRANSIENT_ERROR" }` → each throws `XRPCError(503, "VALIDATION_TRANSIENT_ERROR", "<fallback> (503)")`, no yield,
    `needsSignIn == false`; `initialize` answered 503 → offline as row 5.
27. Refusals throw (status 200): `readSpace` → `{ success: true, data: { space, refused: "not-member" } }` → `XRPCError(200,
    "SpaceRefused", "Space read refused", refused: "not-member")`; `{ success: true, data: { space } }` (no records) →
    `XRPCError(200, "SpaceReadMalformed", "Space read gave no records", refused: nil)`; `groupHost` → `{ success: true, data: {
    refused: "stuck" } }` → `XRPCError(200, "GroupRefused", "Group host refused", refused: "stuck")`; `groupHost` → `{ success:
    true, data: null }` → `[:]`. `readSpace` and `groupHost` answers that came back call `noteSuccess` (a `.reauth` clears).
28. Deadlines: a transport that never answers → `proxyCall` throws `XRPCError.timeout` (status nil, code `"TIMEOUT"`, message
    `The server didn’t answer in time.`) at 30 s; `readSpace` and `groupHost` at 45 s; `uploadBlob` and `spaceClearRecords` at
    120 s; headers that came with a body that stalls count the same (one deadline). `RetryableTests` keeps the op.
29. Capabilities that couldn't be read: after row 2 (known capabilities confirmed for `did:plc:x`), `revalidate()` answered 200 with
    `capabilities: { spaces: null, spaceTypes: { personal: null, group: null, hostedGroup: null }, spacesEnv: true, groups: null,
    groupHosts: ["opensocial.fyi"], scopeUnknown: true }` → `capabilities` unchanged and the profile cache's copy unchanged. A fresh
    client whose cache holds known capabilities and whose first answer is that unknown one → the cached copy. No cache at all →
    `normalized(answer)`: everything false, `spacesEnv` true, `groupHosts ["opensocial.fyi"]`, `scopeUnknown` true, and the profile
    cache is written without `capabilities`.
30. `normalized`: `nil` → all false, `groupHosts []`; `{ spaces: true, spaceTypes: { personal: true, group: true, hostedGroup: false },
    groups: true }` → `groups == false` (no hostedGroup); `{ spaces: true, groupHosts: ["opensocial.fyi", "bad host!", 7] }` →
    `groupHosts == ["opensocial.fyi"]`.
31. The early sign-in (`AuthSession.start`): a stored token for `did:plc:x`, a cached profile `{ session: { did: "did:plc:x", … },
    capabilities }`, online → before any answer `isAuthenticated == true`, that session, `capabilities` the cached ones, and
    `holdLoadsUntilAnswered` called once; the session then answers 401 `FRONTEND_SESSION_INVALID` → the hold's closure gets `false`,
    `resetAfterEarlySignIn` runs, `isAuthenticated == false`. Answered 200 with other capabilities → the closure gets `true` and
    `spacesNeedRefresh` runs once. With `isKnownOffline() == true`, or a cached session for another DID → no early sign-in.

### 5.3 Store contract (`RetryableTests`, shared with 02-store)

`XRPCError` cases the store must classify (online): `(nil, nil, "x")` → retry;
`(401, "FRONTEND_SESSION_INVALID")`, `(401, "OAUTH_SESSION_MISSING")`,
`(503, "VALIDATION_TRANSIENT_ERROR")`, `(500, nil)`, `(429, nil)`, `(408, nil)` → retry;
`(nil, "TIMEOUT")` → retry; `(200, "SpaceRefused")` → drop unless it is a held space op (02);
`(400, "InvalidRequest")`, `(401, "SESSION_EXPIRED")`, `(403, nil)`, `(404, nil)` → drop. A space op answered
`(400, "ScopeMissingError")`, `(403, "InsufficientScope")`, `(501, "MethodNotImplemented")`, `(501, nil)` or
`(403, nil, "Missing required scope …")` is held, not dropped (02's `holdsSpaceOp`).

### 5.4 PostgREST requests (`PostgRESTQueryTests`)

Exact `queryString` (the part after `/rest/v1/<table>?`), produced by
`@supabase/postgrest-js@2.108.2`; headers always `apikey: <anon>`,
`Authorization: Bearer <anon>`, `Accept-Profile: trackerapp`.

| Query | Method | Query string |
|---|---|---|
| global feed (`trackerapp_feed_entries`), `before` = `2026-10-18T19:20:00.123456+00:00\|at://did:plc:a/to.atpota.tracker.entry/3k`, exclusion `{did:plc:a, did:plc:b}` | GET | `select=*&backfill=eq.false&limit=40&order=indexed_at.desc%2Curi.desc&indexed_at=lte.2026-10-18T19%3A20%3A00.123456%2B00%3A00&or=%28indexed_at.lt.2026-10-18T19%3A20%3A00.123456%2B00%3A00%2Cand%28indexed_at.eq.2026-10-18T19%3A20%3A00.123456%2B00%3A00%2Curi.lt.at%3A%2F%2Fdid%3Aplc%3Aa%2Fto.atpota.tracker.entry%2F3k%29%29&did=not.in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%29` |
| following feed (≤ 100 targets), `in` `["did:plc:a","did:plc:b","did:plc:a","x,y"]` | GET | `select=*&backfill=eq.false&did=in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%2C%22x%2Cy%22%29&limit=40&order=indexed_at.desc%2Curi.desc` |
| following keys (one part of a longer list), a bare `indexed_at` cursor | GET | `select=uri%2Cindexed_at&backfill=eq.false&did=in.%28did%3Aplc%3Aa%29&limit=40&order=indexed_at.desc%2Curi.desc&indexed_at=lt.2026-10-18T19%3A20%3A00.123456%2B00%3A00` |
| challenge standings | GET | `select=participant_did%2Cparticipant_handle%2Ctotal%2Cdays_logged%2Crank_by&challenge_uri=eq.at%3A%2F%2Fdid%3Aplc%3Ao%2Fto.atpota.tracker.challenge%2F3c&order=score.desc.nullslast%2Cparticipant_did.asc&limit=200` |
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
- GET answered 503 → ONE attempt, the 503 error (no retries since this branch: `retry: false`); a transport that stalls after the headers → `status == 0`, an abort error, at 15 s.
- No URL or key → `AppViewClient(config:…) == nil`.

### 5.5 `TrackerService`

- `todayLocalDate(<7 March 2026, 00:30 local>)` → `"2026-03-07"` (local, not UTC).
- `buildAtUri("did:plc:x", "to.atpota.tracker.number", "3k")` → `"at://did:plc:x/to.atpota.tracker.number/3k"`.
- `deterministicEntryRkey("at://did:plc:alexrivera/to.atpota.tracker.number/3kabc", "2026-10-18")` → `"fzvlox5h7g365"`;
  `("at://did:plc:abc/to.atpota.tracker.number/3l2b3c4d5e6f7", "2026-01-01")` → `"ijqza7wztfepw"`;
  `deterministicRkey("at://did:plc:x/to.atpota.tracker.challenge/3kchl")` → `"ez2akch27rbfp"`.
- TID encoding of micros `Date.parse("2026-10-18T19:20:00Z") * 1000`: clock id 0 → `"3my6d6dhi2222"`, clock id 1023 → `"3my6d6dhi22zz"`.
- `byEntryTime` stable sort of values `[{date:"2026-10-18",createdAt:"…T10:00:00.000Z"}, {date:"2026-10-17",createdAt:"…T09:00…"}, {date:"2026-10-18",createdAt:"…T08:00…"}, {}]`
  → `[{}, {2026-10-17}, {2026-10-18 08:00}, {2026-10-18 10:00}]`.
- `byOccurrence` of rkeys `evening-2026-10-18-2` (date 18, startedAt 19:00), `morning-2026-10-18-1` (18, 07:00), `b` (17), `a` (17) → `["a", "b", "morning-2026-10-18-1", "evening-2026-10-18-2"]`.
- newest-first: A `{updatedAt:"2026-10-18T10:00:00.000Z"}`, B `{createdAt:"2026-10-19T00:00:00.000Z"}`, C `{}` → `[B, A, C]`; equal keys keep input order.
- `loadAllTrackers` with `list` failing and `onError` returning `[X]` → X appears in the `list` position before sorting; without onError the list reads `[]`.
- Paging: listRecords answers `{records:[r1,r2], cursor:"c1"}` then `{records:[r3]}` → 2 requests (second with `cursor=c1`), 3 records, rkey = last uri segment.
- `loadSingleton`: getRecord throws `XRPCError(400, "RecordNotFound", …)` → `nil`; `XRPCError(404, nil, "x")` → `nil`; `XRPCError(500, nil, "Could not locate record")` → `nil` (message match); `XRPCError(nil, nil, "offline")` → rethrows; success with no value → `value == [:]`, `rkey == "self"`, `cid == nil` when absent.
- `loadBskyProfileRecord`: any throw → `nil`.
- `createTracker(substrate: .number, fields: ["name":"Run","visibility":"public"])` → record `{ $type: "to.atpota.tracker.number", visibility: "public", name: "Run", createdAt: T, updatedAt: T }`; with no visibility → `"unlisted"`.
- `logNumber(note: "")` → no `note` key; `trackerKind == "number"`.
- `appendEntry(substrate: .dataset, fields: [f])` → no `value` key, `fields == [f]`, `trackerKind == "dataset"`; `.list` → `value == 1`; empty `images` → no key.
- `stripLinkedDone([{id:"a",done:true,doneAt:"t"}, {id:"b",trackerUri:"u",done:true,doneAt:"t"}])` → `[{id:"a",done:true,doneAt:"t"}, {id:"b",trackerUri:"u"}]`.
- `toggleMilestone`: manual `{id:"m",done:false}` → `{id:"m",done:true,doneAt:<now>}`; `{id:"m",done:true,doneAt:"t"}` → `{id:"m",done:false}` (no `doneAt` key); linked `{id:"m",trackerUri:"u"}` → unchanged; written `updatedAt == now`, `$type == project`.
- `mutateProject` twice concurrently on the same project → the second read sees the first write (serialized; assert request order getRecord, putRecord, getRecord, putRecord).
- `projectPercent`: `[{weight:2,done:true},{done:false},{trackerUri:"x"}]` with `resolveDone → true` → `0.75`; without a resolver → `0.5`; `[]` → `0`; `[{trackerUri:"x",weight:0}]` with `resolveDone → nil` → `0`.

### 5.6 `SpaceService`

Every row was computed by driving `src/services/spaceService.js` with fake
agents and clients in node 22 (the space `S` below is
`at://did:plc:owner/space/to.atpota.tracker.group/3kgroup`, `ME` `did:plc:me`).

- `looksUnsupported`: status 404 → true; 501 → true; `(400, "MethodNotImplemented")` → true; `(400, "InvalidRequest")` → **false**;
  `(500, nil, "Unknown XRPC method")` → false; `(nil, nil, "offline")` → false. `looksScopeMissing`: `(403, "ScopeMissingError")`,
  `(400, "InsufficientScope")`, `(403, nil, "Missing required scope \"space:…\"")` → true; `(403, nil, "Forbidden")` → false.
- `capabilityReason`: `{}` → `.envOff`; `{ scopeUnknown: true, spacesEnv: false }` → nil; `{ spacesRefused: true, spacesEnv: true }`
  → `.refused`; `{ spaces: true }` → nil; `{ spaces: false, spacesEnv: true }` → `.notGranted`.
- `probeSupport`, capabilities `spaces: true`, types personal and group, spacesEnv true:
  - a fresh DID → one `listSpaces(spaceType: "to.atpota.tracker.personal", did: <did>, limit: 1)`; 200 → `{ true, nil }`, stored
    `{"v":true}`; the same DID again → no request, `{ true, nil }`.
  - `spaceTypes.personal == false`, group true → the probe is `(spaceType: "to.atpota.tracker.group", limit: 1)` with no `did`; only
    hostedGroup → `(spaceType: "to.atpota.tracker.hostedGroup", limit: 1)`; none → `{ false, .notGranted }`, no request.
  - probe 501 → `{ false, .pds }`, stored `{"v":false,"reason":"pds","at":<ms>}`; a stored `.pds` 23 h old → no request; 25 h → probes.
  - probe `(403, "ScopeMissingError")` → `{ false, .scope, error }`, nothing in storage (memory only).
  - probe 503 → `{ false, nil, error }`, nothing stored. `{ spaces: false, spacesEnv: false }` → `{ false, .envOff }`, no request.
  - `{ scopeUnknown: true, spacesEnv: true }` with nothing cached → `{ false, nil }`, no request, nothing stored; with a stored
    `{"v":true}` → `{ true, nil }`, no request. `force: true` skips the cache (not the capability gate).
- `listSpaces(spaceType: personal, did: ME)` over pages `{ spaces: [a, b], cursor: "c1" }`, `{ spaces: [b, c], cursor: "c1" }` →
  `[a, b, c]` in two requests (`limit 100`, the second with `cursor c1`, then the repeated cursor stops it). With no `spaceType` →
  throws `listSpaces needs a spaceType`.
- `listSpaceRecords(space: S, did: ME, collection: "to.atpota.tracker.entry")`, pages: 1 `{ records: [{ rkey: "3k1", cid: "c1", value:
  {a:1} }, { collection: "x.y.z", rkey: "3k2", cid: "c2" }], cursor: "k1" }`; 2 and 3 a bodyless 500; 4 `{ records: [{ rkey: "3k3",
  cid: "c3", value: {b:2} }], cursor: "k1" }` → requests with `limit` 1000, 1000 (`cursor k1`), 500, 250; rows `S/did:plc:me/
  to.atpota.tracker.entry/3k1` (value `{a:1}`), `S/did:plc:me/x.y.z/3k2` (collection `x.y.z`, value nil), `…/3k3`; `truncated == true`
  (the repeated cursor). Every page a 413 → limits `1000, 500, 250, 125, 100`, then throws the 413. A host that always sends a new
  cursor → exactly 250 page requests, `truncated == true`.
- `spaceReadClosedCode`: `SpaceRefused`/`deleted` → `"deleted"`; `SpaceRefused`/`scope` → nil; code `SpaceDeleted` → `"deleted"`;
  `AppNotAuthorized` → `"app-refused"`; `InvalidClientAttestation` → `"app-refused"`; `SpaceNotFound` → nil;
  `SpaceRefused`/`brand-new` → nil; a 502 → nil. `spaceReadFailureKind`: `SpaceDeleted` → `.definite`; `SpaceNotFound` → `.definite`;
  404 `"Space not found"` → `.definite`; 404 `"Not Found"` → `.transient`; `ScopeMissingError` → `.transient`; `TIMEOUT` →
  `.transient`; `SpaceRefused`/`unsupported` → `.transient`; nil → `.transient`.
- `loadSpaceBundle(did: ME, space: S)` with `time` a 503, `entry` `SpaceDeleted`, `folder` `SpaceNotFound`, `number` one record →
  asked (once each) the six substrates, entry, folder, challenge, challengeParticipant; `failed == [time, entry, folder]` (full NSIDs),
  `failedWhy == { time: .transient, entry: .definite, folder: .definite }`, `failedCode == { entry: "deleted" }`, `truncated == []`,
  one tracker `{ substrate: number, uri: S/did:plc:me/to.atpota.tracker.number/r1, cid: "c", rkey: "r1", space: S, value: { name:
  "Run" } }`. The personal space `at://did:plc:me/space/to.atpota.tracker.personal/self` → only the eight tracker, entry and folder
  collections are asked.
- `readAcrossMembers` normalizes: `{ partial: false, truncated: false, failures: [{ did: "did:plc:x", code: "brand-new" }] }` →
  `partial == true`, the failure kept verbatim; `{ partial: false, truncated: true }` → `partial == true`; `failures: [nil, 3, { did:
  "a", code: "timeout" }]` → `[{ did: "a", code: "timeout" }]`, `partial == true`; a space of another type
  (`at://did:plc:x/space/com.example.other/self`) → throws `(200, "SpaceRefused", refused: "app-refused")` with no request; no
  `readSpace` → throws `Space reads are not available`. The notes listener hears `(S, nil)` after an answer, `(S, "not-member")` after
  that refusal, and nothing after a 502.
- `readCutShort`: `[{ did: a, code: truncated, collections: [c1] }]` → `(a, c1)` true, `(a, c2)` false; `[{ did: a, code: truncated }]`
  → `(a, c2)` true; `[{ did: a, code: timeout, collections: [c1] }]` → false.
- `loadGroupMembers(S)`, the read answering member records (all in the authority's repo `did:plc:owner`) with rkeys `did:plc:mira`,
  `did:web:host.example:8443`, `did:plc:notjoined`, plus one in `did:plc:mira`'s repo (rkey `did:plc:sneak`, ignored), and `writers:
  [did:plc:mira, did:web:host.example%3A8443]`; the owner's `listMembers` answering mira, notjoined and the owner:
  - as `did:plc:mira` → `[{ owner, joined, owner: true }, { did:plc:mira, joined: true }, { did:web:host.example%3A8443, joined: true }]`,
    `partial: false`;
  - as the owner → `[owner, { did:plc:mira, true }, { did:plc:notjoined, false }]`;
  - the read failing (502): as the owner → the same three with mira and notjoined `joined: nil`, `partial: true`; as mira → throws.
  - a read with `writersTruncated: true` (and `partial: true`) → as the owner, notjoined `joined: nil`, `partial: true`; as mira, notjoined left out.
- `loadSpaceChallengeField(space: S, substrate: .number)`, participants a (tracker `S/did:plc:a/to.atpota.tracker.number/t1`), b (the
  same tracker: a's, so b doesn't count) and c (a list tracker) → the first read `collections [challengeParticipant]` with no `dids`;
  the second `[entry, to.atpota.tracker.number]` with `dids [did:plc:a]`; `trackers == [S/did:plc:a/to.atpota.tracker.number/t1]`;
  that tracker's entries in `byEntryTime` order (`2026-10-01` before `2026-10-02`); `partial == true` (the second read's); `writers ==
  [a, b, c]`; three participants. `substrate: .time` with nobody counting → one read only, no trackers.
- `hostedPartFrom(view)` for `group { did: did:plc:grp, handle: rainshadow-riders.opensocial.fyi, displayName: "Rainshadow Riders",
  viewer: { member: true, roles: [member], actions: [space.create] } }`, `members [{ actor: { did: did:plc:mira, handle: mira.test,
  displayName: " Mira " }, roles: [admin] }, { actor: { did: "not-a-did" } }]`, `spaces [{ uri: at://did:plc:grp/space/
  to.atpota.tracker.hostedGroup/self, readableBy: [member] }]`, host `opensocial.fyi` → `uri` that URI, `name "Rainshadow Riders"`, `url
  https://rainshadow-riders.opensocial.fyi`, `canAdd`, `added`, `isPrivate`, `!isOpen`, `memberCount 1`, `vouched true`, `roster [{
  did:plc:mira, mira.test, "Mira", [admin], joined: true }]`. With `readableBy [member, public]`, a `javascript:` url, no viewer and
  `basic.memberCount 12` → `isPrivate false`, `isOpen true`, `url https://g.opensocial.fyi`, `vouched nil`, `memberCount 12`.
- `loadHostedGroups(also: [did:plc:g3, did:plc:g1, "junk"])` with the list `[g1 (memberCount 4), g2]` (`truncated: true`), g2's
  `getGroup` refused `unknown-host`, g3's a 502 → rows `g1 { listed, .ready, memberCount 4 }`, `g2 { listed, .refused, refused:
  "unknown-host" }`, `g3 { listed: false, .error }` (junk dropped), `truncated: true`, `partial: false`. `all: false, also: [g1]` → no
  `getActorGroups`, one `getGroup`, `g1 { listed: false, .ready }`.
- `ensurePersonalSpace(did: ME)`: createSpace throws `SpaceAlreadyExists` → `at://did:plc:me/space/to.atpota.tracker.personal/self`;
  its body `{ spaceType: "to.atpota.tracker.personal", skey: "self", policy: { $type: "com.atproto.personalspace.policy" } }`.
  `createGroupSpace(did: ME)` → body `{ spaceType: "to.atpota.tracker.group", policy: { $type: "com.atproto.memberspace.policy",
  publishMembers: true } }` (no `skey`), the answer's uri.
- `loadSpaceLabel(S)`: the read is `[folder, challenge]` with `dids [did:plc:owner]`; records (all the owner's) `[challenge "League",
  folder " ", folder " Family "]` → `"Family"`; `[challenge "League"]` → `"League"`; a folder in a member's repo only → nil. A hosted
  space with `group { displayName: "", handle: g.opensocial.fyi }` → `"g.opensocial.fyi"`, no read; without a group → nil.
- `writeSpaceDescriptor(name: 250 × "a", rkey: "r1")` → `name` has 200 UTF-16 units; keys `$type, name, members, visibility,
  createdAt, updatedAt`; `space.putRecord({ space: S, repo: ME, collection: to.atpota.tracker.folder, rkey: "r1", … })`.
- `putMember(S, did: did:plc:x, me: ME)` → throws `NotSpaceOwner` with `Only the person who made this group can change who’s in it.`;
  `me: did:plc:owner` for the owner's own DID → no request; for `did:plc:x` → `putMember { space: S, did: did:plc:x, read: true,
  write: true }`.

### 5.7 `ConnectionService`

- 45 available pages, default cap → exactly 40 requests, `capped == true`; 3 pages → `capped == false`.
- `stopBefore` set and the first page's last record a TID whose time is before it, with a cursor left → one request, `capped == false`, `oldest.at` that time; a last rkey that isn't a TID never stops the read early (`oldest.at == nil`).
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

- `searchActorsTypeahead("  ")` → `[]`, no request, `onError` not called; a 500 → `[]` and `onError` hears `"HTTP 500"` once; a thrown request → `[]` and `onError` hears that error; a 200 → `onError` not called; actors lacking `displayName` → `""`.
- `getProfiles` of 26 unique DIDs plus `nil`, `""` and a duplicate → 2 requests in order (25 actors, then 1); a chunk answering 500 is skipped, the other's profiles kept.
- `loadBskyFollows(max: 200)` with pages of 100 + cursor → limits `100`, `100`, stops at 200; `max: 150` → `100`, `50`; an empty page stops; the first page 500 → `{ [], answered: false }`; the second page throwing → the first page's follows, `answered: true`.
- `loadPublicTrackerNames` of 120 DIDs → 3 queries (50, 50, 20) with `limit` 400, 400, 160; a failing chunk leaves `answered` true when another answered.

### 5.10 `FeedService` (from `check-preview-social.mjs`'s hidden-rule checks + computed)

- `loadBlockEdges(V)` with rows `[{did:V, subject_did:A}, {did:B, subject_did:V}, {did:V, subject_did:null}]` → `{ outgoing: {A}, incoming: {B} }`; the query is `select=did%2Csubject_did&or=%28did.eq.V%2Csubject_did.eq.V%29`; an error answer → empty edges and `onError` once; no AppView or no viewer → empty edges, no request, no `onError`.
- `loadBlockExclusion(viewer: V, extra: [E], localOutgoing: false)`, rows `[{did:V, subject_did:A}, {did:B, subject_did:V}]` → `{E, A, B}`; `localOutgoing: true` sends the SAME `or=` query and returns `{E, B}`; no AppView → `{E}`; an error answer → `{E}` and `onError` once.
- Blocks fail closed: `loadGlobalFeed` whose block read answers an error → `[]`, `onError` hears the block error, NO entry query; the same for `loadUserFeed` (`[]`) and `loadFollowingFeed(followees: ["a","b"])` (`{ [], 2, hasMore: false }`); with no followees and the block read failing → `followingCount nil` (unknown, never 0); `loadEngagement` whose block read fails → `{ 0, false, [] }` and `onError` once even though the likes and comments answered; `loadNotificationsResult` whose block read fails → `{ ok: false, items: [] }`.
- `loadNotificationsResult(V, blockedDids: [], localOutgoing: false)` with block rows `[{did:V, subject_did:A}]` and notifications from actors `A`, `C` → `{ ok: true, items: [C] }`; `localOutgoing: true` → `[A, C]` (the store's empty list is then the whole of your blocks).
- `loadRelationship(V, V)` → `{nil, nil}`, no request; error answers → `{false, false}`; a thrown request → `{nil, nil}`.
- `loadUserFeed(did: X)` where X is in the exclusion set → `[]` with no entry query and no `onError`; its entry query answering an error → `[]` and `onError`.
- `loadFollowingFeed` with no AppView and `followees ["a","a",""]` → `followingCount == 2`, `hasMore false`; all targets blocked → `{ [], 0, false }`, no entry query; no followees and `loadFollowingDids` answering an error → `{ [], nil, false }` and `onError`.
- `feedCursor({ indexed_at: "2026-10-18T19:20:00.123456+00:00", uri: "at://did:plc:a/to.atpota.tracker.entry/3k" })` → `"2026-10-18T19:20:00.123456+00:00|at://did:plc:a/to.atpota.tracker.entry/3k"`; missing either → nil. A `before` whose uri part holds `,` → the bare `indexed_at=lt.` form; whose `indexed_at` part holds `(` → no cursor at all.
- Following over 101 targets → two key reads (`select=uri,indexed_at`, 100 and 1 DIDs), then the page's rows `select=*&uri=in.(…)` 50 URIs a read; `hasMore` true when a part sent `limit` keys, even when fewer than `limit` rows came back.
- `loadFollowCounts` with the followers count answering an error and following `5` → `{ 0, 5 }` and `onError` once; both answering → no `onError`. `loadFollowingDids`, `loadFollowerDids`, `loadPublicTrackers`: an error answer → `[]` and `onError`; no AppView → `[]`, no `onError`.
- Enrichment of entry row `{uri:U, did:"did:plc:m", handle:"m.test", tracker_uri:"T", tracker_kind:null, entry_date:"2026-10-18", value:5, created_at:null, indexed_at:"2026-10-18T19:00:00+00:00", record:{images:[{alt:"a"}]}}` with tracker row `{uri:"T", name:"Run", kind:"number", scale:0, unit:null, record:{scale:1, unit:"km", color:"moss", goal:{type:"reach"}}}`, no profile, no level, likes `[{subject:U, did:V}, {subject:U, did:BLOCKED}]`, comments `[{subject:U, did:"did:plc:s"}]`, exclusion `{BLOCKED}` →
  `actorHandle "m.test"`, `actorName "m.test"`, `actorAvatar ""`, `actorXp nil`, `actorFlair ""`, `actorSupporter false`, `substrate "number"`, `inputMethod nil`, `name "Run"`, `color "moss"`, `unit "km"`, `scale 1`, `goal {type:"reach"}`, `date "2026-10-18"`, `value 5`, `createdAt "2026-10-18T19:00:00+00:00"`, `images [{alt:"a"}]`, `likeCount 1`, `likedByMe true`, `commentCount 1`, `engagement nil`, `fields nil`.
- A tracker row missing → `name "a tracker"`, `substrate` from the entry or `"number"`.
- `loadEngagement` drops an excluded liker and commenter; `comments[i].createdAt` falls back to `indexed_at`; the comments answer erroring with the likes fine → `{ 0, false, [] }` and `onError` once.

### 5.11 `ChallengeService`

- `countChallengePeople`: `Content-Range */214` → `{214, true, false}`; a count of `2.7` (decoded) → `2`; `-3` → `0`; an error → `{nil, false, true}`; a space URI or `nil` → `{nil, false, false}`, no request.
- `loadOpenChallenges(exclude: [u4], blocked: [dB], viewerDid: "did:plc:v")` over upcoming rows
  `u1 {substrate:"game"}` (dropped), `u2 {substrate:"number", allowlist:["did:plc:v"]}` (kept), `u3 by dB` (dropped), `u4` (dropped), `u5 {substrate:"time", allowlist:[]}` (kept), `u6 {substrate:"list", allowlist:["did:plc:z"]}` (dropped)
  → `[u2, u5]`, then the running query fills to 6; `value` for a row with `record: null` is `{ name }`; `joined` from one count each (an error → 0).
- `firstFollowedIn(u, ["x", "did:plc:a", "did:plc:a"])` → `did=in.(did:plc:a)`; no rows → `nil`.
- `loadChallengeStandings` rows decode `total` from an integer or a decimal number; `rank_by` passes through.

### 5.12 Leveling, referrals, supporters, reports

From `scripts/check-referrals.mjs`, `scripts/check-moderation.mjs`, `scripts/check-social-models.mjs`:

- `toLevel({did:"d", handle:null, xp:"120", equipped_badge:null})` → `{d, nil, 120, ""}`; `xp: "abc"` → `0`; the leaderboard drops `xp == 0` rows.
- `loadLevel`: `[]` (no row) → `nil`, no `onError`; an error answer or a throw → `nil` and `onError` once. `loadLeaderboard`: an error answer → `[]` and `onError`; no AppView → `[]`, no request, no `onError`.
- `UserLevelCache.level(for:)`: a failed `loadLevel` → `(nil, true)` and a second call makes a second request; a `[]` answer → `(nil, false)`, cached (no second request); `prime(["did:plc:a": L])` → `cached("did:plc:a") == .some(L)`, `cached("did:plc:b") == .none`.
- `ReferralLadder.tier`: 0 → nil, 1 → Friend, 2 → Friend, 3 → Advocate, 9 → Advocate, 10 → Ambassador, 24 → Ambassador, 25 → Champion, 99 → Champion (equals `referralSteps()`' ranks: `[(1,"Friend"),(3,"Advocate"),(10,"Ambassador"),(25,"Champion")]`).
- `perks(3)` → `{3, 300, premiumSchemes true, supporter false, "Advocate"}`; `perks(10)` → `supporter true`, `"Ambassador"`; `perks(-4)` → `{0, 0, false, false, nil}`.
- `nextReward(0)` and `(2)` → `{3, "all premium color schemes"}`; `(3)`, `(9)` → `{10, "supporter perks, free"}`; `(10)` → nil.
- `readReferralCount`: error answer → nil; thrown → nil; no row → 0; `{referrals: 4}` → 4; no AppView → nil. `loadReferralCount` error → 0.
- `buildInviteLink(handle: "@alex.bsky.social")` with web origin `https://app.example` → `https://app.example/?ref=alex.bsky.social`; with `path: "challenge/x"` and params `[("c","at://did:plc:a/to.atpota.tracker.challenge/1"), ("e","")]` → `https://app.example/challenge/x?ref=alex.bsky.social&c=at%3A%2F%2Fdid%3Aplc%3Aa%2Fto.atpota.tracker.challenge%2F1`.
- `captureRef(from: https://app.example/?ref=mira.bsky.social)` → `"mira.bsky.social"`, stored under `tracker-pending-ref`; a URL without `ref` → the stored value.
- `readSupporterSet(["did:plc:a","did:plc:b"])` answering `[{did:"did:plc:a"}]` → `{"did:plc:a"}`; an error answer → nil; thrown → nil; no AppView → nil (even for `[]`); `[]` with an AppView → `[]`, no request.
- `fetchSupportInfo`: 200 `{success:true, authenticated:true, stripeConfigured:true, supporter:{active:true,tier:"monthly",source:"stripe"}}` → `{ok:true, supporter:{true,"monthly","stripe"}, stripeConfigured:true}`; 200 `{success:true, supporter:null, stripeConfigured:true}` → `{ok:true, supporter:nil, true}`; 503 → unknown; 200 non-JSON → unknown; 200 `{success:false}` → unknown; no token → unknown and no request; `stripeConfigured: "yes"` → nil.
- `ReportService.reasons.map(\.value)` == `["spam","harassment","inappropriate","misleading","other"]` (== backend `REASONS`); `detailsMax == 1000`; `subjectLabels == ["account":"account","tracker":"tracker","entry":"entry","challenge":"challenge"]`; `subjectLabel("entry") == "entry"`, `subjectLabel("nope") == "content"`, `subjectLabel(nil) == "content"`.
- `submitReport` body for `{type:"entry", uri:U, did:D, collection:"to.atpota.tracker.entry"}`, reason `spam`, details 1200 × "x" → `details` has 1000 units; details `""` → `"details": null`; `subject == nil` → no `subjectType` key (JSON drops undefined) and nulls for the rest.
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

### 5.14 Reminders (`ReminderMathTests`, from `backend/scripts/check-push.mjs`, `scripts/check-reminders.mjs` + computed)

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
- Planner: `LocalReminderPlanner(horizonDays: 7).plan([LONDON_EVENING], now: 2026-10-18T19:20Z)` → 14 requests, first `checkin.evening.2026-10-18.2` at `2026-10-18T19:30Z`, second `checkin.evening.2026-10-19.1` at `06:00Z`, last `checkin.evening.2026-10-25.1` at `2026-10-25T07:00Z` (after the clocks go back); with `pausedUntil 2026-10-20T00:00Z` → 11, first `2026-10-20.1`; an occurrence marked finished drops exactly its request; a `limit` of 5 keeps the 5 earliest across all schedules.

### 5.15 Backend tests to add with the native-redirect change (Node, `backend/scripts/check-native-auth.mjs`)

With `FRONTEND_URL=https://app.example`, `NATIVE_REDIRECT_URIS=to.atpota.tracker://oauth/callback`:
- `isAllowedNativeRedirect("to.atpota.tracker://oauth/callback")` true; `"to.atpota.tracker://oauth/callback?x=1"`, `"to.atpota.tracker://oauth/callback#f"`, `"to.atpota.tracker://evil/callback"`, `"to.atpota.tracker://oauth/other"`, `"other://oauth/callback"`, `"https://app.example/"` false.
- `isAllowedFrontend("to.atpota.tracker://oauth/callback")` false; with `FRONTEND_URL=to.atpota.tracker://x` still false (opaque-origin guard); `isAllowedRedirect("https://app.example/s?x")` true.
- `loginPlan({ handle: "x.test", redirect_uri: "to.atpota.tracker://oauth/callback" }, { isAllowedFrontend: config.isAllowedRedirect, … })` → a plan whose `state.redirect_uri` is the native URL; `redirect_uri: "evil://x"` → `{ status: 400 }`. (Today, with `isAllowedFrontend`, the native URL is the 400.)
- callback success with appState `{ redirect_uri: "to.atpota.tracker://oauth/callback" }` → `302 Location: to.atpota.tracker://oauth/callback?session=<64 hex>&did=<did>`.
- `callbackFailureRedirect` with `isAllowedFrontend: config.isAllowedRedirect` (rows run in node 22 with a stand-in admitting the native URL):
  `access_denied`, `Denied`, appState `{ redirect_uri: <native>, handle: "x.test", spaces: "on" }` →
  `{ kind: "error", location: "to.atpota.tracker://oauth/callback?error=access_denied&error_description=Denied" }`;
  `invalid_scope`, `nope`, the same appState → `{ kind: "retry-without-spaces", location: "https://<backend>/oauth/login?handle=x.test&redirect_uri=to.atpota.tracker%3A%2F%2Foauth%2Fcallback&spaces=off&fallback=scope", remembered: true }`;
  no appState → `https://app.example/?error=expired` (an unknown state still lands on the web app, §2.5).
- the `?error=` request is answered without the 8 s replay wait (already true of `callback.js`); a replay of the same callback (same UA) within 5 min → the same native Location.

## 6. Open questions (for the owner)

1. **Native callback**: the scheme is settled (00 A1 and §7 C-15: `to.atpota.tracker://oauth/callback`, read from `AppConfig.oauthCallbackURL`; a universal link instead would be a later change). Still open: whether to add the attempt's nonce to the native redirect (§2.5 "Optional hardening": a small backend change that closes the one case the web's `?signin=` nonce covers and the auth session alone does not); and whether to add the one-time code exchange instead of `?session=` in the redirect.
2. **Sign-out scope**: `/oauth/logout` deletes every frontend session of the DID, so signing out on the iPhone signs the web app out too (and vice versa). Keep, or add a "this device only" logout?
3. **30-day fixed session**: the BFF token never renews; users re-sign-in monthly on every device. Add sliding expiry or a renew endpoint?
4. **Reminders**: confirm local notifications replace web push on iOS (no APNs in the backend; D-1 then holds without exception) and the native copy (spec 11 §7.4).
5. **Supporters on iOS**: decided by the owner on 2026-10-20 (00 §8 I-6): StoreKit 2 subscriptions and App Store Server Notifications, specified in `24-supporters-storekit.md` (its `sql/026_supporters_apple.sql` turns `trackerapp_supporters` into a view). Stripe's success and cancel URLs still point at the web app's `/settings`.
6. **Web origin on iOS**: invite links, `/s` share URLs and OG image URLs need the web app's public origin (`VITE_APP_URL`); confirm the production URL and whether those links should open the iOS app as universal links.
7. **AppView/PLC overrides**: expose the custom AppView and PLC directory settings in iOS Settings (the web reads them from localStorage only)?
8. **`or` filter quoting**: block exclusion embeds the viewer DID unquoted in `or=(did.eq.<did>,…)`; a `did:web` with dots may parse differently in PostgREST. Keep parity or quote?
9. **The nonce on the native redirect** (00 §8 I-10) stays open: v1 ships without it (question 1). Since this branch the backend keeps the return address's query on every redirect, success and error, so adding it is the one `isAllowedNativeRedirect` change §2.5 describes.
10. **A native trip whose state is unknown** (an expired or spent callback with nothing to replay) still lands on `FRONTEND_URL` inside the sheet (§2.5). Accept (the person closes the sheet), or teach the callback to send an unknown-state error to a native redirect named some other way (it has no app state to read one from)?
11. **The head gate's host** (02 §2.5, `LiveStoreServices.latestCommitRev`): the web fetches `getLatestCommit` straight from the PDS address the account's own DID document names, with none of the host rules the backend's outbound calls keep to (https on the default port, public addresses only). The port does the same (the address is the signed-in account's own host, and the answer only skips reads). Apply the backend's rules on iOS too, or keep parity?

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
  are right, but the user-facing copy should not say "signed out" for it.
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

### 2026-10-31: refresh against the web at `origin/main` (efc5032)

The specs above were written from 80b1978 (2026-10-19). This pass read, at
efc5032 with `git show`, `oauth-client-backend.js`,
`backend/api/oauth/callback.js`, `backend/lib/config.js`,
`src/services/{feedService,levelingService,notificationService,bskyService,referralService}.js`
and their callers that fix the contract (`src/hooks/{useOwnRecords,useUserLevel,useActorSearch,useChallengeBlocks}.js`,
`src/utils/ownRecords.js`, `src/state/notificationStore.js`), plus
`git diff 80b1978 efc5032` for every other file in this spec's scope (no
lexicon or SQL change; the backend changed only `callback.js` and a comment
in `config.js`). Re-run in node 22: `withError`'s outputs (§2.4.2, §5.15),
and every new §5.9, §5.10 and §5.12 service vector against the efc5032
modules driven by a scripted fake Supabase client and a fake `fetch`
(scratchpad only). Swift was not compiled in this pass (no `swiftc` on this
machine).

Changed:

1. Sign-in nonce (2614341, a security fix). §1.1 gains `SIGN_IN_KEY`,
   `SIGN_IN_KEEP`, `SIGN_IN_WINDOW_MS`, `CALLBACK_PARAMS`,
   `addPendingSignIn`, `claimPendingSignIn`, `readCallbackQuery`,
   `_startSignIn`, `_claimSignIn`; §2.2 step 2 and `signIn` describe the
   web's nonce. New in §2.5, required: a sign-in completes only through
   `AuthSession.login`, from the URL the completion handler of the
   `ASWebAuthenticationSession` started for that `SignInAttempt` returned,
   at most once; any other URL is dropped unread. §3.4 adds `SignInAttempt`,
   `beginSignIn`, `abandonSignIn`, and makes `completeSignIn(callbackURL:attempt:)`
   internal; §5.2 rows 2 to 4 take the attempt and rows 22 to 25 are new.
   The in-sheet case the web's nonce covers and the auth session does not is
   written down, with a nonce on the native redirect as recommended
   hardening (§6 question 1).
2. `withError` (2614341): §2.4.2's two error redirects, §2.5's callback patch
   (rebased on the helper) and step 3's decoding note; §5.15's web-appState
   and unknown-state vectors are now `https://app.example/?error=Denied` and
   the `+`-encoded sentence.
3. Blocks fail closed (ab28f85, ff6e599): `loadBlockEdges` is new and always sends the
   `or=` query; `localOutgoing` only drops the outgoing half and comes from
   the own-records state, never a hard-coded `true`; the three feeds,
   `loadEngagement` and `loadNotificationsResult` fail on a failed block
   read. §1.13, §2.6's table row, §2.8.7, §2.8.11, §3.8, §5.10.
4. `onError` on `loadFollowingDids`, `loadFollowerDids`,
   `loadPublicTrackers`, `loadFollowCounts`, `loadUserFeed`,
   `loadEngagement`, `loadLevel`, `loadLeaderboard` and
   `searchActorsTypeahead` (7a9bedc, acdac79, ab28f85). §1.11, §1.13, §1.16, §2.8.5,
   §2.8.7, §2.8.10, §3.8 (`ReadFailure`), §5.9, §5.12.
5. Not in the drift report: `hooks/useUserLevel.js` (acdac79, ab28f85) no
   longer caches a failed level read (`retry`, read again on reconnect). §3.8
   `UserLevelCache.level(for:)` now returns `(level, failed)` and caches only
   answers; §5.12 vector added. This reverses the 2026-10-20 "Added" note
   above (failed reads cached as known-none).
6. Signed-out public pages (D-22): §2.7 says the public-host and AppView
   reads need no session and what a visitor's read leaves out.
7. From the other specs (cross-file pass, same day). The callback URL is
   settled on 00's `to.atpota.tracker://oauth/callback` (00 A1, §2, C-15,
   and its rename table): every URL in §2.5, §3.2 and §5 now uses it, and
   §6 question 1 keeps only the nonce and the code exchange (11 names only
   `AppConfig.oauthCallbackURL`). The new forms were re-run in node 22:
   `new URL` parses host `oauth`, path `/callback`; `withError` gives
   `to.atpota.tracker://oauth/callback?error=Authentication+failed%3A+x+y`;
   `isAllowedNativeRedirect` keeps the §5.15 true and false rows.
8. `AuthSession` gains `signedOut` (the web's `useSignedOut`, read by 11
   §2.15 and the public pages), `login(_:returnTo:)` (11 §11; the web's
   `redirectPath`, held in memory and never sent), `returnTo` and
   `takeReturnTo()`; §2.5 items 1 and 4 and §5.2 row 25 follow.
9. §1.1 says iOS ports none of the web's nonce storage and that
   `completeSignIn` takes a URL only from the auth session this
   `AuthSession` started (00 C-15, I-10; 02 §3.9 cites §2.2 and §2.5 for
   the rule). §2.2 step 2, §2.5 step 3, the `withError` patch and §5.15
   already said so (items 1 and 2).

Left for the spaces pass (unchanged here): the agent's `com.atproto.space.*`
and `simplespace` rows, `readSpace`, `/spaces/read`, the `space:` scopes and
`ENABLE_SPACES`, the proxy's space NSIDs, `spaceService`, `SpaceService`,
§5.6, and the space-credential 401s in §2.3.

Verified the same day, hunk by hunk, against `origin/main` (efc5032):
`oauth-client-backend.js` (the nonce helpers, `initialize`, `signIn`),
`backend/api/oauth/{callback,login}.js`, `src/services/{feedService,levelingService,notificationService,bskyService}.js`,
`hooks/{useOwnRecords,useUserLevel,useActorSearch,useSignedOut,useAuth}.js`,
`utils/ownRecords.js` and the cited lines of plan.md, spec.md and
decisions.md. Re-run in node 22: `readCallbackQuery` on repeated keys, and
`withError` and the success redirect for §2.4.2 and §5.15. Every quoted
string matches. Corrected:

- §1.1 `readCallbackQuery`: "the later value winning for a repeated key"
  holds only after the second `?`; a key repeated before it keeps its first
  value (`?signin=a&signin=b` gives `'a'`).
- §1.13: the `onError` paragraph had been put inside the table, cutting off
  the `FEED_SUBJECT_COLLECTION` row; the row is back in the table and the
  paragraph follows it.

Names used here and in 00 (C-15, §3), 02, 11, 13 and 23 agree
(`login(_:returnTo:)`, internal `beginSignIn`/`abandonSignIn`/
`completeSignIn(callbackURL:attempt:)`, `signedOut`, `takeReturnTo()`,
`UserLevelCache.level(for:)` → `(level, failed)`, the `localOutgoing`
parameters, `searchActorsTypeahead(…, onError:)`). No spaces-layer text
changed.

### 2026-11-01: pass 2, spaces on the October 29 alpha, Open Social groups and this branch's other service changes

Written against this branch's code (HEAD `cd47124`), read in full or hunk by
hunk: `oauth-client-backend.js`, `src/services/{spaceService,feedService,
supabase,challengeService,connectionService,supporterService,trackerService}.js`,
`src/constants/spaces.js`, `src/utils/spaceUri.js`, `src/hooks/useAuth.js`,
`src/state/trackerStore.js` (`retryable`, `holdsSpaceOp`, `HELD_SPACE_CODES`),
`backend/api/oauth/{login,callback,session,logout,proxy,upload-blob}.js`,
`backend/api/spaces/read.js`, `backend/api/groups/host.js`,
`backend/api/stripe/{create-checkout-session,status}.js`,
`backend/lib/{config,restore,groupHost,oauth-client}.js`, the parts of
`backend/lib/spaces.js` this file cites (refusals, grants, coverage, the
proxy rules, `validateReadRequest`, the caps, the credential cache, the
writer and record reads, `READ_FAILURE_CODES`), `backend/lib/stripe.js`'s
return helpers, `backend/vercel.json`, and `sql/025_review_fixes.sql`'s feed
view and leaderboard. Re-run in node 22 (scratch scripts only): every §5.6
row against `spaceService.js` with fake agents and clients;
`normalizeCapabilities`, `readCallbackQuery`, `readSpace`, `groupHost` and
`fetchJson` against a fake `fetch` (the §5.2 rows 3, 12, 26 to 30); the
backend's exported pure functions (`callbackFailureRedirect`, `loginPlan`,
`isScopeRefusal`, `buildOAuthScope`, `checkProxyCall`, `spaceCallTimeoutMs`,
`validateReadRequest`, `buildCapabilities`, `failureOf`,
`validateGroupHostRequest`, `hostedSpaceUri`, `didWebFor`, `transientBody`)
for §2.4.1 to §2.4.7, §2.4.13, §2.5 and §5.15; the §5.4 query strings with the
installed `@supabase/postgrest-js` (2.118.0 in `node_modules`; the lockfile
pins 2.108.2, whose query building the strings assume unchanged).
`node scripts/check-spaces.mjs`: 157 passed. No Swift was compiled (no
toolchain here).

Changed:

1. Spaces (ios-drift §16, the 03 rows): §1.1's agent rows are the alpha's
   (`com.atproto.space.*` with `createSpace`/`updateSpace`/`deleteSpace`/
   `getSpace`/`clearRecords`, `com.atproto.memberspace.*`; no `simplespace`,
   no credential methods); `readSpace(…, { dids, record })` and `groupHost`
   are new members; §1.8 and §2.8.2 rewritten from `spaceService.js` (probe
   with `capabilityReason`, `scopeUnknown` and per-DID caching; policies;
   `listSpaceRecords` to the end, 1000 a page, the halving retry and the
   250-page cap with `truncated`; `spaceReadClosedCode` and
   `spaceReadFailureKind`; `loadSpaceBundle`'s `failedWhy`, `failedCode`,
   `truncated`; `readAcrossMembers`' normalization; `loadGroupMembers`;
   the hosted-group reads; the two-read board with `readParticipants`);
   §2.4.5 the proxy's allow-list and the alpha's outputs; §2.4.7
   `/spaces/read` (both forms, the answer with `writers`, `partial`,
   `truncated`, `writersTruncated` and `failures` with codes and
   collections, the refusals, the statuses); §2.4.13 `/groups/host` and
   §2.4.14 the restores are new; §2.4.3 `capabilities`; §2.4.11 the spaces
   config and scope strings; §3.1, §3.4, §3.5, §3.8 and §5.6 follow.
2. The error model (§2.3): which 401s end a session, the 503
   `VALIDATION_TRANSIENT_ERROR` never a sign-out on any endpoint, `bodyless`,
   refusals that throw at status 200, the deadlines and `TIMEOUT`, the held
   space codes. `XRPCError` gains `refused`, `bodyless` and `.timeout` (00
   §3.5 follows).
3. Sign-in: `login.js` reads only its listed params (nothing passes through
   now) and falls back to the base scope on PAR's `invalid_scope`;
   `callback.js` runs the library on an error too and sends every failure to
   the trip's own return address (nonce kept) with `error` a code and
   `error_description` beside it, or retries without spaces; §2.2 step 2
   reads `error_description` (`authErrorDescription`). §2.5's backend patch
   is now one line in each handler (`isAllowedRedirect`), with the native
   outcomes computed; §5.15 rewritten.
4. `AuthSession` gains `capabilities`, `authErrorDescription` and the early
   sign-in (`useAuth.js#signInEarly`), and `SignOutCoordinator` two members
   for it (`holdLoadsUntilAnswered`, `resetAfterEarlySignIn`).
5. Not spaces, this branch: the AppView client is a bare postgrest-js
   client, one attempt, a 15 s deadline over the body (§1.6, §2.6, §5.4);
   the feeds read `trackerapp_feed_entries` ordered and paged on
   `(indexed_at, uri)`, Following reads in parts past 100 accounts and
   says `hasMore`, `followingCount` may be unknown, `loadUserWeek` is new
   (§1.13, §2.8.7, §5.10); standings order by `score` (§2.6, §2.8.8);
   `listForeignRecords` takes `stopBefore` and answers `oldest` (§1.9,
   §2.8.3, §5.7); `membership` joins `TRACKER_COLLECTIONS` and entries file
   through `entryForStore` (§1.7, §2.8.1); `/oauth/upload-blob` answers in
   the proxy's codes (§2.4.6); Stripe's checkout and portal take the session
   token and answer a form with 303s (§1.20, §2.4.10).

Supersedes the 2026-10-31 entry's "Left for the spaces pass" list. Pending
in the code round as this was written (wave 6b, described here as the code
stands): E1 (`loadGroupMembers`' `joined` past a cut writer list) landed
while this pass ran and §2.8.2 and §5.6 follow it; E2 to E10 touch no
service contract in this file.

### 2026-11-01: final cross-check against 00, 01 and 02

Line numbers in this entry are `a1a2ca3`'s (the last code round's working
tree when it was written, since committed).

- §3.4 `BFFClient` lists `restoreEarly()` (the early sign-in's internal
  restore, which `AuthSession.start` already named).
- §3.8 `LiveStoreServices` says how it answers 02's head gate
  (`repoPds(did:)` over `describeRepo` and `extractPdsEndpoint`, throwing on
  a failed call; `latestCommitRev(pds:did:)` straight to the PDS with the 3 s
  abort, `trackerStore.js:768-799`) and names `LiveSpaceStoreServices`, 02
  §3.8's seam over `SpaceService` and `BFFClient`.
- §6: question 5 (supporters on iOS) is marked decided (I-6, 24); new
  question 11 (host rules for the head gate's fetch).
- Re-checked against the code: the four deadlines
  (`oauth-client-backend.js:212-219`), the proxy's 58 s and `clearRecords`'
  55 s (`backend/api/oauth/proxy.js:51-55`), `/spaces/read`'s answer and
  `READ_FAILURE_CODES` (`backend/lib/spaces.js:1094`), the 503
  `VALIDATION_TRANSIENT_ERROR` bodies, `SPACE_LIST_LIMIT`/`MIN`/`MAX_PAGES`
  (`spaceService.js:433-437`) and `hostedPartFrom` (:633). No em dash is
  left in this file (five went: a heading, two list items and two comments).
