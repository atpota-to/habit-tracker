# 03 · Services, network and the backend contract (iOS port spec)

Scope: everything the web app uses to talk to the outside world, and the
backend contract it relies on.

| Area | Files read in full |
|---|---|
| BFF auth client | `oauth-client-backend.js` (and its caller `src/hooks/useAuth.js` for the singleton rules) |
| Services | `src/services/{bskyService,challengeService,connectionService,discoveryService,feedService,friendsService,levelingService,notificationService,postService,pushService,referralService,reportService,spaceService,supabase,supporterService,trackerService}.js` |
| Identity / hosts | `src/utils/{appViewService,plcDirectoryService,didResolver,versionService,updateGate}.js` |
| Web share page | `api/share.js` (the `/s` page's destination: which params it keeps) |
| Backend HTTP | `backend/api/oauth/{login,callback,session,logout,proxy,upload-blob}.js`, `backend/api/spaces/read.js`, `backend/api/moderation/report.js`, `backend/api/push/{config,send,subscription}.js`, `backend/api/stripe/{create-checkout-session,create-portal-session,status,webhooks}.js`, `backend/api/appstore/{account-token,verify,notifications}.js` (S0.7; spec 24 §5.7), `backend/api/{client-metadata,jwks}.js`, `backend/vercel.json` |
| Backend libs the contract depends on | `backend/lib/{config,oauth-storage,oauth-client,spaces,stripe,push,push-schedule,push-store,supabase,ttl-cache}.js` |
| SQL the frontend reads | `sql/001`…`sql/025` (every table, view and RPC named below) |
| Check scripts | `scripts/check-moderation.mjs`, `scripts/check-referrals.mjs`, `scripts/check-sharing.mjs` (postService part), `scripts/check-reminders.mjs`, `scripts/check-social-models.mjs` (reportService part), `scripts/check-preview-social.mjs` (PostgREST + hosts parts), `scripts/check-shell.mjs` (the sign-in nonce groups and `/s`), `backend/scripts/check-push.mjs` |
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

### 1.1 `oauth-client-backend.js` — `class BackendOAuthClient`

Constants:

| Name | Value | Purpose |
|---|---|---|
| `SESSION_PREFIX` | `'tracker-backend-session-'` | localStorage key prefix: one BFF token per DID |
| `ACTIVE_DID_KEY` | `'tracker-backend-did'` | the active account pointer |
| `PROFILE_PREFIX` | `'tracker-backend-profile-'` | last confirmed `{ session, capabilities }` per DID, for an offline cold launch |
| `SESSION_CHECK_TIMEOUT_MS` | `8000` | `/oauth/session` timeout before launching offline |
| `SIGN_IN_CODES` | `{ FRONTEND_SESSION_INVALID: 'expired', OAUTH_SESSION_MISSING: 'reauth' }` | the two 401 codes that mean "sign in again" |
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
`agent`, `authError`, `capabilities` (`{ spaces: false }` default), `offline`,
`needsSignIn`, `signInReason` (`'expired' | 'reauth' | null`), `_listeners`
(Set), `_revalidating` (single-flight promise).

| Member | Signature | Purpose |
|---|---|---|
| `onChange` | `(fn) => unsubscribe` | subscribe to status changes |
| `_emit` | `() => void` | call every listener with `getStatus()`, swallowing listener errors |
| `getStatus` | `() => { offline, needsSignIn, signInReason, session }` | current status snapshot |
| `_setSignIn` | `(reason: 'expired'\|'reauth'\|null) => void` | set needsSignIn/signInReason; emits only on a change |
| `_failure` | `(res, data, fallback) => Error{code,status}` | turn a failed backend response into an Error; raises needsSignIn on the two session 401s |
| `_noteSuccess` | `() => void` | after a successful proxy call: clear `'reauth'`; if offline, `revalidate()` (fire and forget) |
| `_readProfile` / `_writeProfile` / `_clearProfile` | `(did)` | the per-DID profile cache |
| `_enterOffline` | `() => { authenticated: true, session, offline: true }` | sign in on the saved token without the backend's word |
| `_applySession` | `(data) => void` | apply a confirmed `/oauth/session` answer |
| `_checkSession` | `() => Promise<{ res, data }>` | `GET /oauth/session` with the 8 s abort timeout; throws on network error/abort |
| `_tokenFor` / `_setToken` / `_clearToken` | `(did[, token])` | token storage with the active pointer |
| `_startSignIn` | `() => nonce` | a fresh nonce added (`addPendingSignIn`) to the first store that takes the write; the nonce is returned even when none does |
| `_claimSignIn` | `(nonce) => bool` | `claimPendingSignIn` against every store, each store's list rewritten; true when any held it |
| `initialize` | `() => Promise<{ authenticated, session, offline? }>` | consume a callback redirect this browser started (its `?signin=` nonce) or restore the saved token, then validate |
| `revalidate` | `() => Promise<status>` | ask the backend about the saved session again; never signs out |
| `signIn` | `(handle, { redirectPath }?) => void` | note a nonce, then navigate to `${backend}/oauth/login?handle&redirect_uri` with the nonce on the return address |
| `signOut` | `() => Promise<void>` | best-effort `POST /oauth/logout`, then clear all local auth state and emit |
| `proxyCall` | `(httpMethod, xrpcMethod, params = {}, body = null, { atprotoProxy }?) => Promise<data>` | one XRPC call through `/oauth/proxy` |
| `readSpace` | `(space, collections, { dids }?) => Promise<{ records, members, partial, failures }>` | `POST /spaces/read` |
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
| `com.atproto.space.{createRecord,putRecord,deleteRecord}` | POST | `com.atproto.space.*` |
| `com.atproto.space.{getRecord,listRecords,listSpaces}` | GET | `com.atproto.space.*` |
| `com.atproto.simplespace.{createSpace,updateSpace,deleteSpace,putMember,removeMember}` | POST | `com.atproto.simplespace.*` |
| `com.atproto.simplespace.{getSpace,listMembers}` | GET | `com.atproto.simplespace.*` |
| `app.bsky.actor.getProfile(params)` | GET + `X-Atproto-Proxy: did:web:api.bsky.app#bsky_appview` | `app.bsky.actor.getProfile` (unused today, kept) |
| `uploadBlob(bytes, { encoding })` | `POST /oauth/upload-blob` JSON `{ blob: base64, encoding }` | returns `{ data: { blob } }` |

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
`applyPendingReload()`, `setBusy(busy)`, `deferNextUpdate()` (the launch gate
gave up waiting, so the next worker to take control waits like a busy one),
`checkForUpdates() => true|false|null`, `init()`. Everything except
`getVersionInfo` is service-worker machinery with no iOS equivalent (§2.10).

`src/utils/updateGate.js` (new since the first pass) is the launch update
gate: it asks for a new service worker while the boot screen is up, holds the
boot screen while one installs and reloads behind it, and after 1.5 s says
"Updating the app" where the sync words go. It is web/PWA only and is not
ported: the App Store installs a new build before the app launches, so there
is no stale cache to hold the boot screen over.

### 1.6 `src/services/supabase.js`

`supabase = createClient(VITE_SUPABASE_URL, VITE_SUPABASE_ANON_KEY, { db: { schema: 'trackerapp' } })`
or `null` when either is missing. `requireSupabase()` throws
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
| `loadEntriesByTracker` | `(agent, did) => { [trackerUri]: entry[] }` | one pass over `…entry`, grouped, each `byEntryTime` |
| `deleteEntry` / `deleteEntryForDate` | `(agent, did, rkey)` / `(agent, did, trackerUri, date)` | direct path |
| `stripLinkedDone` (private) | `(milestones) => milestones` | drop `done`/`doneAt` on rows with `trackerUri` |
| `mutateProject` | `(agent, did, rkey, mutator, { space })` | serialized (module-global chain) read-merge-write |
| `toggleMilestone` | `(agent, did, rkey, milestoneId, opts)` | flip a MANUAL milestone, refuse linked |
| `projectPercent` | `(project, { resolveDone }) => number in [0,1]` | weighted completion fraction |

### 1.8 `src/services/spaceService.js`

| Name | Signature | Purpose |
|---|---|---|
| `SUPPORT_KEY` | `'tracker-spaces-support'` | cached probe `{ v: bool, at: ms }` |
| `UNSUPPORTED_CODES` | `{'MethodNotImplemented','InvalidRequest','XRPCNotSupported','NotImplemented'}` | |
| `looksUnsupported` (private) | `(err) => bool` | 404/501, a code above, or message `/unknown (xrpc )?method\|not implemented\|unsupported/i` |
| `NO_TTL_MS` | `24 * 60 * 60 * 1000` | a cached "no" expires; a "yes" never does |
| `resetSupportCache` | `() => void` | forget memory + stored probe |
| `probeSupport` | `(oauthClient, { force }) => { supported, reason: 'backend'\|'pds'\|null, error? }` | two gates: backend capability, PDS `listSpaces` |
| `listSpaces` | `(agent, { type }) => string[]` | paged URIs |
| `getSpace` | `(agent, space) => data\|null` | |
| `createSpace` | `(agent, type, { skey, readPolicy, writePolicy, appAccess }) => uri\|null` | defaults memberList/memberList/open |
| `updateSpace` / `deleteSpace` | | |
| `ensurePersonalSpace` | `(agent, did) => uri` | create-or-name the `self` personal space |
| `createGroupSpace` | `(agent, did, { name, description, members }) => uri` | TID skey, members, descriptor folder |
| `writeSpaceDescriptor` | `(agent, did, space, { name, description, rkey }) => { rkey, value }` | the folder record that names a group |
| `loadSpaceLabel` | `(oauthClient, space) => string\|null` | folder name, else challenge name |
| `listMembers` / `putMember` / `removeMember` | | membership |
| `putSpaceRecord` / `deleteSpaceRecord` / `getSpaceRecord` | | own repo in a space |
| `listSpaceRecords` | `(agent, space, did, collection) => [{ uri, cid, rkey, did, space, collection, value }]` | paged |
| `readAcrossMembers` | `(oauthClient, space, collections, opts) => oauthClient.readSpace(...)` | throws `'Space reads are not available'` without `readSpace` |
| `isOwnSpace` | `(spaceUri, did) => bool` | authority === did |
| `loadSpaceTrackers` / `loadSpaceEntriesByTracker` / `loadSpaceFolders` / `loadOwnSpaceCollection` | | the app's data out of one space |
| `loadSpaceBundle` | `(agent, did, space) => { space, trackers, entriesByTracker, folders, challenges, participations, failed }` | never throws |
| `loadSpaceChallengeField` | `(oauthClient, space, substrate) => { participants, trackers, entriesByTracker, partial, members }` | the private league's data |

### 1.9 `src/services/connectionService.js`

`PAGE = 100`, `DEFAULT_MAX_PAGES = 40`. `listForeignRecords(agent, did, collection, { maxPages }) => { records: value[], capped }`;
`listRepoCollections(agent, did) => string[] | null` (never throws; null = couldn't list);
`previewConnection(agent, did, connection, scale = 0) => { records: count, entries, capped }`;
`fetchSampleFields(agent, did, collection) => { sample, fields: [{ path, preview }], count }` (never throws; on error `{ sample: null, fields: [] }` WITHOUT `count`).

### 1.10 `src/services/postService.js`

`BSKY_POST = 'app.bsky.feed.post'`, `MAX_THUMB_BYTES = 976 * 1024`,
`THUMB_WAIT_MS = 5000`. `uploadImageFromUrl(agent, url) => blob|null` (private,
never throws); `createBskyPost(agent, did, { text, facets, embed, langs }) => { uri, cid, rkey }`;
`sendComposedPost(agent, did, { message, mentions, embed, ogImageUrl, langs }) => { uri, cid, rkey }`.

### 1.11 `src/services/bskyService.js`

`searchActorsTypeahead(query, limit = 8, { onError }) => [{ did, handle, displayName, avatar }]` (never throws; `onError` hears a failed search);
`getProfiles(dids) => Map<did, { did, handle, displayName, avatar, description }>` (never throws).

### 1.12 `src/services/friendsService.js`

`IN_CHUNK = 50`. `loadBskyFollows(did, { max = 200 }) => { follows: [{ did, handle, displayName, avatar }], answered }`;
`loadPublicTrackerNames(dids) => { byDid: Map<did, [{ name, createdAt }]>, answered }`.

### 1.13 `src/services/feedService.js`

Tables: `ENTRY_TABLE='trackerapp_entry_records'`, `TRACKER_TABLE='trackerapp_tracker_records'`,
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
| `enrichEntries` (private) | `(rows, viewerDid, excludeSet) => item[]` | rows → feed items |
| `loadFollowingDids` | `(did, { onError }) => did[]` | |
| `loadFollowerDids` | `(did, limit = 200, { onError }) => did[]` | newest first |
| `loadPublicTrackers` | `(did, limit = 30, { onError }) => discoveryRow[]` | |
| `loadFollowCounts` | `(did, { onError }) => { followers, following }` | |
| `loadEngagement` | `(subjectUri, viewerDid, blockedDids, { localOutgoing = false, onError }) => { likeCount, likedByMe, comments }` | one thread |
| `FEED_SUBJECT_COLLECTION` | `'to.atpota.tracker.entry'` | |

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
`postForm(action, fields)` (private hidden form POST); `startCheckout(oauthClient, plan)`;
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
| `POST /moderation/report` | Bearer | `submitReport` | yes |
| `GET /push/config` | none | `getPushConfig` | no (local notifications) |
| `POST /push/subscription` | Bearer | `putReminder`/`deleteReminder`/`reminderStatus` | no |
| `GET\|POST /push/send` | `Bearer CRON_SECRET` | the cron | no |
| `POST /api/stripe/create-checkout-session` | Bearer or form `session_token` | `startCheckout` | no (§2.11; 00 C-91) |
| `POST /api/stripe/create-portal-session` | Bearer or form `session_token` | `openBillingPortal` | no (§2.11; 00 C-91) |
| `GET /api/stripe/status` | Bearer | `fetchSupportInfo` | yes (support through any provider) |
| `POST /api/stripe/webhooks` | Stripe signature (503 without `STRIPE_WEBHOOK_SECRET`) | Stripe | n/a |
| `POST /api/appstore/account-token` | Bearer | the iOS app | yes (24 §5.7, §6.6) |
| `POST /api/appstore/verify` | Bearer | the iOS app | yes (24 §5.7, §6.6) |
| `POST /api/appstore/notifications` | Apple's signature | App Store Server Notifications V2 | n/a |
| `GET /oauth-client-metadata.json`, `GET /jwks.json` | none | the AS | n/a |

Note the Stripe and App Store routes are NOT rewritten: the client calls `${BACKEND_URL}/api/stripe/...` and `${BACKEND_URL}/api/appstore/...`.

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
   `fetchSampleFields` dot-paths, §2.8.3) must use `jsLocaleCompare(a, b) < 0`
   (00 §3.10), whose order Foundation's
   `a.compare(b, locale: Locale(identifier: "en")) == .orderedAscending` also
   matched on all seven probe pairs tried (case, `_` vs `.`, `$`, digits;
   swiftc 6.4.1 on Linux).

### 2.2 The BFF session lifecycle (state machine)

**Token storage.** One token per DID under `tracker-backend-session-<did>`,
plus the active pointer `tracker-backend-did`. `_setToken(did, token)` writes
both. `_clearToken(did)` removes that DID's token (when `did`) AND the active
pointer. The per-DID profile cache `tracker-backend-profile-<did>` holds
`{ session, capabilities }` as last confirmed. On iOS: tokens and the pointer
in the Keychain (`SessionTokenStore`, §3.4), the profile cache in
`KeyValueStore`. Tokens are 64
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
   other URL the app receives ever reaches this step.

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
   `sessionToken = null`, `session = null`, return `{ authenticated: false, session: null }`.
   (`userDid` is NOT cleared; the profile cache is NOT cleared; queued outbox
   ops stay keyed by DID.)
9. Else `_applySession(data)`; then `authError = null` (a stale `?error=` is
   dropped when signed in anyway); return `{ authenticated: true, session, offline: false }`.

**`_enterOffline()`**: profile from cache; `session = cached.session` only if
`cached.session.did === userDid`, else `{ did: userDid, sub: userDid }`;
`capabilities = cached.capabilities || { spaces: false }`; `offline = true`;
`agent` built; returns `{ authenticated: true, session, offline: true }`.
`needsSignIn`/`signInReason` are not touched.

**`_applySession(data)`**: `u = data.user || { did: userDid }`; `userDid = u.did`;
`capabilities = data.capabilities || { spaces: false }`;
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
resolved, so a path is never read as another host); every `CALLBACK_PARAMS`
key deleted from `back`; `back.searchParams.set('signin', _startSignIn())`;
`redirect_uri = back.toString()` (e.g.
`https://app.test/profile/did:plc:mira/check-ins?tab=1&signin=<32 hex>`);
navigate to `${backendUrl}/oauth/login?handle=<h>&redirect_uri=<uri>`. The
backend keeps that query and adds `session` and `did` (§2.4.2). Throws
`'VITE_BACKEND_URL is not set.'` without a backend (before a nonce is
written). iOS: §2.5 (no nonce, no query on the native redirect).

**`signOut()`**: if a token, `POST /oauth/logout` with Bearer (errors
swallowed); then `_clearToken(did)`, `_clearProfile(did)`, null token/did/
session/agent, `capabilities = { spaces: false }`, `offline = false`,
`needsSignIn = false`, `signInReason = null`, `_emit()`. The full sign-out
sequence (store resets, the running clock guard, reminder removal) is the
store/screens spec's `AuthSession.logout()`; it calls this. The web then
reloads to `/` (`useAuth.js#signOutEverywhere`), so the next page's client
holds nothing, `authError` included. iOS: the local clears (`authError`
and a check in flight too) and the yield come first, then the POST with
the token it held, so nothing after the request's `await` touches the
client.

**`hadSession`** (`useAuth.js`): `localStorage['tracker-had-session'] === '1'`,
written `'1'` after an authenticated initialize and removed otherwise; a
paint hint only.

**Status emission rules**: `_setSignIn` emits only when `needsSignIn` or
`signInReason` actually changes. `_applySession` does not emit (initialize's
caller reads the result; revalidate emits after it). `signOut` always emits.

**iOS only: an answer about a token the client no longer holds changes
nothing.** The web's client lives for one page and a sign-in is a page load,
so it never changes token while it lives. `BFFClient` lives through a
sign-out and the next sign-in, so each request remembers the token it
carried, and its answer touches the session's state only while that is still
the client's token: a late `revalidate()` answer is dropped (no change, no
yield); a late 401 still throws its error with its code (the store keeps
the write) and does not raise `needsSignIn`; a late success does not clear
`.reauth`; a launch whose token was signed out or replaced while it asked
answers what the client stands at (`.signedOut` with no token, else
`{ authenticated: true, session, offline }` as they are now) and touches
nothing. The web applies each of them (a `revalidate()` that outlives a
`signOut()` sets `needsSignIn` on a signed-out client). For the same
reason `completeSignIn(callbackURL:)` first does what the page the web's
sign-in comes back to does, which is a new client: nothing in memory
(token, DID, session, capabilities `{ spaces: false }`, `authError`,
`offline`, `needsSignIn`, `signInReason`, the check in flight), and no
yield for it; step 2 then reads the trip and step 3 restores the saved
session when the trip brings none. So a session that ended
(`needsSignIn`) and is signed in again with a check that gets no answer
is offline on the new token, not still asking for a sign-in. And a
`revalidate()` check in flight is shared only by calls about the token it
was sent with, and clears its place when it ends only if it still holds
it.

### 2.3 The error model

`_failure(res, data, fallback)`:

```js
let code = data?.code
if (res.status === 401 && !SIGN_IN_CODES[code] && data?.authenticated === false) code = 'FRONTEND_SESSION_INVALID'
if (res.status === 401 && SIGN_IN_CODES[code]) this._setSignIn(SIGN_IN_CODES[code])
const err = new Error(data?.error || fallback); err.code = code; err.status = res.status
```

So: only a 401 that names one of the two session codes, or a 401 body with
`authenticated: false` (e.g. `/spaces/read`'s session check, which has no
code), ends the session. Any other 401 (a space credential refused, the
upload endpoint's `SESSION_EXPIRED`, the upload endpoint's code-less
`Invalid or expired session`) is about that call only.

Fallback messages: proxy `Proxy call failed (${status})`, space read
`Space read failed (${status})`, upload `'uploadBlob failed'`. A body that
isn't JSON reads as `{}` (status still set). A thrown fetch propagates as is
(no `status`). `proxyCall`/`readSpace` without a token throw
`new Error('Not authenticated')` (no status, no code). `uploadBlob` does not
check: without a token it sends `Bearer null` and gets the endpoint's
code-less 401. Swift: throw `XRPCError.notAuthenticated` before sending (same
outcome for every caller: uploads are not outbox ops).

`proxyCall` also treats `res.ok` with `data.success === false` as a failure.
On success it calls `_noteSuccess()` (only proxyCall does; `readSpace` and
`uploadBlob` don't) and resolves `data.data`.

**What the store depends on** (`trackerStore.js#retryable`, spec 02): an op
stays queued when offline, when `code ∈ {FRONTEND_SESSION_INVALID,
OAUTH_SESSION_MISSING, VALIDATION_TRANSIENT_ERROR}`, when `status == null`,
or when `status >= 500 || 408 || 429`; any other error drops the op. So the
Swift error MUST carry the backend `code` verbatim and the HTTP status, and
transport failures MUST have `status == nil`.

**Record-not-found** (`trackerService#isRecordNotFound`, and the store's copy):
`e.code === 'RecordNotFound' || e.status === 404 || /could not locate record/i.test(e.message)`.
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
`vercel.json` gives every function `maxDuration: 30` s. The OAuth redirects
(§2.4.1, §2.4.2) are `res.redirect(url)`, Vercel's Node helper, which
answers `307` (not Express's `302`) with the address in `Location`; the
Stripe ones name their `303`.

#### 2.4.1 `GET /oauth/login`

Query: `handle` (required; a handle, a DID, or a PDS/entryway URL for Create
an account), `redirect_uri` or `redirect_url` (optional), `scope` (ignored),
and ANY other query param, which a web sign-in passes through into the
authorization request options (`client.authorize(handle, { ...otherOptions, scope, state })`;
the AS may honour e.g. `prompt`). A sign-in on a native redirect passes none
of them on and sends `prompt: 'consent'` instead (§2.5). Do not send stray
params.

- `400 { success:false, error:'Handle is required for OAuth flow' }`
- redirect given and `!config.isAllowedRedirect(redirect)` (the frontend by
  origin, or a native redirect exactly, §2.5) →
  `400 { success:false, error:'Invalid redirect_uri. Must be an allowed frontend URL.' }`
- `state = JSON.stringify({ redirect_uri: redirect || config.frontendUrl, timestamp: Date.now() })`
  becomes the library's `appState` (the library's own random state key is
  what appears in the URL).
- `Accept` contains `application/json` →
  `200 { success:true, authUrl, handle, message:'Visit the authUrl to complete authentication' }`;
  otherwise `307 Location: authUrl`.
- failure (handle resolution, AS metadata, authorize error) →
  `500 { success:false, error }`, the message prefixed
  `Failed to initiate OAuth flow: ` by `generateLoginUrl` (the text after
  the prefix is the library's or the backend resolver's message, e.g. its
  DoH + `public.api.bsky.app` fallback throws `Failed to resolve identity: <handle>`;
  show it as is, never parse it).
  When the OAuth client itself failed to initialize (bad client metadata or
  keys) the init error's message is sent UNprefixed (`ensureInitialized`
  throws before the try).

OAuth scope requested: `atproto transition:generic`, plus (only when
`ENABLE_SPACES === 'true'`)
`space:to.atpota.tracker.personal?manage=create&manage=update&manage=delete space:to.atpota.tracker.group?authority=*&manage=create&manage=update&manage=delete`.

#### 2.4.2 `GET /oauth/callback` (the AS redirects the browser here)

Params from the AS: `code`, `state`, `iss` on success; `error`,
`error_description`, `state` on denial.

Both error redirects go through `withError(base, message)`: `new URL(base)`,
`searchParams.set('error', message)`, `toString()`. So `error` is FORM
encoded (a space is `+`, `:` is `%3A`, `,` is `%2C`), a query already on
`base` is kept whole, and a bare origin gains its `/`
(`withError('https://app.example', 'Denied')` = `https://app.example/?error=Denied`).
The old `${frontendUrl}?error=<encodeURIComponent(…)>` string join is gone.

- `error` param: `handleCallback(params)` runs for a refusal too (the
  library spends the state row and throws with the sign-in's `appState`).
  The error goes to the app state's `redirect_uri` when that is an allowed
  native redirect, else to `config.frontendUrl` (§2.5 item 2) →
  `307 withError(target, error_description || error)`, with no replay wait.
  The `state` param is the library's opaque key and is never parsed as JSON.
- success: `handleCallback(params)` (the library consumes and deletes the
  state row, exchanges the code); `appState` parsed;
  redirect = `stateData.redirect_uri` when `isAllowedRedirect`, else
  `frontendUrl`; `sessionToken = frontendSessionStore.create(did)` (30 days);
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
  frontendUrl). Not found → `307 withError(target, msg)`, the target chosen
  as for a refusal (the native redirect when the sign-in's app state names
  an allowed one, else `frontendUrl`), where msg is
  `'This sign-in link has expired or was already used. Please sign in again.'`
  when the message matches `/Unknown authorization session/`, else the error
  message (`Authentication failed: …`). Neither web error redirect carries the
  web's nonce (it goes to the root, not the sign-in's own address); the web
  reads `error` without one (§2.2 step 2).

#### 2.4.3 `GET /oauth/session`

Header `Authorization: Bearer <token>`. Only GET (else `405 { success:false, error:'Method not allowed' }`).

| Status | Body |
|---|---|
| 401 | `{ success:false, error:'Missing or invalid authorization header', authenticated:false }` (no code) |
| 503 | `{ success:false, error:'Session validation temporarily unavailable, please retry', authenticated:false, code:'VALIDATION_TRANSIENT_ERROR' }` |
| 401 | `{ success:false, error:'Invalid or expired session', authenticated:false, code:'FRONTEND_SESSION_INVALID' }` |
| 200 | `{ success:true, authenticated:true, oauthSessionMissing: bool, capabilities: { spaces: bool }, user: { did, handle?, displayName?, avatar?, description?, followersCount?, followsCount?, postsCount?, banner? } }` |
| 500 | `{ success:false, error, authenticated:false }` |

`oauthSessionMissing: true` (with 200) means the token is good but the PDS
grant behind it could not be restored after 3 attempts (delays 800 ms, 1600 ms):
the client sets `needsSignIn` with `'reauth'`. The profile comes from
`agent.getProfile` (retried once after 1.2 s on an "Invalid token" race);
missing profile → `user` is `{ did }` only. The fixed waits alone add up to
4.5 s in the worst case (token validation 300 + 600 ms, restore 800 + 1600 ms,
profile retry 1200 ms) before any I/O, and each restore can also wait up to
6 s on the cross-instance refresh lock (§2.4.12), so a slow answer CAN
exceed the client's 8 s timeout; the client then launches offline and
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
| upstream "Invalid token" twice (1.2 s re-restore between) | 401 | `{ success:false, error:'OAuth session expired. Automatic re-authentication required.', code:'OAUTH_SESSION_MISSING' }` |
| upstream XRPC error | upstream status, or 500 | `{ success:false, error: message, code: <upstream error name, e.g. RecordNotFound, InvalidRequest, InvalidSwap, MethodNotImplemented> }` |
| method not on the pinned Agent | 500 | `{ success:false, error:'Unknown XRPC method: <nsid>' }` (no code) |
| success | 200 | `{ success:true, data: <the XRPC output> }` |

`com.atproto.space.*` / `com.atproto.simplespace.*` (regex
`/^com\.atproto\.(space|simplespace)\.[a-zA-Z][a-zA-Z0-9]*$/`) bypass the
Agent and go out raw through the OAuth session's fetch handler (GET params:
array values are appended as repeated params there). A GET with a custom,
non-Bluesky `X-Atproto-Proxy` that fails with a 5xx or a network error is
retried once against `did:web:api.bsky.app#bsky_appview`. Writes are never
retried by the proxy except on the "Invalid token" race.

Outputs the app reads (`data`):
- `putRecord` / `createRecord` → `{ uri, cid, commit?, validationStatus? }`
- `deleteRecord` → `{ commit? }` (may be `{}`)
- `getRecord` → `{ uri, cid?, value }`
- `listRecords` → `{ records: [{ uri, cid, value }], cursor? }`
- `describeRepo` → `{ handle, did, didDoc, collections: [nsid], handleIsCorrect }`
- `com.atproto.space.listRecords` → `{ records: [{ collection?, rkey, cid, value }], cursor? }`
- `com.atproto.space.listSpaces` → `{ spaces: [{ uri, … }], cursor? }`
- `com.atproto.simplespace.createSpace` → `{ uri }`; `getSpace` → `{ uri, readPolicy, writePolicy, appAccess }`; `listMembers` → `{ members: [{ did, read, write }], cursor? }`
- `app.bsky.actor.getProfile` → the profile view.

#### 2.4.6 `POST /oauth/upload-blob`

Header Bearer. Body JSON `{ blob: <standard base64 with padding>, encoding: <mime> }`
(the client sends `opts.encoding || 'application/octet-stream'`). Vercel's
request-body limit (4.5 MB) caps the raw blob at ~3.3 MB; the app sends at
most 976 KB (post thumbs) / 950 KB (entry images).

| Condition | Status | Body |
|---|---|---|
| non-POST | 405 | `{ success:false, error:'Method not allowed' }` |
| no header | 401 | `{ success:false, error:'Missing or invalid authorization header' }` |
| invalid token, OR a transient session-store failure (this endpoint uses `validate()`, which collapses `validateWithDetails`' transient errors into "no DID") | 401 | `{ success:false, error:'Invalid or expired session' }` (NO code: does not raise needsSignIn) |
| missing blob / encoding | 400 | `'Missing blob data'` / `'Missing encoding/content-type'` |
| OAuth session not restorable (single try, no retry loop) | 401 | `{ success:false, error:'OAuth session not found or expired. Please re-authenticate.', code:'OAUTH_SESSION_MISSING' }` |
| upload error message containing `expired`/`invalid`/`unauthorized` (lowercased) | 401 | `{ success:false, error:'Session expired. Please re-authenticate.', code:'SESSION_EXPIRED' }` |
| other upload error | error.status or 500 | `{ success:false, error }` |
| success | 200 | `{ success:true, data: { blob: { $type:'blob', ref: { $link: <cid> }, mimeType, size } } }` |

The server retries the PDS upload up to 3 times on `!status || >=500 || 408 || 429`
(waits 1 s, 2 s). Blob uploads are content-addressed, so a client retry is safe.

#### 2.4.7 `POST /spaces/read`

Header Bearer. Body `{ space: <space URI>, collections: [nsid] | collection: nsid, dids?: [did] }`.
Server rules: `space` trimmed and parsed (`at://{authority}/space/{type}/{skey}[…]`,
authority must start with `did:`); collections: strings containing `.`, at
most 8 (extra silently dropped); `dids`: strings starting `did:`, at most 500.

| Condition | Status | Body |
|---|---|---|
| no header | 401 | `{ success:false, error:'Missing authorization' }` |
| invalid token / transient | 401 / 503 | `{ success:false, authenticated:false }` (no code; the client tags the 401 as FRONTEND_SESSION_INVALID) |
| bad space | 400 | `{ success:false, error:'A valid space URI is required' }` |
| no collections | 400 | `{ success:false, error:'At least one collection is required' }` |
| OAuth session missing | 401 | `{ …, code:'OAUTH_SESSION_MISSING' }` |
| a host error | its status or 500 | `{ success:false, error, code }` (on 401/403 the cached credential is evicted first) |
| success | 200 | `{ success:true, data: { space, records: [{ did, collection, rkey, cid, uri, value }], members: [did], partial: bool, failures: [{ did, error }] } }` |

Record order: collections in request order; within one, members in order
(the authority's `listRepos` order, or the `dids` given); within a member, page
order. Caps: ~1000 member DIDs from `listRepos`, 5000 records per member per
collection, 8 member reads in parallel. `uri` is
`${spaceUri}/${did}/${collection}/${rkey}`. `partial: true` when any member
read failed; the caller must say so.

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

#### 2.4.10 Stripe and the App Store (supporters)

As built in S0.7 (spec 24 §5; `docs/SUPPORTERS.md`).

- `POST /api/stripe/create-checkout-session` — body (form-urlencoded from the
  web's hidden form, JSON also parsed) `{ plan: 'monthly'|'yearly', session_token, user_handle? }`;
  the token from `Authorization: Bearer` or body `session_token`. The DID is
  the session's: `user_did` and `price_id` in the body are not read.
  `503 { error:'Stripe is not configured on this backend.' }` (checked first:
  it needs `STRIPE_SECRET_KEY` and `STRIPE_WEBHOOK_SECRET`);
  `401 { error:'Missing session token' }`; `401 { error:'Invalid or expired session' }`;
  `503 { error:'Session unavailable. Try again.' }` (the session store failed);
  `400 { error:'Unknown or missing plan.' }`;
  `303 Location: <Stripe Checkout URL>`; `500 { success:false, error }`.
  `success_url = ${FRONTEND_URL}/settings?support=success&session_id={CHECKOUT_SESSION_ID}`,
  `cancel_url = ${FRONTEND_URL}/settings?support=cancelled` (always the WEB app).
  Metadata `{ user_did: <the session's DID>, user_handle, plan, source:'tracker-app' }` on the session and subscription.
- `POST /api/stripe/create-portal-session` — token from `Authorization: Bearer`
  or body `session_token`. `503 { error:'Stripe is not configured on this backend.' }`
  (checked first); `401 { error:'Missing session token' }`;
  `401 { error:'Invalid or expired session' }` (a transient validation failure
  also lands here); `503 { error:'Supporter status unavailable. Try again.' }`;
  `404 { error:'No Stripe customer on file for this account.' }`;
  `303 Location: <portal URL>` (`return_url = ${FRONTEND_URL}/settings`);
  `500 { success:false, error }`. Both Stripe POSTs answer a non-POST with
  `405 { error:'Method not allowed' }`.
- `GET /api/stripe/status` — Bearer.
  `401 { success:false, authenticated:false, error:'Missing authorization' }`;
  `401`/`503 { success:false, authenticated:false }`;
  `503 { success:false, authenticated:true, error:'Supporter status unavailable' }`;
  `200 { success:true, authenticated:true, stripeConfigured: bool, appStoreConfigured: bool, supporter: { active, tier: 'monthly'|'yearly'|null, source: 'stripe'|'apple'|'patreon', sources: [...] } | null }`;
  `500 { success:false, error }`. `supporter: null` with 200 means "not a supporter".
  The support is the union of the DID's entitlements through any provider:
  `source` and `tier` are those of the active one changed last, `sources`
  every provider active now (empty when none is). `stripeConfigured` is
  false without the webhook secret.
- `POST /api/stripe/webhooks` — Stripe only. Active statuses
  `active, trialing, past_due`. `503` without `STRIPE_WEBHOOK_SECRET`
  (nothing unsigned is taken); `400` for a bad signature; `500` when a write
  or a lookup failed (Stripe retries); `200` otherwise, also for an event it
  does not write (a price that is not a supporter plan, nobody to give it
  to, an older event).
- `POST /api/appstore/account-token` (Bearer) → `200 { success:true, appAccountToken }`;
  `POST /api/appstore/verify` (Bearer, JSON `{ signedTransaction, signedRenewalInfo? }`)
  → `200 { success:true, supporter }`, `400 invalid`, `401`, `409 other_account`,
  `422 not_ours|family_shared|not_purchased|superseded|no_transaction`,
  `503 not_configured|retry`, `500`; `POST /api/appstore/notifications`
  (Apple, `{ signedPayload }`) → `200`, `400 invalid`, `503`, `500`. The
  contract, every answer and the Swift side: spec 24 §5.7 and §6.6.

#### 2.4.11 `backend/lib/config.js`

- `FRONTEND_URL` default `http://localhost:5173`; `allowedFrontendUrls = [frontendUrl]`.
- `isAllowedFrontend(url)`: an http(s) URL with
  `new URL(url).origin === new URL(allowed).origin` for some allowed; parse
  failure → false. **A custom-scheme URL has the opaque origin `"null"`**,
  which never matches (before S0.5 it failed only because FRONTEND_URL is
  https: had FRONTEND_URL been a custom scheme, every custom scheme would
  have matched). A `blob:` URL has the origin of the address inside it and
  is refused by its scheme. `allowedNativeRedirects`,
  `isAllowedNativeRedirect` and `isAllowedRedirect`: §2.5.
- Client metadata: `client_id = OAUTH_CLIENT_ID || https://${VERCEL_URL}/oauth-client-metadata.json`,
  `client_name: 'tracker'` (the name an account's host may show at sign-in,
  in the sheet the native app presents too; the comment at HEAD says it must
  follow D-14, the app's name, and the backend cannot import
  `src/constants/app.js#APP_NAME`, so naming the app is an edit here as well),
  `redirect_uris = [OAUTH_REDIRECT_URI || https://${VERCEL_URL}/oauth/callback]`,
  `grant_types ['authorization_code','refresh_token']`, `response_types ['code']`,
  `application_type 'web'`, `dpop_bound_access_tokens: true`,
  `token_endpoint_auth_method 'private_key_jwt'` (ES256, `jwks_uri ${baseUrl}/jwks.json`)
  when keys exist, else `'none'`. The AS only ever redirects to the BFF's https
  callback, so a native app needs NO change here (§2.5).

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

### 2.5 Native sign-in: the backend change it needs

This section is the change as it was specified. S0.5 built it (2026-11-22),
and §2.4.1, §2.4.2 and §2.4.11 describe the backend with it in. One part is
still the owner's to decide: "Who can receive a native redirect", below.

**Why a change is needed.** Before it, `login.js` and `callback.js` accepted
a redirect only when `isAllowedFrontend`, i.e. same origin as FRONTEND_URL. A
native callback `tracker://oauth/callback` has origin `"null"` and was refused
(400 at login).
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
// Native app redirects: exact URLs, e.g. "tracker://oauth/callback". Comma-separated.
get allowedNativeRedirects() {
  return String(process.env.NATIVE_REDIRECT_URIS || '').split(',').map((s) => s.trim()).filter(Boolean);
}
isAllowedNativeRedirect(url) {
  if (typeof url !== 'string' || !url || url.length > 512) return false;
  let u; try { u = new URL(url); } catch { return false; }
  if (u.protocol === 'http:' || u.protocol === 'https:') return false; // web URLs go through isAllowedFrontend
  if (u.href !== url || /[?#]/.test(url)) return false;               // exact: spelled as the parser writes it, nothing after the path
  if (u.username || u.password || u.search || u.hash) return false;   // the callback adds its own query
  return this.allowedNativeRedirects.some((a) => {
    try { const x = new URL(a); return x.protocol === u.protocol && x.host === u.host && x.pathname === u.pathname; }
    catch { return false; }
  });
}
isAllowedFrontend(url) {
  if (!url) return false;
  try {
    const parsed = new URL(url);
    const origin = parsed.origin;
    if (origin === 'null') return false;            // opaque origins never match by origin
    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') return false; // blob:https://<frontend>/x has the frontend's origin
    return this.allowedFrontendUrls.some((allowed) => new URL(allowed).origin === origin);
  } catch { return false; }
}
isAllowedRedirect(url) { return this.isAllowedFrontend(url) || this.isAllowedNativeRedirect(url); }
```

`backend/env.example`: `# NATIVE_REDIRECT_URIS=tracker://oauth/callback`
(commented out: off until the owner turns it on, see "Who can receive a
native redirect" below).

**Change, `login.js`:** validate with `config.isAllowedRedirect(frontendRedirect)`
(same 400 body otherwise). `stateData` unchanged. When the redirect is a
native one (`isAllowedNativeRedirect`), the authorization request options are
`{ prompt: 'consent' }` with `scope` and `state`: none of the caller's other
query params is passed on, and the host is asked to show its consent page
every time (see "Who can receive a native redirect" below). A web sign-in
passes its params on as before (§2.4.1).

**Change, `lib/oauth-client.js#handleCallback`:** keep the library's appState on
failure (today it is lost when the error is re-wrapped):

```js
} catch (error) {
  const e = new Error(`Authentication failed: ${error.message}`);
  e.appState = error && typeof error.state === 'string' ? error.state : null; // OAuthCallbackError.state
  throw e;
}
```

**Change, `callback.js`:**
1. Success: accept `stateData.redirect_uri` when `config.isAllowedRedirect(…)`
   (instead of `isAllowedFrontend`). `new URL('tracker://oauth/callback')`
   parses (host `oauth`, path `/callback`) and `searchParams.set` works for
   non-special schemes, so the existing builder yields
   `tracker://oauth/callback?session=<token>&did=<did>`; keep the 307.
   `ASWebAuthenticationSession` intercepts a redirect to its callback scheme.
2. The `error` param branch: drop the `JSON.parse(params.get('state'))` (no
   real refusal reaches it, since that param is the library's key; only a
   hand-made URL with JSON typed there did, and it now lands on the root)
   and instead let `handleCallback(params)` run (`@atproto/oauth-client@0.6.1`
   reads and deletes the state row, then throws `OAuthCallbackError` carrying
   `state = appState` when `error` is present). In the catch, resolve the
   error target from `error.appState`: parse it, and when its `redirect_uri` is
   `isAllowedNativeRedirect`, send `307 withError(redirect_uri, msg)`
   (`tracker://oauth/callback?error=Denied`), else
   `307 withError(config.frontendUrl, msg)` exactly as today (web parity: a
   web sign-in error still lands on the root, without the web's nonce, where
   the web reads `error` unclaimed; sending it to the web redirect instead is
   a separate, optional improvement). Reuse the file's `withError`; do not
   join the query as text. A failure after `handleCallback` returned (the
   session token could not be written) resolves the target the same way,
   from the `state` it returned. `msg` keeps today's
   words: `error_description || error` for the `error`-param path, the
   expired-link sentence for `Unknown authorization session`, else the error
   message. Skip `callbackReplayStore.recall` when the request carries the
   `error` param: a denial never has a completed twin, and recall would poll
   for its full 8 s before answering. Without this change, a denied native
   sign-in strands the auth sheet on the web app. (A user who closes the
   sheet never reaches the callback at all: `ASWebAuthenticationSession`
   reports `canceledLogin` to the app, and the state row expires after 1 h.)
3. Replay: `config.isAllowedRedirect(done.redirect)`.

**Optional hardening (recommended, owner decision):** instead of putting the
token in the callback URL, the callback could append a one-time
`code=<random>` (stored in `trackerapp_oauth_state` as `native:<code>` →
`{ token, did }`, TTL 2 min) and the app would `POST /oauth/native/exchange
{ code }` → `{ success, session, did }`. With `ASWebAuthenticationSession` the
callback URL is handed to the app that started the session (never to
Safari's history), so for a sign-in the app started `?session=&did=` is
acceptable for v1; the exchange removes the token from any redirect log. It
does not answer "Who can receive a native redirect" below.

**Recommended native flow** (TrackerKit `AuthSession` + app `WebAuthenticator`):
1. `GET ${backend}/oauth/login?handle=<h>&redirect_uri=<encoded tracker://oauth/callback>`
   with `Accept: application/json`. 200 → `authUrl`; 4xx/5xx → show `error`
   in-app without opening a web sheet (bad handle, backend down).
2. Present `ASWebAuthenticationSession(url: authUrl, callback: .customScheme("tracker"))`
   with `prefersEphemeralWebBrowserSession = false` (reuse the PDS's login
   cookies, like the web). User cancel → `authError = 'access_denied'`
   (the screens spec maps it to "Sign-in was cancelled…").
3. Callback URL → `completeSignIn(callbackURL)` = §2.2 `initialize()` steps
   1–9 with the URL's `session`, `did`, `error`, read by `CallbackQuery.read`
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
native redirect cannot carry one: `isAllowedNativeRedirect` refuses any query
on it (`tracker://oauth/callback?signin=n1` → false, §5.15), and `login.js`
would answer 400. The port needs none for the same protection, because it is
structural:
- the app registers no URL type (00 C-15: no `CFBundleURLTypes`), so the
  custom scheme opens nothing; only the `ASWebAuthenticationSession` that
  started the sign-in intercepts its own callback, and only its completion
  handler hands `completeSignIn` a URL;
- every other URL the app receives (a universal link through
  `onOpenURL`/`onContinueUserActivity`, I-7; a `/s` destination the app
  routes itself) goes through `CallbackQuery.read` first: `session`, `did`,
  `signin` and `error` are stripped and never read, not even `error` (the
  web, unlike this, reads `error` without a nonce). The router (11) routes
  the remaining path and query; `?ref=` capture (§2.8.12) reads the same
  stripped URL.

What this protects against: a link carrying someone's `session` and `did`
signing a visitor into that account, on the web or in the app. What it does
not protect against: the token itself riding the 307's `Location` to the app,
where anything that records that response (a logging proxy, hosting logs)
can keep it. That is still the optional `code` exchange above (00 I-10). Nor
does it protect against a sign-in the app did not start, next.

**Who can receive a native redirect (open: an owner decision, 00 I-10).**
The exact allowlist says where a native sign-in ends, not who is there. The
backend cannot tell the app from any other caller: `/oauth/login` starts a
sign-in on the native redirect for whoever names it, and `/oauth/callback`
then sends a 30-day session to that address (run in S0.5's review: a desktop
browser's and curl's requests both ended on
`tracker://oauth/callback?session=<64 hex>&did=…`). And iOS keeps a custom
scheme for no one (platform behaviour as the review reasoned it, not run:
there is no device here):
- another installed app can open the same `/oauth/login` URL in its own
  `ASWebAuthenticationSession` with the callback scheme `tracker`. The
  session hands a callback to the app that started it and needs no
  registration (what C-15 relies on for the real app), so that app reads
  `?session=&did=` in its completion handler;
- an app that declares the scheme as a URL type is its only handler (the
  real app declares none), so it receives a sign-in started from a link in
  Safari. On Android or a desktop the scheme belongs to nobody.

Before S0.5 no route gave a caller a token: every redirect ended on the
frontend's origin, where the web takes a session only with its nonce. The
`code` exchange above does not close this, with or without a verifier the
starter keeps: the impostor starts the sign-in, so it redeems its own code.

What the backend does about it (built, `login.js`): a native sign-in passes
none of the caller's params to the host and asks for `prompt=consent`, so the
host shows its consent page, naming this app's client, every time. Without
it the reference authorization server answers a client the person has
already approved with no page at all while its own sign-in cookie is live
(read in `@atproto/oauth-provider` 0.27.1, `oauth-provider.js#authorize`:
with no `prompt`, a `login_hint` matching one live session and consent
already given, it issues the code at once, and the BFF always sends the
handle as `login_hint`; `prompt=consent` makes consent required every time,
which is what that server itself forces on a client that is neither
confidential nor trusted). This removes the silent case only. The person
still sees the system's sign-in alert and their host's page, and can be
talked into agreeing.

What would close it (none is built): (a) a claimed https callback,
`ASWebAuthenticationSession.Callback.https(host:path:)` (iOS 17.4+) with an
Associated Domains entry for that host, the backend allowing that one exact
https address as the native redirect, so only the associated app receives
it; it needs I-7's origin and AASA. (b) App Attest on the native sign-in,
checked by the backend. (c) Accept it for v1 as narrowed above. The owner
decides before `NATIVE_REDIRECT_URIS` is set on a deployed backend (it is
needed only for A4.4). Unset, no native redirect is allowed and none of this
applies; `backend/env.example` carries the line commented out.

`signOut` from iOS still calls `/oauth/logout`, which signs out EVERY session
of the DID including the web app (open question).

### 2.6 The Supabase AppView (PostgREST) contract

**Configuration.** `VITE_SUPABASE_URL` + `VITE_SUPABASE_ANON_KEY`; either
missing → the AppView is "not configured" (`supabase === null`) and every
service answers its dark value without a request. Schema `trackerapp`.

**Request shape** (supabase-js 2.108.2, verified at source):
- URL `${SUPABASE_URL}/rest/v1/<table>?<query>`.
- Headers on every request: `apikey: <anonKey>`, `Authorization: Bearer <anonKey>`
  (the same key, whatever its format), `Accept-Profile: trackerapp` (GET/HEAD).
  (supabase-js also sends `X-Client-Info`; optional.)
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
`Content-Range` with a `/`; otherwise `count` stays null even with no error;
`parseInt` has no radix, so `*/0x1F` counts 31 and `0-24/*` gives NaN, which
the port reads as nil, as `challengeService.js` reads it through `Number.isFinite`).
Non-2xx → `error` = the parsed JSON body (`{ code, message, details, hint }`),
`data: null`; a body that is JSON JS reads as false (`null`, `false`, `0`, `""`)
leaves `error` null, so the read answers no rows and no error (the port keeps
that, and reads any other JSON that is not an object as `{ code: '', message: <body> }`);
a non-JSON error body → `error = { message: <body> }` (no code);
two 404 special cases are NOT errors: a 404 whose body is a JSON ARRAY →
`data: []`, `status: 200`; a 404 with an EMPTY body → `error: null`,
`data: null`, `status: 204`. A thrown fetch → `error = { message: '<name>: <message>', code: '', details, hint }`,
`status: 0`. GET/HEAD are retried up to 3 times (`DEFAULT_MAX_RETRIES`) on a
fetch error (not an abort) or status 520/503: delay `min(1000 * 2^attempt, 30000)` ms
(1 s, 2 s, 4 s), or for a STATUS retry `max(0, parseInt(Retry-After) || 0)`
seconds when that header is present; header `X-Retry-Count: <n>` on retries.
Every service checks `error` and maps to its own empty/failed answer.
A body nested deeper than `TrackerJSON.maxDepth` (00 §3.1; `JSON.parse` has
no limit) is read without what is past it: a list's rows one at a time,
each row that would take the list past the limit left out (a 404 list is
still `data: []`); `maybeSingle` counts those rows (more than one is
PGRST116, one reads as a body that is not JSON); any other body past it
reads as one that is not JSON.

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
| `trackerapp_entry_records` | table (010, +015 `auto`,`backfill`, +017 `title`, +019 `choice`,`fields`, +022 `started_at`,`ended_at`, +023 `rounds`,`opponent`,`result`) | `*` | `visibility=eq.public`, `or=(backfill.is.null,backfill.eq.false)`, `did=not.in.(…)` / `did=in.(…)` / `did=eq.`, `indexed_at=lt.<cursor>`, `order=indexed_at.desc`, `limit=40` (user feed `30`) | feed |
| `trackerapp_tracker_records` | table (010, +014 `source_uri`,`source_did`, +019 `input_method`,`goal`,`rating`,`vocabulary`,`fields`,`rollups`, +021 `engagement`, +022 `categories`, +023 `format`,`round_fields`,`scoring`) | enrich: `uri,name,icon,kind,input_method,unit,scale,color,fields,engagement,record`; savers: `did,handle,created_at` | enrich: `uri=in.(…)`; savers: `source_uri=eq.`, `order=created_at.desc`, `limit=12` | feed, discovery |
| `trackerapp_like_records` | table (014) | `subject,did` / `did` | `subject=in.(…)` / `subject=eq.` | feed |
| `trackerapp_comment_records` | table (013) | `subject,did` / `uri,did,handle,text,created_at,indexed_at` | `visibility=eq.public`, `subject=in.(…)` / `subject=eq.`, `order=indexed_at.asc` | feed |
| `trackerapp_follow_records` | table (014) | `subject_did` / `did` / HEAD count | `did=eq.` / `subject_did=eq.`, `order=indexed_at.desc`, `limit=200`; counts: `did=eq.&subject_did=eq.` | feed |
| `trackerapp_block_records` | table (021) | `did,subject_did` | `or=(did.eq.<viewer>,subject_did.eq.<viewer>)` (now the only form; `localOutgoing` drops the outgoing half after the read) | feed |
| `trackerapp_supporters` | view (025) over the private entitlements: `did`, `status`, one row per DID that supports the app now (`status` always `active`) | `did` (the view has only `did` and `status`) | `status=eq.active`, `did=in.(…)` | feed, supporter |
| `trackerapp_tracker_discovery` | view (014): public, non-archived trackers + `save_count` | `uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record` / `did,name,created_at` | `kind=eq.`, `name=ilike.%t%`, `did=eq.` / `did=in.(…)`, orders below | discovery, feed, friends |
| `trackerapp_levels` | view (017→018→019→022→023) | `did,handle,xp,equipped_badge` | `did=eq.` (maybeSingle) / `did=in.(…)` / `order=xp.desc&limit=50` | leveling |
| `trackerapp_notifications` | table (013) | `*` (`id,key,recipient_did,type,actor_did,actor_handle,subject_uri,subject_collection,reason_uri,created_at,indexed_at,record`) | `recipient_did=eq.`, `order=indexed_at.desc`, `limit=50` | notifications |
| `trackerapp_referrals` | view (018): `referrer_did, handle, referrals` | `referrals` / `referrer_did,handle,referrals` | `referrer_did=eq.` (maybeSingle) / `order=referrals.desc&limit=25` | referral |
| `trackerapp_challenge_leaderboard` | MATERIALIZED view (022): `challenge_uri, participant_did, participant_handle, total, days_logged, rank_by` | `participant_did,participant_handle,total,days_logged,rank_by` | `challenge_uri=eq.`, `limit=200` (no order) | challenge |
| `trackerapp_challenge_records` | table (010, +012 `visibility`,`allowlist`, +020 `substrate`,`goal`,`template`) | `uri,did,handle,name,start_date,end_date,visibility,record` | upcoming: `visibility=eq.public&start_date=gt.<now>&order=start_date.asc&limit=24`; running: `…&start_date=lte.<now>&end_date=gte.<now>&order=start_date.desc&limit=24` | challenge |
| `trackerapp_challenge_participant_records` | table (010) | HEAD count / `did,created_at` | `challenge_uri=eq.`; `did=in.(…)`, `order=created_at.asc`, `limit=1` | challenge |

Notification `type` values: `challenge_invite | challenge_join | comment | follow | like | referral`.
`rank_by` is `'days_logged'` when the challenge goal type is `streak`, else
`'total'`; SUM-scorable substrates on the board: `number`, `time`, `list`.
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
A 2xx body nested deeper than `TrackerJSON.maxDepth` (00 §3.1) is a
`JSONSyntaxError` in the port (read as failed), where `JSON.parse` reads it.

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
checkin: to.atpota.tracker.checkin
```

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

- `probeSupport`: no agent or `capabilities.spaces !== true` →
  `{ supported: false, reason: 'backend' }` (no request). Unless `force`, a
  cached answer: memory, else stored `{ v: true }` (forever) or
  `{ v: false, at }` younger than 24 h → `{ supported: cached, reason: cached ? null : 'pds' }`.
  The in-memory value, once set (by a read of the stored probe or a probe),
  has NO expiry for the process lifetime; only `resetSupportCache()` or
  `force` clears or bypasses it. Both answers are stored as `{ v, at: Date.now() }`.
  Else `space.listSpaces({ limit: 1 })`: ok → cache true; `looksUnsupported`
  → cache false, `reason: 'pds'`; any other error (offline, 5xx, session) →
  `{ supported: false, reason: null, error }` and NOTHING cached.
- `createSpace` body: `{ type, skey? , readPolicy: readPolicy || {$type:'com.atproto.simplespace.defs#memberListPolicy'}, writePolicy: (same default), appAccess: appAccess || {$type:'com.atproto.simplespace.defs#open'} }`.
- `updateSpace` sends only the given policies.
- `ensurePersonalSpace(agent, did)`: `uri = at://${did}/space/to.atpota.tracker.personal/self`;
  try create (skey `self`) then `putMember(created || uri, did, read+write)`
  (its error swallowed); return `created || uri`; error code
  `SpaceAlreadyExists` → `uri`; other errors throw.
- `createGroupSpace`: skey = TID; `uri = created || buildSpaceUri(did, group, skey)`;
  members = `[did, ...members not equal to did and truthy]`, each `putMember`
  SEQUENTIALLY (an error aborts); descriptor only when `name`.
- `writeSpaceDescriptor` record:
  `{ $type: folder, name: String(name || '').slice(0, 200), description?: String(description).slice(0, 3000), members: [], visibility: 'unlisted', createdAt: now, updatedAt: now }`
  via `space.putRecord({ space, repo: did, collection: folder, rkey, record })`.
- `loadSpaceLabel`: `readSpace(space, [challenge, folder])`; first folder
  record with a truthy `value.name` wins; else first challenge with a name;
  else `null`. A winning name that is not text (truthy: `5`, `[]`) is `nil`
  in the port.
- `listMembers`: paged `{ space, limit: 100, cursor }` → `{ did, read: !!read, write: !!write }`.
- `listSpaceRecords`: paged `{ space, repo: did, collection, limit: 100, cursor }`;
  each `{ uri: \`${space}/${did}/${r.collection || collection}/${r.rkey}\`, cid, rkey, did, space, collection: r.collection || collection, value: r.value ?? null }`.
- `loadSpaceTrackers`: per substrate, shape `{ substrate, uri, cid, rkey, space, value }`;
  NOT sorted (unlike the public loader); a failed substrate → `onError(substrate, e)` or `[]`.
- `loadSpaceEntriesByTracker`: group by `value.tracker`, each `byEntryTime`.
- `loadSpaceBundle`: never throws; `failed` = NSIDs whose read failed
  (de-duplicated; the JS's in the order they failed, the port's in the
  order the reads are listed: the six substrates, entry, folder, challenge,
  challengeParticipant); a failed tracker substrate adds that
  substrate's NSID.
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
  `track_id` < `track.id`): sort with `jsLocaleCompare(a.path, b.path) < 0`
  (00 §3.10; §2.1.9); `{ sample: records[0] || null, fields, count: records.length }`.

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

- `searchActorsTypeahead(query, limit, { onError })`: `q = (query || '').trim()`,
  empty → `[]` without a request and without `onError`; `!ok` →
  `onError(new Error('HTTP <status>'))`, `[]`; a throw → `onError(e)`, `[]`;
  actors mapped to `{ did, handle, displayName: displayName || '', avatar: avatar || '' }`.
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

- `loadChallengeStandings(uri, { limit = 200 })`: dark → `{ rows: [], answered: false, failed: false }`;
  error or non-array → `{ rows: [], answered: false, failed: true }`; else
  the raw rows `{ participant_did, participant_handle, total, days_logged, rank_by }`
  (scaled ints for number; seconds for time; UNORDERED: the caller ranks by `rank_by`).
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
  (`count || 0`). Items `{ uri, did, handle: handle || '', value: record || { name }, joined }`
  (the `{ name }` half is never reached: a row with no `record` has no substrate, so `open` drops it).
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
body `{ subjectType: subject?.type, reason, subjectUri: uri || null, subjectDid: did || null, subjectCollection: collection || null, details: details ? String(details).slice(0, 1000) : null }`
(the port leaves out the half of a surrogate pair the cut leaves at the end, Build corrections);
`POST ${backend}/moderation/report` Bearer JSON; `!ok || success === false` →
throw `{ message: data.error || 'Report failed (<status>)', status, code? }`;
returns `data.report` (`{ id }`). Subjects (built by `utils/moderation.js#reportSubject`):
`{ type: 'account', did }` or `{ type: 'tracker'|'entry'|'comment'|'challenge', uri, did, collection }`.

#### 2.8.14 `supporterService`

- `startCheckout(oauthClient, plan)`: hidden form POST to
  `${backend}/api/stripe/create-checkout-session` with string fields
  `plan`, `session_token`, `user_did: session?.did || ''` (read only by a
  backend older than S0.7's review), `user_handle: session?.handle || ''`
  (a null/undefined field is omitted); throws `'Not signed in.'` without a
  token; the browser follows the 303 to Stripe.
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
`hasPendingReload`, `reloadForUpdate`, `deferNextUpdate`, `init` have no
port, and neither has `utils/updateGate.js` (§1.5): no launch hold, no
"Updating the app" in the sync words.

### 2.11 Stripe and Patreon on iOS

**Superseded (00 C-91, C-93; owner decision I-6).** The iOS app sells the
supporter subscription through the App Store and shows no Stripe, Patreon or
web link in any storefront: spec 24 owns supporters on iOS. The backend it
talks to is built (S0.7: §1.22's three `/api/appstore/*` rows and §2.4.10
above; 24 §5). The Swift mapping below that still names a link-out (§3.1's
`Platform/SupportLinks.swift`, §3.2's `AppConfig.patreonURL`, §3.8's
`checkoutURL`, `portalURL`, `patreonURL` and `stripeEnabled`, §4 step 12) is
removed by 00 §5's rename table; `SupporterService` is 24 §6.6's. The
paragraph below is kept as the question that was asked.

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
                                 proxyCall, readSpace, uploadBlob, status stream
      BFFModels.swift            BFFSessionInfo, BFFCapabilities, AuthStatus, SignInReason, InitializeResult,
                                 SessionResponse (Decodable), SpaceReadResult, SpaceReadRecord
      SessionTokenStore.swift    protocol + InMemorySessionTokenStore
      CallbackQuery.swift        readCallbackQuery port: the callback URL's params; strips them from every other URL
      WebAuthenticator.swift     protocol (implemented in the app with ASWebAuthenticationSession)
      AuthSession.swift          @MainActor @Observable: the useAuth.js state the UI observes
      RepoAgent.swift            protocol RepoAgent (4 primitives) + typed extensions (repo/space/simplespace/bsky)
      XRPCAgent.swift            struct XRPCAgent: RepoAgent over BFFClient
      AtprotoOutputs.swift       WriteOutput, GetRecordOutput, ListedRecord, ListRecordsOutput,
                                 SpaceListedRecord, SpaceListRecordsOutput, SpaceMember
    AppView/
      PostgRESTQuery.swift       query builder value type (select/eq/gt/gte/lt/lte/ilike/in/not/or/order/limit/maybeSingle/head count)
      AppViewClient.swift        executes queries; PostgRESTResponse, PostgRESTError; retries
    Public/
      HostSettings.swift         AppView URL + PLC URL overrides (KeyValueStore keys)
      PublicAppView.swift        buildXrpcUrl + GET helpers against the Bluesky AppView
      IdentityResolver.swift     didResolver.js + plcDirectoryService.js (actor: the handle cache)
  Services/
    TrackerCollections.swift     NS, TrackerCollections, trackerSubstrates
    TrackerService.swift         trackerService.js (loaders, singletons, direct writes, sorts, projectPercent)
    ProjectWriteChain.swift      actor serializing mutateProject
    SpaceService.swift           spaceService.js (+ SpaceSupportCache)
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
public struct AppConfig: Sendable, Hashable {
  public var backendURL: URL?          // VITE_BACKEND_URL; nil → auth/report/support "not configured"
  public var supabaseURL: URL?         // VITE_SUPABASE_URL
  public var supabaseAnonKey: String?  // VITE_SUPABASE_ANON_KEY
  public var webAppURL: URL?           // VITE_APP_URL: invite links, share URLs, OG image URLs
  public var oauthCallbackURL: URL     // default to.atpota.tracker://oauth/callback (00 C-15); must be in the backend's NATIVE_REDIRECT_URIS
  public var supabaseSchema: String = "trackerapp"
  public static let defaultOAuthCallbackURL: URL
  public init(backendURL: URL?, supabaseURL: URL?, supabaseAnonKey: String?, webAppURL: URL?,
              oauthCallbackURL: URL = AppConfig.defaultOAuthCallbackURL)
  public var appViewConfigured: Bool { supabaseURL != nil && !(supabaseAnonKey ?? "").isEmpty }
  public var callbackScheme: String { oauthCallbackURL.scheme ?? "" }
  public var backendBase: String? { get }                                   // (VITE_BACKEND_URL || '').replace(/\/+$/, ''); nil where the JS has ''
  public func backendEndpoint(_ path: String, query: String = "") -> URL?   // `${backendUrl}${path}`, then "?" + query when it is not empty
}
```

App: Info.plist keys `TrackerBackendURL`, `TrackerSupabaseURL`,
`TrackerSupabaseAnonKey`, `TrackerWebAppURL`,
`TrackerOAuthCallbackURL`, `TrackerCommit`, `TrackerBuildTimestamp`, set from
per-environment `.xcconfig` files. Empty strings read as nil. (`termsURL`
and `privacyPolicyURL` are added with supporters, 24 §6.6.)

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
public struct HTTPRequest: Sendable, Hashable {
  public var method: HTTPMethod
  public var url: URL
  public var headers: [String: String] = [:]
  public var body: Data? = nil
  public var timeout: TimeInterval? = nil       // the 8 s session check: a limit on the whole request, as the web's abort timer is
  public var followRedirects: Bool = true       // false only for the Stripe link-out (gone: 00 C-93)
}
public struct HTTPResponse: Sendable, Hashable {
  public var status: Int
  public var headers: [String: String]          // keys lowercased (A to Z only), however they are handed over
  public var body: Data
  public func header(_ name: String) -> String?
  public var ok: Bool { get }                   // res.ok: 200...299
}
public protocol HTTPTransport: Sendable {
  /// Throws only when there is no HTTP response (offline, DNS, TLS, timeout, cancellation).
  func send(_ request: HTTPRequest) async throws -> HTTPResponse
}
public final class URLSessionTransport: HTTPTransport, @unchecked Sendable {  // URLSession + a delegate for followRedirects=false
  public static var defaultConfiguration: URLSessionConfiguration { get }    // ephemeral: no cache, no cookies
  public init(configuration: URLSessionConfiguration = URLSessionTransport.defaultConfiguration)
}

// XRPCError.swift  (the shape 02-store §3.3 expects)
public struct XRPCError: Error, Sendable, Equatable, CustomStringConvertible {
  public var status: Int?      // nil = no response, or "Not authenticated"
  public var code: String?     // backend code verbatim
  public var message: String
  public init(status: Int?, code: String?, message: String)
  public static let notAuthenticated = XRPCError(status: nil, code: nil, message: "Not authenticated")
  public var isRecordNotFound: Bool   // code == "RecordNotFound" || status == 404 || message ~ /could not locate record/i
  public var description: String { message }
}
public func isTransientStatus(_ s: Int) -> Bool   // s >= 500 || s == 408 || s == 429
/// A read's `onError` (the JS `{ onError }` option): called at most once, before the read returns its empty
/// answer, so a caller can tell "didn't load" from "none". (Not `ReadFailed`: that name is 13's view.)
public typealias ReadErrorHandler = @Sendable (any Error) -> Void
// PostgRESTError (§3.6) and WebAuthError (§3.4) are declared in this file too, and every error here is Hashable (00 §3.5).
```

### 3.4 The BFF client and auth

```swift
public enum SignInReason: String, Sendable, Hashable, Codable { case expired, reauth
  public init?(code: String?)                       // SIGN_IN_CODES[code]
  public var code: String { get }                   // FRONTEND_SESSION_INVALID, OAUTH_SESSION_MISSING
}
public struct BFFCapabilities: Codable, Sendable, Hashable { public var spaces: Bool = false }   // read: only the boolean true is true
public struct BFFSessionInfo: Codable, Sendable, Hashable {
  public var did: String; public var sub: String
  public var handle: String?; public var displayName: String?; public var avatar: String?
  public init(did: String, sub: String? = nil, handle: String? = nil, displayName: String? = nil, avatar: String? = nil)   // sub: did unless given
}
public struct AuthStatus: Sendable, Hashable {
  public var offline: Bool; public var needsSignIn: Bool; public var signInReason: SignInReason?; public var session: BFFSessionInfo?
}
public struct InitializeResult: Sendable, Hashable { public var authenticated: Bool; public var session: BFFSessionInfo?; public var offline: Bool?
  public static let signedOut: InitializeResult }   // { authenticated: false, session: null }
/// The GET /oauth/session body (fields beyond these are ignored). Read key by key from the reply's JSONValue,
/// as the JS reads it, so no odd key makes the answer unreadable: `authenticated` and `oauthSessionMissing` are
/// true when truthy and false only for the boolean false; `capabilities` only when an object; `user` only with a `did`.
struct SessionResponse: Decodable {
  var success: Bool?; var authenticated: Bool?; var oauthSessionMissing: Bool?; var code: String?; var error: String?
  var capabilities: BFFCapabilities?
  var user: User?; struct User { var did: String; var handle: String?; var displayName: String?; var avatar: String? }
  init(json: JSONValue?)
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

  public nonisolated let config: AppConfig                        // AuthSession reads its callbackScheme

  public private(set) var sessionToken: String?
  public private(set) var userDid: String?
  public private(set) var session: BFFSessionInfo?
  public private(set) var capabilities: BFFCapabilities
  public private(set) var authError: String?
  public private(set) var offline: Bool
  public private(set) var needsSignIn: Bool
  public private(set) var signInReason: SignInReason?

  public nonisolated let statusUpdates: AsyncStream<AuthStatus>   // onChange / _emit; one reader; ends when the client is released
  public func status() -> AuthStatus                              // getStatus

  public func initialize() async -> InitializeResult                       // §2.2 steps 1, 3–9 (launch)
  public func completeSignIn(callbackURL: URL) async -> InitializeResult   // §2.2 step 2 from the callback URL (CallbackQuery.read), then 3–9;
                                                                           // called ONLY with the ASWebAuthenticationSession completion's URL
  public func revalidate() async -> AuthStatus                             // single-flight (a stored Task)
  public func loginURL(handle: String) throws -> URL                       // ${backend}/oauth/login?handle=&redirect_uri=<oauthCallbackURL>
  public func resolveAuthURL(handle: String) async throws -> URL           // the same with Accept: application/json → authUrl (§2.5);
                                                                           // throws XRPCError(status, code, error || "Sign-in could not be started (<status>)")
  public func signOut() async

  public func proxyCall(_ method: HTTPMethod, _ nsid: String, params: QueryItems = [],
                        body: JSONObject? = nil, atprotoProxy: String? = nil) async throws -> JSONValue
  public func proxyCallData(_ method: HTTPMethod, _ nsid: String, params: QueryItems = [],
                            atprotoProxy: String? = nil) async throws -> Data             // the reply's bytes, for OrderedJSON (00 C-33)
  public func readSpace(space: String, collections: [String], dids: [String]? = nil) async throws -> SpaceReadResult
  public func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue   // returns data (`{ blob }`)

  public nonisolated var agent: XRPCAgent { get }
}
```

Implementation notes (all §2.2/§2.3 rules hold verbatim):
- `failure(status:body:fallback:)` reproduces `_failure` and calls the
  sign-in setter (which yields on `statusUpdates` only on a change).
- `proxyCall` GET: `URL = config.backendEndpoint("/oauth/proxy", query: FormURLEncoding.query(items: params))`,
  headers `Authorization`, `X-XRPC-Method`, optional `X-Atproto-Proxy`; POST:
  `Content-Type: application/json`, body `body ?? [:]`. Decode the reply as
  JSON (non-JSON → `[:]`); `!(200..<300) || success == false` → throw the
  failure; else `noteSuccess()` (clears `.reauth`; when offline, starts a
  detached `revalidate()`), return `data["data"] ?? .null`.
- `uploadBlob`: `{ blob: bytes.base64EncodedString(), encoding: encoding ?? "application/octet-stream" }`.
- `signOut`: the local clears (with `authError`) and the yield, then the
  best-effort POST `/oauth/logout` with the token it held (§2.2).
- The 8 s timeout applies only to `/oauth/session`.
- No nonce: `BFFClient` has no `_startSignIn`/`_claimSignIn`, no
  `tracker-backend-signin` key and no `SIGN_IN_WINDOW_MS` (§2.5).
- Single-flight `revalidate`: store the `Task<AuthStatus, Never>` with the
  token it was sent with; callers about that token await the same task; it
  clears its place when done, unless another check has taken it. The
  request is made when `revalidate()` is called, with the token as it is
  then (the JS calls `fetch` in the same tick), and sent by the task.
- Every error a call throws is an `XRPCError`: a request with no answer is
  `XRPCError(status: nil, code: nil, message:)` with fixed English words,
  `"The request timed out"` for `URLError(.timedOut)` and `"fetch failed"`
  (Node's) for any other, never the error's `localizedDescription`, whose
  words differ between Linux and Apple's platforms and follow the device's
  language. 11 §11.1 words a failed sign-in from it, and both read as the
  host not answering there.
- `completeSignIn(callbackURL:)` reads the trip only off the configured
  callback: when everything before the URL's query is not
  `config.oauthCallbackURL` (ASCII letters compared without case), nothing
  is read off it, not `error` either, and steps 3 to 9 run on the saved
  session, as the web drops a returned session that lacks its nonce.
- A late answer never changes the session (§2.2, the iOS-only rule): every
  request remembers the token it carried.
- A proxy, space-read or upload reply is parsed off the actor (`@concurrent`,
  00 §6.1), so calls in flight do not wait on one another's pages.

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
  /// `query` is a URL's `search`: its query with the "?" in front, which is stripped (so a query handed
  /// over without it reads the same, unless it starts with a "?" of its own). Text past a second "?"
  /// is parsed as more params and set over the first part's (only the first extra "?" splits).
  /// Decoding is FormURLEncoding.decodeForm ("+" → space, then percent-decode); the rest is
  /// re-encoded with FormURLEncoding.encode per name and value, joined "k=v&…" in order.
  public static func read(_ query: String?) -> CallbackTrip
  public static func read(url: URL) -> CallbackTrip                  // read of the URL's search, "?" included, cut out of absoluteString
  /// A received URL with the four removed (and the rest re-serialized when any was found;
  /// returned unchanged otherwise). The router (11) applies it to every URL the app receives
  /// (onOpenURL, onContinueUserActivity) before routing or reading `ref`.
  public static func stripped(_ url: URL) -> URL
}
```

`completeSignIn` reads `trip.session`, `trip.did` and `trip.error` from
`CallbackQuery.read(url:)`: the callback URL's `search` as received, still
percent-encoded and with its "?" (the text of `absoluteString` from the
first "?" to the first "#", as `location.search` is);
an empty string counts as absent, as the JS `||` does. `stripped(_:)` keeps
the scheme, host, path and fragment as they were spelled and puts
`trip.query` in the query's place (no "?" when it is empty), so a universal
link's route is untouched.
Neither function ever writes a token: only `completeSignIn` does, and only
the web auth session's completion calls it.

```swift
public protocol WebAuthenticator: Sendable {
  /// Present the system web auth sheet and return the callback URL. Throws WebAuthError.cancelled on user cancel.
  @MainActor func authenticate(url: URL, callbackScheme: String) async throws -> URL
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
  public init(client: BFFClient, web: any WebAuthenticator, kv: any KeyValueStore, coordinator: any SignOutCoordinator)
  public func start() async                                 // ensureInit + watchClient (status stream → state; offline→online triggers spaces refresh via coordinator)
  public func login(handle: String) async                   // resolveAuthURL → web.authenticate → client.completeSignIn; cancel → authError = "access_denied";
                                                            // the same account signed in before and after → coordinator.signedInAgain()
  public func logout(discardClock: Bool = false, now: Date) async -> SignOutResult   // signOutEverywhere (store spec owns the coordinator steps);
                                                            // now: the store's clock (C-31); pushes no toast (below)
  public func revalidate() async
  public func connectivityRestored()                        // window 'online' → revalidate when offline
  public func didBecomeActive()                             // visibilitychange 'visible' → revalidate when offline
}
public protocol SignOutCoordinator: Sendable {
  @MainActor func settleLocalClock() -> Bool                // store
  @MainActor func resetAfterSignOut() async                 // called once the session shows signed out: resetTrackers(forgetSnapshot) + resetSpaces(forgetCache)
                                                            // before its first suspension, then await device.settleSignOut (reminders removed)
  @MainActor func spacesNeedRefresh()                       // refreshSpaces after leaving offline
  @MainActor func signedInAgain()                           // what the web's new page does for the account it was signed in on: store.refresh() + spaces.refresh()
}
public struct SignOutResult: Sendable, Hashable { public var ok: Bool; public var reason: String?   // reason "clock"
  public static let clockWarning: String; public static let clockWarningTTL: Duration }   // the refused sign-out's toast (info, 6000 ms)
```

The 60 s discard-clock confirmation window and its toast text are the
store/screens spec's (`useAuth.js#signOutEverywhere`); `AuthSession.logout`
follows it exactly, except that it pushes no toast: a refused sign-out returns
`SignOutResult(ok: false, reason: "clock")` and the caller pushes
`SignOutResult.clockWarning` (`info`, `clockWarningTTL`) on its `ToastCenter`.
`_clockWarnedAt` is the page's, so a `login` that leaves for the backend
forgets the refusal, as the page the web comes back to does.

App target:

```swift
@MainActor final class ASWebAuthenticator: NSObject, WebAuthenticator, ASWebAuthenticationPresentationContextProviding {
  // @MainActor: the session and its presentation anchor are main-actor UI objects, and the
  // isolation makes the class Sendable (WebAuthenticator: Sendable) under Swift 6.
  // Keep a strong reference to the running ASWebAuthenticationSession until it completes.
  // ASWebAuthenticationSession(url:, callback: .customScheme(scheme), completionHandler:)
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
  func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON   // the same, key order kept (00 C-33)
  func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue                       // POST via proxy
  func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue                       // { blob }
}
public struct XRPCAgent: RepoAgent { let client: BFFClient }

// AtprotoOutputs.swift. Each has a public memberwise init and is read from the reply key by key, as the
// services read `res?.data?.…`: a uri, cid, collection or cursor only when it is text and not empty (the JS
// `||`), a listed row with no `uri`, a space row with no `rkey` and a member with no `did` left out.
public struct WriteOutput: Sendable, Hashable { public var uri: String?; public var cid: String? }
public struct GetRecordOutput: Sendable, Hashable { public var uri: String?; public var cid: String?; public var value: JSONObject? }
public struct ListedRecord: Sendable, Hashable { public var uri: String; public var cid: String?; public var value: JSONObject }
public struct ListRecordsOutput: Sendable, Hashable { public var records: [ListedRecord]; public var cursor: String? }
public struct SpaceListedRecord: Sendable, Hashable { public var collection: String?; public var rkey: String; public var cid: String?; public var value: JSONValue? }
public struct SpaceListRecordsOutput: Sendable, Hashable { public var records: [SpaceListedRecord]; public var cursor: String? }

public extension RepoAgent {
  // com.atproto.repo
  func createRecord(_ input: JSONObject) async throws -> WriteOutput
  func putRecord(repo: String, collection: String, rkey: String, record: JSONObject) async throws -> WriteOutput
  func deleteRecord(repo: String, collection: String, rkey: String) async throws
  func getRecord(repo: String, collection: String, rkey: String) async throws -> GetRecordOutput
  func listRecords(repo: String, collection: String, limit: Int = 100, cursor: String? = nil) async throws -> ListRecordsOutput
  func describeRepo(repo: String) async throws -> [String]?          // collections
  // com.atproto.space
  func spacePutRecord(space: String, repo: String, collection: String, rkey: String, record: JSONObject) async throws -> JSONObject?
  func spaceDeleteRecord(space: String, repo: String, collection: String, rkey: String) async throws
  func spaceGetRecord(space: String, repo: String, collection: String, rkey: String) async throws -> JSONObject?
  func spaceListRecords(space: String, repo: String, collection: String, limit: Int = 100, cursor: String? = nil) async throws -> SpaceListRecordsOutput
  func listSpaces(limit: Int, cursor: String? = nil, type: String? = nil) async throws -> (uris: [String], cursor: String?)
  // com.atproto.simplespace
  func createSpace(_ input: JSONObject) async throws -> String?      // data.uri
  func updateSpace(_ input: JSONObject) async throws
  func deleteSpace(space: String) async throws
  func getSpace(space: String) async throws -> JSONObject?
  func putMember(space: String, did: String, read: Bool, write: Bool) async throws
  func removeMember(space: String, did: String) async throws
  func listMembers(space: String, limit: Int = 100, cursor: String? = nil) async throws -> (members: [SpaceMember], cursor: String?)
  // app.bsky (through the proxy, X-Atproto-Proxy did:web:api.bsky.app#bsky_appview)
  func getProfileViaProxy(actor: String) async throws -> JSONObject
}
public struct SpaceMember: Sendable, Hashable, Codable { public var did: String; public var read: Bool; public var write: Bool }   // AtprotoOutputs.swift
```

Test double: `FakeRepoAgent` (`Tests/TrackerKitTests/Support/`): repos kept in
memory by (space, repo, collection), listed newest first a page at a time
with cursors (a page goes on with the rkeys below its cursor, by their
bytes, as the reference PDS lists, so a record deleted between two pages
stops nothing), spaces with their members, uploads, a log of every call, and a
script (`failNext`, `fail`/`heal`, `answerNext`, `hold` at a `MockGate`).
Its header lists the methods it models; any other needs an answer scripted.

### 3.6 AppView (PostgREST)

```swift
public enum PostgRESTCount: String, Sendable, Hashable { case exact }
public struct QueryParam: Sendable, Hashable { public var name: String; public var value: String; public init(name:value:) }  // == by code units
public struct PostgRESTQuery: Sendable, Hashable {                       // == and hash by code units ("é" and "e\u0301" are two queries)
  public let table: String
  public private(set) var params: [QueryParam]                           // read-only views of what was built
  public private(set) var count: PostgRESTCount?
  public private(set) var head: Bool
  public private(set) var isMaybeSingle: Bool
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
  // Storage note: keep the params as `[QueryParam]`, NOT `[(String, String)]`: tuples are not Equatable. `select`, `order`
  // and `limit` REPLACE their key in place (postgrest-js `searchParams.set`, keeping the key's first position;
  // `order` appends ",col.dir" to the existing value); every filter APPENDS a new pair (`searchParams.append`).
}
// PostgRESTError is Net/XRPCError.swift's (00 §3.5), not declared here.
public struct PostgRESTResponse: Sendable, Hashable {                   // + public init(data:error:count:status:)
  public var data: JSONValue?      // array, object (maybeSingle), or nil
  public var error: PostgRESTError?
  public var count: Int?
  public var status: Int            // 0 = transport failure
  public var rows: [JSONObject] { get }   // data as an array of objects, [] otherwise
}
public struct AppViewClient: Sendable {
  public init?(config: AppConfig, transport: any HTTPTransport)          // nil when not configured (supabase === null), or the address is not http(s)
  public func execute(_ q: PostgRESTQuery) async -> PostgRESTResponse    // never throws; retries GET/HEAD per §2.6; a cancelled task is an abort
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
  public static let appViewProxyHeader = AppViewProxy.header   // "did:web:api.bsky.app#bsky_appview", RepoAgent.swift's one literal
  public init(kv: any KeyValueStore)
  public func appViewURL() -> String
  public func setAppViewURL(_ url: String?)
  public func plcDirectoryURL() -> String
  public func setPLCDirectoryURL(_ url: String?)
  public func xrpcURL(_ method: String, _ params: QueryItems = []) -> URL?     // buildXrpcUrl; nil unless an http(s) address with a host
  public func plcURL(did: String, subPath: String = "") -> URL?                // buildPlcDirectoryUrl; the same
}
public struct PublicAppView: Sendable {
  public let hosts: HostSettings
  public init(hosts: HostSettings, transport: any HTTPTransport)
  public func get(_ method: String, _ params: QueryItems = []) async throws -> (status: Int, json: JSONValue?)  // json only for 2xx
  public func getProfiles(rawQuery: String) async throws -> (status: Int, json: JSONValue?)  // repeated actors=
  public static func profilesQuery(actors: [String]) -> String                  // actors=<encodeURIComponent(d)>&…
}
public struct DidResolution: Sendable, Hashable { public var did: String; public var pdsEndpoint: String; public var didDoc: JSONObject }
public struct PdsRecord: Sendable, Hashable { public var did: String; public var pdsEndpoint: String; public var uri: String; public var cid: String?; public var value: JSONObject }
// HTTPStatusError (err.status in JS) is Net/XRPCError.swift's (00 §3.5), not declared here.
public actor IdentityResolver {                  // didResolver.js
  public init(hosts: HostSettings, transport: any HTTPTransport)
  public func resolveDidToHandle(_ did: String?) async -> String?          // cached forever, failures cached as nil
  public func resolveHandleToDid(_ handle: String) async throws -> String?
  public func fetchFromPlcDirectory(_ did: String, subPath: String = "") async throws -> JSONValue   // as it came: /log answers a list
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
// TrackerCollections.swift: removed (00 §4.1). trackerNS, TrackerCollection.<case>.nsid, substrate.collection.nsid
// and Substrate.order are Model/Collections.swift's; buildAtUri is Util/AtURI.swift's; todayLocalDate(d) is cal.dayKey(d).

// TrackerService.swift (as built by unit 3d, 00 §5's renames applied)
public struct TrackerService: Sendable {
  public init(agent: any RepoAgent, ids: any IDSource, clock: any StoreClock)       // project writes wait in ProjectWriteChain.shared
  init(agent: any RepoAgent, ids: any IDSource, clock: any StoreClock, projectWrites: ProjectWriteChain)   // a test's own chain
  public static let bskyProfileCollection = "app.bsky.actor.profile"
  public func createTracker(did: String, substrate: Substrate, fields: JSONObject = [:]) async throws -> RepoRecord
  public func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord]                      // loadTrackersOfKind: unsorted
  public func loadAllTrackers(did: String, onError: (@Sendable (Substrate, any Error) -> [RepoRecord])? = nil) async -> [RepoRecord]
  public func updateTracker(did: String, substrate: Substrate, rkey: String, patch: RecordPatch = RecordPatch()) async throws -> RepoRecord
  public func deleteTracker(did: String, substrate: Substrate, rkey: String) async throws
  public func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord]        // unsorted (C-6)
  public func loadFolders(did: String) async throws -> [RepoRecord]          // + challenges, participations, follows, likes,
  public func loadChallenges(did: String) async throws -> [RepoRecord]       //   blocks, dashboards, widgets: byNewest
  public func loadParticipations(did: String) async throws -> [RepoRecord]
  public func loadFollows(did: String) async throws -> [RepoRecord]
  public func loadLikes(did: String) async throws -> [RepoRecord]
  public func loadBlocks(did: String) async throws -> [RepoRecord]
  public func loadDashboards(did: String) async throws -> [RepoRecord]
  public func loadDashboardWidgets(did: String) async throws -> [RepoRecord]
  public func loadCheckinRecords(did: String) async throws -> [RepoRecord]                                      // byOccurrence
  public func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord?            // nil = absent
  public func loadPreferences(did: String) async throws -> RepoRecord?       // + loadCheckins, loadRunningTimer, loadProgress,
  public func loadBskyProfileRecord(did: String) async -> JSONObject?        //   loadReferral, loadProfile: loadSingleton of each
  public func logNumber(did: String, trackerUri: String, date: String, value: Int, note: String? = nil,
                        visibility: TrackerVisibility = .unlisted) async throws -> RepoRecord
  public func appendEntry(did: String, trackerUri: String, substrate: Substrate, date: String, note: String? = nil, title: String? = nil,
                          choice: String? = nil, fields: [FieldValue]? = nil, images: [EntryImage]? = nil,
                          visibility: TrackerVisibility = .unlisted) async throws -> RepoRecord
  public func loadEntries(did: String, trackerUri: String) async throws -> [RepoRecord]                         // byEntryTime
  public func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]]                          // keyed String(tracker); canonically equivalent texts are one key (Build corrections)
  public func deleteEntry(did: String, rkey: String) async throws
  public func deleteEntryForDate(did: String, trackerUri: String, date: String) async throws
  public func mutateProject(did: String, rkey: String, space: String? = nil,
                            _ mutator: @escaping @Sendable (inout TrackerValue) -> Void) async throws -> RepoRecord   // C-29
  public func toggleMilestone(did: String, rkey: String, milestoneId: String, space: String? = nil) async throws -> RepoRecord
}
// The comparators are Model/RecordOrder.swift's free byNewest, byEntryTime, byOccurrence and Array.stableSorted(by:);
// stripLinkedDone, toggledMilestones and projectPercent are RecordBuilders' (01 §4.15).

// ProjectWriteChain.swift
// ONE module-global chain (JS `_projectWriteChain`). An actor alone does NOT serialize:
// it is re-entrant at every `await`, so a plain `func run(op) { try await op() }`
// interleaves two runs (verified with swiftc 6.4.1: a-read, b-read, b-write, a-write).
// Chain each run on the previous run's task instead; a failed run never breaks the chain.
actor ProjectWriteChain {
  static let shared = ProjectWriteChain()
  private var tail: Task<Void, Never>? = nil
  private let joined: (@Sendable () -> Void)?   // told when a run has joined, before it waits: how a test queues runs without a clock
  init(joined: (@Sendable () -> Void)? = nil)
  func run<T: Sendable>(_ op: @escaping @Sendable () async throws -> T) async throws -> T {
    let previous = tail
    let task = Task { () async throws -> T in
      await previous?.value          // wait for the run before this one (its outcome ignored)
      return try await op()
    }
    tail = Task { _ = try? await task.value }
    joined?()
    return try await task.value
  }
}
// (compiled with -swift-version 6 -strict-concurrency=complete on Linux; two concurrent runs log a-read, a-write, b-read, b-write)

// SpaceService.swift
public enum SpaceProbeReason: String, Sendable, Hashable { case backend, pds }
public struct SpaceProbe: Sendable, Hashable { public var supported: Bool; public var reason: SpaceProbeReason?; public var error: XRPCError?
  public init(supported: Bool, reason: SpaceProbeReason? = nil, error: XRPCError? = nil) }   // error: an HTTPStatusError keeps its status and words; any other error is BFFClient's no-answer words
public actor SpaceSupportCache {      // memory + kv "tracker-spaces-support" {v, at}
  public static let key: String; public static let noTTL: Double        // "tracker-spaces-support"; 24 h in ms
  public init(kv: any KeyValueStore, now: @escaping @Sendable () -> Date)
  public init(kv: any KeyValueStore, clock: any StoreClock)            // now: clock.now()
  public func cached() -> Bool?; public func store(_ v: Bool); public func reset()
}
public struct SpaceService: Sendable {
  public init(agent: any RepoAgent, client: BFFClient, cache: SpaceSupportCache, ids: any IDSource, clock: any StoreClock)
  public func probeSupport(capabilities: BFFCapabilities, hasAgent: Bool, force: Bool = false) async -> SpaceProbe
  public func listSpaces(type: String? = nil) async throws -> [String]
  public func getSpace(_ space: String) async throws -> JSONObject?
  public func createSpace(type: String, skey: String? = nil, readPolicy: JSONObject? = nil, writePolicy: JSONObject? = nil, appAccess: JSONObject? = nil) async throws -> String?
  public func updateSpace(_ space: String, readPolicy: JSONObject? = nil, writePolicy: JSONObject? = nil, appAccess: JSONObject? = nil) async throws
  public func deleteSpace(_ space: String) async throws
  public func ensurePersonalSpace(did: String) async throws -> String
  public func createGroupSpace(did: String, name: String?, description: String?, members: [String]) async throws -> String
  public func writeSpaceDescriptor(did: String, space: String, name: String?, description: String?, rkey: String? = nil) async throws -> (rkey: String, value: JSONObject)
  public func loadSpaceLabel(_ space: String) async throws -> String?
  public func listMembers(_ space: String) async throws -> [SpaceMember]
  public func putMember(_ space: String, did: String, read: Bool = true, write: Bool = true) async throws
  public func removeMember(_ space: String, did: String) async throws
  public func putSpaceRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws -> JSONObject?
  public func deleteSpaceRecord(space: String, did: String, collection: String, rkey: String) async throws
  public func getSpaceRecord(space: String, did: String, collection: String, rkey: String) async throws -> JSONObject?
  public func listSpaceRecords(space: String, did: String, collection: String) async throws -> [SpaceRecord]
  public func readAcrossMembers(space: String, collections: [String], dids: [String]? = nil) async throws -> SpaceReadResult
  public static func isOwnSpace(_ spaceUri: String, did: String) -> Bool
  public func loadSpaceTrackers(did: String, space: String, onError: (@Sendable (Substrate, any Error) -> [RepoRecord])? = nil) async -> [RepoRecord]   // onError asked in Substrate.order, after every read
  public func loadSpaceEntriesByTracker(did: String, space: String) async throws -> [String: [RepoRecord]]
  public func loadSpaceFolders(did: String, space: String) async throws -> [RepoRecord]
  public func loadSpaceBundle(did: String, space: String) async -> SpaceBundle   // 02-store's type; failed as an ordered, de-duplicated [String]
  public func loadSpaceChallengeField(space: String, substrate: String?) async throws -> SpaceChallengeField   // TRACKER_COLLECTIONS[substrate] by registry key
}
public struct SpaceRecord: Sendable, Hashable, Codable { public var uri: String; public var cid: String?; public var rkey: String; public var did: String; public var space: String; public var collection: String; public var value: JSONValue? }
// The next two are declared in Net/BFF/BFFModels.swift (§3.1: BFFClient.readSpace returns them), not here. Read as the JS
// reads `data` (`records || []`, `members || []`, `!!partial`): a missing key is empty, a row that is no record is left out.
public struct SpaceReadRecord: Sendable, Hashable, Codable { public var did: String; public var collection: String; public var rkey: String; public var cid: String?; public var uri: String; public var value: JSONValue? }
public struct SpaceReadResult: Sendable, Hashable, Codable { public var space: String?; public var records: [SpaceReadRecord]; public var members: [String]; public var partial: Bool; public var failures: [Failure]
  public struct Failure: Sendable, Hashable, Codable { public var did: String; public var error: String } }
public struct SpaceChallengeField: Sendable, Hashable { public var participants: [SpaceReadRecord]; public var trackers: [SpaceReadRecord]; public var entriesByTracker: [String: [SpaceReadRecord]]; public var partial: Bool; public var members: [String] }
let unsupportedSpaceCodes: Set<String> = ["MethodNotImplemented", "InvalidRequest", "XRPCNotSupported", "NotImplemented"]
func looksUnsupported(_ e: Error) -> Bool

// ConnectionService.swift (as built by unit 3d; ConnectionPreview and SampleFields are 00 §3.7's, declared first in this file)
public struct ConnectionService: Sendable {
  public static let page = 100, defaultMaxPages = 40
  public init(agent: any RepoAgent, clock: any StoreClock)       // clock.cal: the local day deriveEntries puts a record on
  public func listForeignRecords(did: String, collection: String?, maxPages: Int = defaultMaxPages) async throws -> (records: [JSONValue], capped: Bool)
  public func listRepoCollections(did: String) async -> [String]?
  public func previewConnection(did: String, connection: ConnectionConfig?, scale: Int = 0) async throws -> ConnectionPreview   // deriveEntries @concurrent, off the caller's actor
  public func fetchSampleFields(did: String, collection: String?) async -> SampleFields   // queryOrdered (C-33); paths sorted with jsLocaleCompare
}
// public struct SampleFields: Sendable, Hashable { sample: OrderedJSON?; fields: [SamplePath]; count: Int? }   (00 §3.7; SamplePath is 05's)

// PostService.swift (as built by unit 3d; Mention, ComposedPost and PostResult are 00 §3.7's, declared first in this file)
public enum PostServiceError: Error, Sendable, Hashable, CustomStringConvertible { case notSignedIn, emptyPost }   // 'not signed in', 'empty post'
public struct PostService: Sendable {
  public static let collection = "app.bsky.feed.post", maxThumbBytes = 976 * 1024, thumbWait: Duration = .seconds(5)
  public init(agent: any RepoAgent, transport: any HTTPTransport, ids: any IDSource, clock: any StoreClock)
  init(agent: any RepoAgent, transport: any HTTPTransport, ids: any IDSource, clock: any StoreClock,
       timers: @escaping @MainActor @Sendable () -> any StoreTimers)   // the thumb's wait on a test's timers (00 §6.4 pitfall 47)
  public func createBskyPost(did: String, text: String, facets: [Facet]? = nil, embed: JSONObject? = nil, langs: [String]? = nil) async throws -> PostResult
  public func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult   // StoreServices' shape (00 §3.7, C-6)
}

// BskyService.swift
public struct ActorSummary: Sendable, Equatable, Codable { public var did: String; public var handle: String; public var displayName: String; public var avatar: String }
public struct BskyProfile: Sendable, Equatable, Codable { public var did: String; public var handle: String; public var displayName: String; public var avatar: String; public var description: String }   // init(from:) reads the profile object as getProfiles does: a missing or non-text field is ""; only a missing or non-text `did` throws
public struct BskyService: Sendable {
  public init(appView: PublicAppView)
  public func searchActorsTypeahead(_ query: String?, limit: Int = 8, onError: ReadErrorHandler? = nil) async -> [ActorSummary]   // onError: HTTPStatusError(status, "HTTP <status>"), the transport error, JSONSyntaxError, or URLError(.badServerResponse) for the JS's TypeError; an actor with no text `did` is left out
  public func getProfiles(_ dids: [String?]) async -> OrderedProfiles     // ordered map did → BskyProfile (response order)
}
public struct OrderedProfiles: Sendable, Equatable {   // a JSStringMap: keyed by the DID's code units, as the JS Map is; == compares the DIDs by code unit, in order, and the profiles
  public var order: [String] { get }; public init(); public subscript(did: String) -> BskyProfile? { get }
  public var profiles: [BskyProfile] { get }; public var count: Int { get }; public var isEmpty: Bool { get }
  public mutating func set(_ profile: BskyProfile, for did: String)   // Map#set: a repeat keeps its place, takes the later profile
}

// FriendsService.swift
public struct PublicTrackerName: Sendable, Hashable, Codable { public var name: String; public var createdAt: String? }   // String(name), created_at || null
public struct FriendsService: Sendable {
  public static let inChunk = 50
  public init(appView: PublicAppView, db: AppViewClient?)
  public func loadBskyFollows(did: String?, max: Int = 200) async -> (follows: [ActorSummary], answered: Bool)
  public func loadPublicTrackerNames(_ dids: [String]) async -> (byDid: [String: [PublicTrackerName]], answered: Bool)
}

// FeedService.swift
public struct FeedItem: Sendable, Hashable, Codable, Identifiable { /* every key of §2.8.7, JS names; value/goal/rating/fields/fieldSchema/images as JSONValue */ }
public struct Relationship: Sendable, Equatable { public var viewerFollowsOwner: Bool?; public var ownerFollowsViewer: Bool? }
public struct ThreadComment: Sendable, Equatable, Codable { public var uri: String; public var did: String; public var handle: String?; public var text: String?; public var createdAt: String? }
public struct Engagement: Sendable, Equatable { public var likeCount: Int; public var likedByMe: Bool; public var comments: [ThreadComment] }
public struct BlockEdges: Sendable, Hashable { public var outgoing: Set<String>; public var incoming: Set<String>
  public init(outgoing: Set<String> = [], incoming: Set<String> = []) }
public struct FeedService: Sendable {
  public static let subjectCollection = "to.atpota.tracker.entry"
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
  public func loadEngagement(subjectUri: String?, viewerDid: String?, blockedDids: [String] = [], localOutgoing: Bool = false, onError: ReadErrorHandler? = nil) async -> Engagement
  func enrichEntries(_ rows: [JSONObject], viewerDid: String?, exclude: Set<String>) async -> [FeedItem]
  // Internal composition: the feeds, loadEngagement and NotificationService read the blocks through
  // `func blockEdgesRead(viewerDid:) async -> (BlockEdges, (any Error)?)` and check the returned error,
  // never a flag a closure sets; the public onError forms wrap it.
}
// The caller's block inputs (hooks/useOwnRecords.js#ownBlockRead): the store's own blocks, and
// localOutgoing only once ownRecordsState(store, online) == .known (05). A @MainActor read of the store,
// so it lives with the store (owner 02), not in this file:
//   func ownBlockRead() -> (blockedDids: [String], localOutgoing: Bool)
public actor UserLevelCache {          // hooks/useUserLevel.js module cache, keyed by the DID's code units
  public init()
  public func prime(_ levels: [String: UserLevel])
  public func cached(_ did: String) -> UserLevel?? // .none = unknown, .some(nil) = known none; "" is always unknown
  public func level(for did: String, loader: LevelingService, onError: ReadErrorHandler? = nil) async -> UserLevel?
  // JS parity (hooks/useUserLevel.js): prime() sets only the DIDs present in the map (a DID with
  // no level row stays unknown); level(for:) keeps what loadLevel answered (a level, or nil for no
  // row) for the process lifetime, no expiry. A read that FAILED is not kept: it answers nil, calls
  // onError once, and the next call reads again (the hook's retry(), next mount, back online).
  // Not loaded at all for "" or when the AppView is dark (nil, nothing kept). It reads through
  // LevelingService's internal levelRead(_:), which returns the error beside the level.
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
public struct UserLevel: Sendable, Equatable, Codable { public var did: String; public var handle: String?; public var xp: Int; public var equippedBadge: String }   // init(from:): a missing handle, xp or equippedBadge is nil, 0, ""; `did` is required
public struct LevelingService: Sendable {
  public static let columns = "did,handle,xp,equipped_badge"
  public init(db: AppViewClient?)
  public var isConfigured: Bool { db != nil }
  public func loadLevel(_ did: String?, onError: ReadErrorHandler? = nil) async -> UserLevel?
  func levelRead(_ did: String?) async -> (level: UserLevel?, error: (any Error)?)     // loadLevel's read, the error returned (UserLevelCache)
  public func loadLevels(_ dids: [String?]) async -> [String: UserLevel]
  public func loadLeaderboard(limit: Int = 50, onError: ReadErrorHandler? = nil) async -> [UserLevel]
  static func toLevel(_ row: JSONObject?) -> UserLevel?     // xp: Number(xp) || 0 cut toward zero (jsInt(saturating:)); the leaderboard's xp > 0 judges the uncut figure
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

// ReportService.swift (ReportSubject and ReportType are 06's, Util/Social/Moderation.swift: 00 §5)
public struct ReportReason: Sendable, Equatable { public var value: String; public var label: String; public var help: String }
public struct ReportService: Sendable {
  public static let reasons: [ReportReason]              // §2.8.13 verbatim, in order
  public static let detailsMax = 1000
  public static let subjectLabels: [String: String]      // account, tracker, entry, challenge
  public static func subjectLabel(_ type: String?) -> String   // default "content"
  public init(config: AppConfig, transport: any HTTPTransport)
  public var reportingEnabled: Bool { config.backendBase != nil }   // `!!BACKEND_URL`: the address with its trailing "/"s off
  public func submitReport(token: String?, subject: ReportSubject?, reason: String, details: String = "") async throws -> JSONObject   // throws XRPCError{status,code}
}

// SupporterService.swift (24 §6.6; checkoutURL, portalURL, patreonURL and stripeEnabled are removed, C-93;
// K3.8 adds appAccountToken(token:) and verifyAppStore(token:signedTransaction:signedRenewalInfo:))
public struct SupporterInfo: Sendable, Equatable, Codable { public var active: Bool; public var tier: String?; public var source: String?; public var sources: [String]
  public init(json: JSONObject); public var json: JSONObject }   // read as the web reads it: !!active, texts only, sources per 24 §6.6
public struct SupportInfo: Sendable, Equatable { public var ok: Bool; public var supporter: SupporterInfo?; public var stripeConfigured: Bool?
  public static let unknown: SupportInfo }
public struct SupporterService: Sendable {
  public init(config: AppConfig, transport: any HTTPTransport, db: AppViewClient?)
  public func fetchSupportInfo(token: String?) async -> SupportInfo
  public func readSupporterSet(_ dids: [String?]) async -> Set<String>?
}

// LiveStoreServices.swift — the 02-store `StoreServices` protocol over the services above (as built by unit 3e)
public struct LiveStoreServices: StoreServices {
  public let trackers: TrackerService; public let connections: ConnectionService; public let spaces: SpaceService
  public let posts: PostService; public let identity: IdentityResolver
  public init(trackers: TrackerService, connections: ConnectionService, spaces: SpaceService, posts: PostService, identity: IdentityResolver)
  public init(agent: any RepoAgent, client: BFFClient, identity: IdentityResolver, spaceCache: SpaceSupportCache,
              transport: any HTTPTransport, ids: any IDSource, clock: any StoreClock)   // every service over one agent (the app's: client.agent)
  // loadTrackers: TrackerService.loadTrackers sorted byNewest (stable); loadOwnCollection: the collection's JS loader
  // (loadFolders ... loadDashboardWidgets byNewest, loadCheckinRecords byOccurrence), any other collection byNewest (C-6);
  // getRecord: the value, nil on isRecordNotFound; the raw writes and space writes through trackers.agent / spaces.
}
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
3. **BFF**: `SessionTokenStore` (in-memory), `CallbackQuery` (§5.16),
   `BFFClient`, `RepoAgent` + `XRPCAgent`, `AuthSession`. Test the state
   machine against `MockTransport` (§5.2).
4. **Backend native-redirect change** (§2.5) — needed before an end-to-end
   sign-in on a device; can land in parallel with 2–3.
5. **Public hosts**: `HostSettings`, `PublicAppView`, `IdentityResolver`.
6. **AppView**: `PostgRESTQuery`, `AppViewClient` (§5.4).
7. **TrackerService** + `LiveStoreServices` → unblocks the store spec.
8. **ConnectionService**, **SpaceService** (needs `readSpace`), **PostService**.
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
| `BFFClient.loginURL(handle: "alice.bsky.social")` (callback `tracker://oauth/callback`) | `<backend>/oauth/login?handle=alice.bsky.social&redirect_uri=tracker%3A%2F%2Foauth%2Fcallback` |
| uploadBlob body for bytes `[0,1,2,250,251,252,253,254,255]`, no encoding | `{"blob":"AAEC+vv8/f7/","encoding":"application/octet-stream"}` |

### 5.2 BFF state machine (`BFFClientTests`)

Each row: stored state → scripted `/oauth/session` → expected result and state.

1. No `backendURL` → `initialize()` = `{ authenticated: false, session: nil }`, `authError == "VITE_BACKEND_URL is not set."`, no request.
2. `completeSignIn(tracker://oauth/callback?session=abc&did=did:plc:x)`, session 200
   `{ success, authenticated: true, oauthSessionMissing: false, capabilities: { spaces: true }, user: { did: "did:plc:x", handle: "x.test", displayName: "X", avatar: "a", followersCount: 3 } }`
   → `{ authenticated: true, offline: false }`; `tokens.token(for: "did:plc:x") == "abc"`, `activeDid == "did:plc:x"`;
   `session == { did: "did:plc:x", sub: "did:plc:x", handle: "x.test", displayName: "X", avatar: "a" }`;
   `capabilities.spaces == true`; profile cache key `tracker-backend-profile-did:plc:x` written; `authError == nil`.
3. `completeSignIn(…?error=access_denied)` with no stored token → `{ authenticated: false }`, `authError == "access_denied"`, no session request.
4. The same with a stored valid token → authenticated, `authError == nil` (stale error dropped).
5. Stored token, `isKnownOffline() == true` → `{ authenticated: true, offline: true }`, NO request; session from cache when `cache.session.did == did`, else `{ did, sub: did }`; capabilities from cache or `{ spaces: false }`.
6. Stored token, transport throws → offline as 5. Statuses 500, 503 (`VALIDATION_TRANSIENT_ERROR`), 408, 429 → offline as 5.
7. 401 `{ code: "FRONTEND_SESSION_INVALID", authenticated: false }` → `{ authenticated: false, session: nil }`; token AND active pointer removed; `userDid` still `"did:plc:x"`; profile cache kept.
8. 200 `{ authenticated: false }` → as 7.
9. 200 `{ authenticated: true, oauthSessionMissing: true, user: { did } }` → authenticated, `needsSignIn == true`, `signInReason == .reauth`; nothing yielded on `statusUpdates` by initialize itself.
10. `revalidate()`: 401 `{ code: "OAUTH_SESSION_MISSING" }` → `offline false, needsSignIn true, .reauth`, one yield; 401 without code → `.expired`; 400 → `.expired`; 503 or a thrown request → no change, no yield; 200 authenticated → applied, one yield; two concurrent calls → ONE request, both get the same status; no token → returns the status without a request.
11. `proxyCall` 401 `{ success: false, error: "Invalid or expired session", code: "FRONTEND_SESSION_INVALID" }` → throws `XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "Invalid or expired session")`; `needsSignIn/.expired`; one yield. The same failure again → no second yield.
12. `readSpace` 401 `{ success: false, authenticated: false }` → `XRPCError(401, "FRONTEND_SESSION_INVALID", "Space read failed (401)")`, `.expired`.
13. `proxyCall` 401 `{ code: "SESSION_EXPIRED" }` → `XRPCError(401, "SESSION_EXPIRED", …)`, sign-in state unchanged.
14. `proxyCall` 200 while `.reauth` → cleared to nil (yield); while `.expired` → stays.
15. `proxyCall` 200 while offline → a `/oauth/session` request follows (revalidate).
16. `proxyCall` 400 `{ success: false, error: "Could not locate record: at://did:plc:x/to.atpota.tracker.profile/self", code: "RecordNotFound" }` → `isRecordNotFound == true`.
17. `proxyCall` 502 with an HTML body → `XRPCError(502, nil, "Proxy call failed (502)")`.
18. `proxyCall` 200 `{ success: false, error: "x" }` → throws `XRPCError(200, nil, "x")`.
19. `proxyCall` with no token → `XRPCError.notAuthenticated` (status nil), no request.
20. `signOut()` → one `POST <backend>/oauth/logout` with the Bearer; token, pointer and profile cache removed, session nil, capabilities `{ spaces: false }`, all flags false, `authError` nil, one yield. A thrown logout request still clears everything.
21. `resolveAuthURL` with `Accept: application/json` → `200 { authUrl }` → that URL; `400 { error: "Invalid redirect_uri. Must be an allowed frontend URL." }` → throws with that message (native redirect missing from `NATIVE_REDIRECT_URIS`).
22. `needsSignIn`/`.expired` after a proxy 401, then `completeSignIn(…?session=fresh&did=did:plc:x)` whose check throws or answers 503 → `{ authenticated: true, offline: true }`, `needsSignIn == false`, `signInReason == nil`, token `fresh`; no yield.
23. `signOut()` whose logout request is held, and a `completeSignIn` that ends meanwhile → the new session's token, pointer and profile cache stay; the one yield is the sign-out's.
24. A request with no answer: `URLError(.timedOut)` → `XRPCError(nil, nil, "The request timed out")`; any other thrown error → `XRPCError(nil, nil, "fetch failed")`.

### 5.3 Store contract (`RetryableTests`, shared with 02-store)

`XRPCError` cases the store must classify (online): `(nil, nil, "x")` → retry;
`(401, "FRONTEND_SESSION_INVALID")`, `(401, "OAUTH_SESSION_MISSING")`,
`(503, "VALIDATION_TRANSIENT_ERROR")`, `(500, nil)`, `(429, nil)`, `(408, nil)` → retry;
`(400, "InvalidRequest")`, `(401, "SESSION_EXPIRED")`, `(403, nil)`, `(404, nil)` → drop.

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

- `looksUnsupported`: status 404 → true; 501 → true; `code: "MethodNotImplemented"` at 400 → true; message `"Unknown XRPC method: com.atproto.space.listSpaces"` → true; `"Not Implemented"` → true; `(401, "FRONTEND_SESSION_INVALID")` → false; `(nil, nil, "The network connection was lost.")` → false.
- `probeSupport(capabilities: {spaces:false})` → `{ false, .backend }`, no request; stored `{v:false, at: now − 23 h}` → `{ false, .pds }`, no request; `at: now − 25 h` → probes; probe 501 → stores `{v:false}`, `.pds`; probe 503 → `{ false, nil, error }`, nothing stored; probe 200 → stores `{v:true}`; `force: true` skips the cache.
- `listSpaceRecords(space: "at://did:plc:a/space/to.atpota.tracker.group/3kg", did: "did:plc:b", collection: "to.atpota.tracker.entry")` with a record `{ rkey: "3k", cid: "c", value: {a:1} }` (no collection) → `{ uri: "at://did:plc:a/space/to.atpota.tracker.group/3kg/did:plc:b/to.atpota.tracker.entry/3k", cid: "c", rkey: "3k", did: "did:plc:b", space: <space>, collection: "to.atpota.tracker.entry", value: {a:1} }`; a record without `value` → `value == nil`.
- `ensurePersonalSpace(did: "did:plc:x")`: createSpace throws code `SpaceAlreadyExists` → `"at://did:plc:x/space/to.atpota.tracker.personal/self"`; createSpace body `{ type: "to.atpota.tracker.personal", skey: "self", readPolicy: {$type:"com.atproto.simplespace.defs#memberListPolicy"}, writePolicy: {same}, appAccess: {$type:"com.atproto.simplespace.defs#open"} }`; a failing putMember is swallowed.
- `loadSpaceLabel`: records `[challenge {name:"League"}, folder {name:""}, folder {name:"Family"}]` → `"Family"`; `[challenge {name:"League"}]` → `"League"`; `[]` → `nil`.
- `writeSpaceDescriptor(name: 250 × "a")` → `name` has 200 UTF-16 units; record has `members: []`, `visibility: "unlisted"`.
- `loadSpaceBundle` with the entry read failing and the `time` tracker read failing → `failed == ["to.atpota.tracker.time", "to.atpota.tracker.entry"]`, de-duplicated, in the order the reads are listed (the JS's order of failure, for reads that fail together); `entriesByTracker == [:]`.

### 5.7 `ConnectionService`

- 45 available pages, default cap → exactly 40 requests, `capped == true`; 3 pages → `capped == false`.
- `listRepoCollections`: throw → `nil`; `{ collections: [] }` → `[]`; missing key → `[]`.
- `previewConnection` with no `collection` → `{ records: 0, entries: [], capped: false }`, no request.
- `fetchSampleFields` throw → `{ sample: nil, fields: [], count: nil }`.
- `fetchSampleFields` order (node `localeCompare`, reproduced by `jsLocaleCompare`, 00 §3.10; Foundation's `compare(_:locale: Locale(identifier: "en"))` gives the same on Linux):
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
- `searchActorsTypeahead("mira", 8, onError:)`: a 502 → `[]` and `onError` once with message `"HTTP 502"`; a thrown fetch → `[]` and `onError` once with the transport error; `"  "` → `[]`, no request, no `onError`.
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
- `loadRelationship(V, V)` → `{nil, nil}`, no request; error answers → `{false, false}`; a thrown request → `{nil, nil}`.
- `loadUserFeed(did: X)` where X is in the exclusion set → `[]` with no entry query.
- `loadFollowingFeed` with no AppView and `followees ["a","a",""]` → `followingCount == 2`; all targets blocked → `{ [], 0 }`, no entry query.
- Enrichment of entry row `{uri:U, did:"did:plc:m", handle:"m.test", tracker_uri:"T", tracker_kind:null, entry_date:"2026-10-18", value:5, created_at:null, indexed_at:"2026-10-18T19:00:00+00:00", record:{images:[{alt:"a"}]}}` with tracker row `{uri:"T", name:"Run", kind:"number", scale:0, unit:null, record:{scale:1, unit:"km", color:"moss", goal:{type:"reach"}}}`, no profile, no level, likes `[{subject:U, did:V}, {subject:U, did:BLOCKED}]`, comments `[{subject:U, did:"did:plc:s"}]`, exclusion `{BLOCKED}` →
  `actorHandle "m.test"`, `actorName "m.test"`, `actorAvatar ""`, `actorXp nil`, `actorFlair ""`, `actorSupporter false`, `substrate "number"`, `inputMethod nil`, `name "Run"`, `color "moss"`, `unit "km"`, `scale 1`, `goal {type:"reach"}`, `date "2026-10-18"`, `value 5`, `createdAt "2026-10-18T19:00:00+00:00"`, `images [{alt:"a"}]`, `likeCount 1`, `likedByMe true`, `commentCount 1`, `engagement nil`, `fields nil`.
- A tracker row missing → `name "a tracker"`, `substrate` from the entry or `"number"`.
- `loadEngagement` drops an excluded liker and commenter; `comments[i].createdAt` falls back to `indexed_at`.

### 5.11 `ChallengeService`

- `countChallengePeople`: `Content-Range */214` → `{214, true, false}`; a count of `2.7` (decoded) → `2`; `-3` → `0`; an error → `{nil, false, true}`; a space URI or `nil` → `{nil, false, false}`, no request.
- `loadOpenChallenges(exclude: [u4], blocked: [dB], viewerDid: "did:plc:v")` over upcoming rows
  `u1 {substrate:"game"}` (dropped), `u2 {substrate:"number", allowlist:["did:plc:v"]}` (kept), `u3 by dB` (dropped), `u4` (dropped), `u5 {substrate:"time", allowlist:[]}` (kept), `u6 {substrate:"list", allowlist:["did:plc:z"]}` (dropped)
  → `[u2, u5]`, then the running query fills to 6; a row with `record: null` is dropped as `u1` is (it names no substrate); `joined` from one count each (an error → 0).
- `firstFollowedIn(u, ["x", "did:plc:a", "did:plc:a"])` → `did=in.(did:plc:a)`; no rows → `nil`.
- `loadChallengeStandings` rows decode `total` from an integer or a decimal number; `rank_by` passes through.

### 5.12 Leveling, referrals, supporters, reports

From `scripts/check-referrals.mjs`, `scripts/check-moderation.mjs`, `scripts/check-social-models.mjs`:

- `toLevel({did:"d", handle:null, xp:"120", equipped_badge:null})` → `{d, nil, 120, ""}`; `xp: "abc"` → `0`; the leaderboard drops `xp == 0` rows.
- `loadLevel(A, onError:)`: a 500 answer → `nil`, `onError` once; `[]` (no row) → `nil`, no `onError`. `loadLeaderboard(onError:)`: a 500 answer → `[]`, `onError` once (query `select=did%2Chandle%2Cxp%2Cequipped_badge&order=xp.desc&limit=50`).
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

With `FRONTEND_URL=https://app.example`, `NATIVE_REDIRECT_URIS=tracker://oauth/callback`:
- `isAllowedNativeRedirect("tracker://oauth/callback")` true; `"tracker://oauth/callback?x=1"`, `"tracker://oauth/callback?signin=n1"` (no nonce can ride it), `"tracker://oauth/callback#f"`, `"tracker://evil/callback"`, `"tracker://oauth/other"`, `"other://oauth/callback"`, `"https://app.example/"` false.
- Exact spelling (added at build): `"TRACKER://oauth/callback"`, `"tracker://oauth/callback?"`, `"tracker://oauth/callback#"`, `"tracker://@oauth/callback"`, `"tracker://oauth/callback/../callback"`, `" tracker://oauth/callback"`, `"tracker://oa\nuth/callback"` false (the URL parser reads each as the allowed address).
- `isAllowedFrontend("tracker://oauth/callback")` false; with `FRONTEND_URL=tracker://x` still false (opaque-origin guard); `isAllowedRedirect("https://app.example/s?x")` true; `isAllowedRedirect("https://app.example/profile/x?tab=1&signin=0123")` true (the web's nonce on its redirect).
- Only a web page is the frontend (added at build): `isAllowedFrontend("blob:https://app.example/x")`, `"blob:https://app.example"`, `"BLOB:https://app.example/x"` false, and `isAllowedRedirect` of each false (`new URL("blob:https://app.example/x").origin` is `"https://app.example"`); with `FRONTEND_URL=http://localhost:5173`, `"http://localhost:5173/profile/x?signin=n1"` true and `"blob:http://localhost:5173/x"` false.
- login: `redirect_uri=tracker://oauth/callback` → not 400; `redirect_uri=evil://x` → 400; `redirect_uri=blob:https://app.example/x` → 400.
- login, what reaches the host (added at build): `redirect_uri=tracker://oauth/callback` → the authorization request carries `prompt=consent`; with `&prompt=none&login_hint=someone.else&display=popup&nonce=n&max_age=0&ui_locales=xx&id_token_hint=hint&state=theirs&scope=atproto&foo=bar` added → still `prompt=consent`, `login_hint` the handle, the configured scope, and none of the others (its params are exactly `client_id, code_challenge, code_challenge_method, login_hint, prompt, redirect_uri, response_mode, response_type, scope, state`); the same through `redirect_url` and without the JSON header. A web redirect, or none: no `prompt` is added, and `prompt=login&display=popup&foo=bar` are passed on as before.
- callback success with appState `{redirect_uri:"tracker://oauth/callback"}` → `307 Location: tracker://oauth/callback?session=<64 hex>&did=did%3Aplc%3Aalice` (the DID form-encoded by `searchParams.set`); with a web appState `{redirect_uri:"https://app.example/profile/x?signin=n1"}` → `https://app.example/profile/x?signin=n1&session=<64 hex>&did=did%3Aplc%3Aalice` (the nonce kept).
- callback `?error=access_denied&error_description=Denied&state=<key>` whose stored appState names the native redirect → `307 Location: tracker://oauth/callback?error=Denied` (`withError`), answered without the 8 s replay wait; no `error_description` → `tracker://oauth/callback?error=access_denied`; the same with a web appState → `https://app.example/?error=Denied` (`withError(FRONTEND_URL, …)`, as HEAD answers today); an unknown state → `https://app.example/?error=This+sign-in+link+has+expired+or+was+already+used.+Please+sign+in+again.` (form encoding, `+` for spaces; HEAD gives the same today).
- replay of the same callback (same UA) within 5 min → the same native Location.
- Unchanged HEAD behaviour the new script should pin first (computed against `backend/api/oauth/callback.js` at `71efad6` with `oauth-client`/`oauth-storage` stubbed): `?error=access_denied&error_description=User%20denied%20it` → `https://app.example/?error=User+denied+it`; a thrown `Authentication failed: boom, a, b` with nothing to replay → `https://app.example/?error=Authentication+failed%3A+boom%2C+a%2C+b`; a native appState today → `https://app.example/?session=…&did=…` (refused by `isAllowedFrontend`, so the token goes to the web root: the reason for this change).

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
  (`…/friends/groups?group=at%3A%2F%2Fdid%3Aplc%3Aa%2Fspace%2Fto.atpota.tracker.group%2F3kg`)
  is returned unchanged.
- `completeSignIn(tracker://oauth/callback?session=abc&did=did%3Aplc%3Ax)` reads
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

---

## 6. Open questions (for the owner)

1. **Native callback**: scheme `tracker://oauth/callback` (matches specs 11/13) or a reverse-DNS scheme / universal link; and whether to add the one-time code exchange (§2.5) instead of `?session=` in the redirect. The web's `?signin=` nonce (P6.19) does not change this: the port's equivalent is structural (no URL type, every other received URL stripped, §2.5), and the exchange is still the only answer to the token in a redirect log. Found in S0.5's review and still open: a custom scheme is not delivered only to the app, and the backend starts a native sign-in for any caller, so another app on the device can receive the session once the person agrees at their host (§2.5 "Who can receive a native redirect"). A claimed https callback or App Attest closes that; the exchange does not. Decide before `NATIVE_REDIRECT_URIS` is set on a deployed backend.
2. **Sign-out scope**: `/oauth/logout` deletes every frontend session of the DID, so signing out on the iPhone signs the web app out too (and vice versa). Keep, or add a "this device only" logout?
3. **30-day fixed session**: the BFF token never renews; users re-sign-in monthly on every device. Add sliding expiry or a renew endpoint?
4. **Reminders**: confirm local notifications replace web push on iOS (no APNs in the backend; D-1 then holds without exception) and the native copy (spec 11 §7.4).
5. **Supporters on iOS**: hide Stripe (App Store 3.1.1) and show status read-only, link out where allowed, or move to StoreKit 2 (App Store Server Notifications into `trackerapp_supporters`)? Stripe's success/cancel URLs point at the web app's `/settings`.
6. **Web origin on iOS**: invite links, `/s` share URLs and OG image URLs need the web app's public origin (`VITE_APP_URL`); confirm the production URL and whether those links should open the iOS app as universal links.
7. **AppView/PLC overrides**: expose the custom AppView and PLC directory settings in iOS Settings (the web reads them from localStorage only)?
8. **`or` filter quoting**: block exclusion embeds the viewer DID unquoted in `or=(did.eq.<did>,…)`; a `did:web` with dots may parse differently in PostgREST. Keep parity or quote?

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
- **§2.4.11**: `client_name: 'tracker'` and the HEAD comment tying it to D-14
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

## Build corrections

- 2026-11-22, §2.4, §2.4.1, §2.4.2, §2.5, §5.15: every `302` is now `307`. The handlers call `res.redirect(url)`, and Vercel's Node helper answers 307 for a single argument (`@vercel/node` 3.2.29, `redirect()`); nothing in the backend sends 302 (the Stripe endpoints name 303).
- 2026-11-22, §2.5 `isAllowedNativeRedirect`, §5.15: added `if (u.href !== url || /[?#]/.test(url)) return false;` and its vectors. Run in node 22, the function as first written allowed spellings the URL parser reads as the allowed address (an upper-case scheme, dot segments, an empty `@`, a leading space, a tab or newline inside, a trailing NUL, a bare `?` or `#`), which its own comment ("exact URLs") rules out. Every §5.15 row holds either way.
- 2026-11-22, §2.5 `callback.js` item 2: a failure after `handleCallback` returned also goes to the native redirect (from the returned `state`), so a native sign-in whose session token could not be written closes the sheet too. The first wording covered only errors the library throws.
- 2026-11-22, §2.5: checked against the installed `@atproto/oauth-client` 0.6.1 (`backend/node_modules`, `oauth-client.js#callback`): with a known state and an `error` param it reads and deletes the state row, then throws `OAuthCallbackError` with `state = appState` and `message = error_description || 'OAuth callback error'`; an unknown or missing state throws one without `state`. As §2.5 says; the "Not verified" note above no longer applies. `backend/scripts/check-native-auth.mjs` pins it.
- 2026-11-22, §2.4.2, §2.5 `callback.js` item 2: the old error branch's `JSON.parse(params.get('state'))` was not dead. Run against the callback at `3620d63`, a hand-made `?error=access_denied&error_description=Denied&state={"redirect_uri":"https://app.example/deep/page?tab=1","timestamp":1}` answered `https://app.example/deep/page?tab=1&error=Denied`; with S0.5 it answers `https://app.example/?error=Denied`. No authorization server sends JSON as `state` (it is the library's key) and the web client never builds that URL, so the web's real trip is unchanged; `check-native-auth.mjs` pins the new answer. One more web difference from `3620d63`: a refusal with a known state now spends its state row (the library reads it to find where the sign-in started).
- 2026-11-22, §2.4.1, §2.4.2, §2.4.11, §2.5: the three §2.4 paragraphs said in the present tense what the handlers did before S0.5 (`isAllowedFrontend` at login and in the callback, the state-param parse, every error to `frontendUrl`, a custom-scheme FRONTEND_URL matching every custom scheme). They now describe the backend as built, and §2.5 opens by saying it is the change as specified.
- 2026-11-22, §2.4.11, §2.5 `isAllowedFrontend`, §5.15: added `if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') return false;` and its vectors. `new URL('blob:https://app.example/x').origin` is `https://app.example`, so the origin comparison let a `blob:` URL over the frontend through, at `3620d63` as well: login answered 200 and the callback put a session in a `Location` on `blob:`. Login now answers 400 to it, the one web answer this changes (no web client sends it).
- 2026-11-22, §2.4.1, §2.5 `login.js`, §5.15: a native sign-in passes none of the caller's other query params to the authorization request and sends `prompt: 'consent'`. Found in review: the caller's `prompt=none` reached the host on a native redirect as on a web one, and the native redirect hands its session to whatever receives the address.
- 2026-11-22, §2.5, §6 question 1: "With `ASWebAuthenticationSession` the callback URL is handed to the app only" is true of a sign-in the app started, not of the address. Added "Who can receive a native redirect": the backend starts a native sign-in for any caller and iOS keeps a custom scheme for no one, so another app can receive the session; the `code` exchange does not close it. Open, the owner's to decide (00 I-10); `backend/env.example` now carries `NATIVE_REDIRECT_URIS` commented out.
- 2026-11-22, the source table, §1.22, §2.4.10, §2.6, §2.8.14, §2.11: brought up to the backend as S0.7 built it (24 §11.3 asked for these edits and they had not been made, so 03 contradicted the backend). §1.22 gains the three `/api/appstore/*` rows; §2.4.10's status carries `appStoreConfigured` and `sources`, and the App Store endpoints' answers are listed with a pointer to 24 §5.7; §2.6's `trackerapp_supporters` row is the view of sql/025 (`did`, `status`, current supporters only; the `stripe_customer` warning went with the column); §2.11 opens with a pointer to 24 (C-91, C-93). Found in S0.7's review and fixed in the backend, so written here as built: checkout is bound to the session (it took `user_did` and any `price_id` from the form with no session), the webhook answers 503 without `STRIPE_WEBHOOK_SECRET` (it parsed unsigned bodies) and 500 for a failed lookup, and verify's 422 gains `superseded`. Not changed here: §3.2, §3.8 and §4's Swift (00 §5's rename table and 24 §6.6 already replace them; the Swift item applies them).
- 2026-11-23, §3.8, §3.3, §3.10 (unit 2w): the value types Phase 2's utils take and return are declared ahead of the rest of their files, each in the file 00 §4.1 gives it, because 04, 05 and 06 name them in signatures and nothing of Phase 3 exists yet: `Mention` (`PostService.swift`, as 00 §3.7 has it), `ActorSummary` (`BskyService.swift`), `DiscoveryRow` (`DiscoveryService.swift`), `OpenChallenge` (`ChallengeService.swift`), `Relationship` (`FeedService.swift`), the pure ladder of `ReferralService.swift` (`ReferralTier`, `ReferralReward`, `ReferralPerks`, `ReferralLadder`: 06's `Referrals` imports `REFERRAL_TIERS` and `referralPerks`, and its vectors call `referralTier`), `AppVersion`, and of `Net/XRPCError.swift` `XRPCError`, `HTTPStatusError`, `isRecordNotFound` and `isTransientStatus` (05 §2.5.8's `remoteReadFailure` reads them). Each file's header says what K3.1 or K3.2 adds. Three have the reading of a row with them, which §2.8 gives and §3.8 did not declare: `ActorSummary.init?(row:)` (§2.8.5, §2.8.6; nil without a `did`), `DiscoveryRow.init(row:)` and `OpenChallenge.init(row:joined:)` (§2.8.8). `ActorSummary` and `DiscoveryRow` are `Codable` through that reading, as the row itself (`save_count`, `created_at`), so a missing `displayName` is "" and not a `keyNotFound`. `ReferralLadder.perks` stops at the largest `Int` where a count is too large to multiply. Not declared: `ConnectionPreview` and `SampleFields`, which name 05's `SyntheticEntry` and `SamplePath` (unit 2e).
- 2026-11-23, §2.8.8, §5.11 (`loadOpenChallenges`, unit 2w): "`value` for a row with `record: null` is `{ name }`" is the mapper's expression, not something the function answers: `open` drops a row whose record names no challenge substrate, and a row with no record names none, so it is never listed (run against `challengeService.js` with a stood-in AppView: `js-value-types.json`'s `dropped`). The vector now says it is dropped.
- 2026-11-23, §3.8 `ConnectionPreview` (unit 2w fixer round 1): the line above left open who declares it. It names 05's `SyntheticEntry`, which is unit 2e's, so 2w could not; 2e declares it as 00 §3.7 has it (`records`, `entries: [SyntheticEntry]`, `capped`, with a public initializer) in `Util/Connections/Connections.swift`, under a `MOVE(K3.2)` marker, because its `summarizePreview` reads it. That is the one declaration: when 2e and 2w are first in one tree it moves as it is to `Services/ConnectionService.swift` (a file that until K3.2 holds only it, with a header like this unit's other service files), and the stand-in and its marker go. 05's `ConnectionForm.previewFacts` (unit 2i) takes it from there, and K3.2 adds `SampleFields` and `ConnectionService` to the file without declaring the preview again. No Phase 2 util names `SampleFields`.
- 2026-11-23, §3.8 `ConnectionPreview`, `SampleFields` (unit 2e fixer round 1): done as the line above says, once 2w was beside 2e: `ConnectionPreview` moved as it was to `Services/ConnectionService.swift`, whose header says it holds only value types until K3.2. `SampleFields` is declared there too, as 00 §3.7 has it (`sample: OrderedJSON?`, `fields: [SamplePath]`, `count: Int?`, `Hashable`), with an initializer whose defaults are the JS's answer for no collection and for a failed read (`{ sample: null, fields: [] }`, no `count`); the line above left it to K3.2, which now adds only `ConnectionService`. `ConnectionServiceTests` has the two values' cases and K3.2 adds §5.7's.
- 2026-11-23, §3.4 `CallbackQuery.read(url:)` and `stripped` (unit 3a): the query is cut out of the URL's own text (`absoluteString`, from the first "?" to the first "#") and handed to `read` with its "?", not taken from `URLComponents(url:resolvingAgainstBaseURL: false)?.percentEncodedQuery`. Three reasons, each run. The JS is handed `location.search`, which has its "?" in front, and strips that one: an address whose query starts with a "?" of its own (`/x??did&a=1&did=null`) reads `did: 'null'` in the JS, and read `''` through the query without its "?" (found by a comparison of 9,000 addresses against `oauth-client-backend.js`; `js-callback-query.json` now holds such rows). With `resolvingAgainstBaseURL: false` a URL made relative to a base came back from `stripped` without the base (`x?session=T&tab=1` on `https://app.example/base/` gave `x?tab=1`). And the text keeps every byte outside the query, where a round trip through `URLComponents` is one more thing that can differ between Linux and Apple. `read(_:)`'s comment says what it is handed. An address that was only the four (`?session=T`) comes back as `?`.
- 2026-11-23, §3.2 (unit 3a): `AppConfig` as built, which is 00 §4.1's and C-15's: no `patreonURL` and no `TrackerPatreonURL` (C-93), the callback defaults to `to.atpota.tracker://oauth/callback`, `Hashable`, and `callbackScheme` is "" for a callback with no scheme where the spec force-unwrapped. Added `backendBase` and `backendEndpoint(_:query:)`: "(trailing "/" stripped)" was a comment on a stored URL with nothing that did it, and the JS does it in four modules (`oauth-client-backend.js`, `reportService.js`, `supporterService.js`, `pushService.js`), so the port has one place. `termsURL` and `privacyPolicyURL` (24 §6.6) are K3.8's.
- 2026-11-23, §3.3 (unit 3a): `HTTPRequest` and `HTTPResponse` are `Hashable` (the tests compare whole requests); `HTTPResponse` lowercases its header names itself (A to Z only), whoever builds it, and gains `ok` (`res.ok`); `URLSessionTransport` takes a configuration, by default one that keeps no cache and no cookies. `timeout` is a limit on the whole request, as the web's `AbortController` timer is: `URLRequest.timeoutInterval` counts idle time only (and nothing at all for a custom `URLProtocol` on Linux: run), so the transport also races the request against a clock and throws `URLError(.timedOut)`. Not testable on Linux and so not tested: `followRedirects: false` (swift-corelibs-foundation stops with a fatal error when a `URLProtocol` reports a redirect, and no test may use a real host).
- 2026-11-23, §3.4, §3.8 (unit 3a): the BFF models are `Hashable`, and each is read from the reply's `JSONValue` the way the JS reads it, with its `Decodable` going through the same reading. A synthesized `Decodable` fails as a whole on one odd key: `capabilities: {}` (no `spaces`) or a `handle` that is not text would have made a good session answer unreadable, which the client reads as signed out. `SessionResponse.authenticated` and `oauthSessionMissing` are true when truthy and false only for the boolean false (`data.authenticated`, `data?.authenticated === false`); `BFFCapabilities.spaces` is true only for the boolean true (`capabilities.spaces !== true`); a `user` without a non-empty `did` is read as no user (the JS would go on with `undefined` for a DID; the backend always sends it). Added: `SignInReason(code:)` and `.code` (`SIGN_IN_CODES`), `BFFSessionInfo.init` with `sub` defaulting to the DID, `InitializeResult.signedOut`. `SpaceReadRecord` and `SpaceReadResult` are declared in `BFFModels.swift` as §3.1 says, read as the JS reads the answer (`records || []`, `members || []`, `!!partial`); `SpaceService` uses them.
- 2026-11-23, §2.2 "Token storage" (unit 3a): "the pointer and profile cache in `KeyValueStore`" contradicted §3.4, whose `SessionTokenStore` writes the pointer with a token and reads it back (`activeDid()`), and §5.2's rows 2 and 7, which read it there. The pointer is the token store's (the Keychain, in the app); only the profile cache is in `KeyValueStore`.
- 2026-11-23, §2.2, §3.4 (unit 3a; a deliberate difference from the web, added): an answer changes the session's state only while the client still holds the token its request carried. The web's client lives for one page, and its one way to take a token is a page load; `BFFClient` lives through a sign-out and the next sign-in (`completeSignIn` adopts a token mid-life). Run against the port before the rule: an old token's `/oauth/session` 401 arriving after a completed sign-in set `needsSignIn` on the new session, and a `revalidate()` that outlived `signOut()` set it on a signed-out client (the web's own client does the second too). §2.2 has the rule; `BFFClientTests` holds the four cases. Nothing sequential differs: `js-bff-client.json` (594 steps of the web's client) is matched step by step.
- 2026-11-23, §2.5 item 3, §3.4 (unit 3a; added): `completeSignIn(callbackURL:)` reads the trip only off the configured callback address (everything before the query equal to `config.oauthCallbackURL`, ASCII letters without case). The structural rule stays (only the sheet's completion calls it); this makes the function itself refuse a universal link or another scheme carrying `?session=&did=`, the way the web refuses a return without its nonce, and is the client's half of §5.16's design check. It reads no `error` off such an address either. Item 3 said "steps 2–9"; step 1 (no backend) applies first, as in the JS.
- 2026-11-23, §3.4 (unit 3a): the actor's block gains `config` (`AuthSession` has no other way to the callback scheme), `proxyCallData` (00 C-33, which 00 §3.6 added and this block lacked) and the words `resolveAuthURL` throws with when the answer has none (`Sign-in could not be started (<status>)`; no JS has this call). The notes name `FormURLEncoding.query(items:)` and `AppConfig.backendEndpoint` where they named the removed `JSEncoding`, and say what the spec left open: every thrown error is an `XRPCError` (a request with no answer has no status), the stream has one reader and ends with the client, `revalidate()`'s request is made at the call, and replies are parsed off the actor.
- 2026-11-23, §3.1, §3.5 (unit 3a): `RepoAgent` has four primitives (`queryOrdered`, 00 §3.6). `AtprotoOutputs.swift` holds what §3.5 declares (§3.1 listed `DescribeRepoOutput`, `ListSpacesOutput` and `ListMembersOutput`, which §3.5's calls do not return: they answer `[String]?` and two tuples) and `SpaceMember`. The outputs are `Hashable`, have public initializers, and are read key by key as the services read `res?.data` (a synthesized decode would fail a whole page on one odd row): text keys the JS reads with `||` are nil when empty, and a listed row with no `uri`, a space row with no `rkey` and a member with no `did` are left out (the JS would throw on the first and write "undefined" into an address for the second). `describeRepo` answers nil only when the reply lists no `collections` at all. `listSpaces` sends `type` only when it is not empty (`...(type ? { type } : {})`).
- 2026-11-23, §2.2 (the iOS-only paragraph and `signOut()`), §3.4, §5.2 rows 20 and 22 (unit 3a fixer round 1): `completeSignIn(callbackURL:)` starts from what a new `BackendOAuthClient` holds before it reads the trip, and `signOut()` clears `authError` too. On the web a sign-in comes back to a page load and a sign-out reloads to `/` (`useAuth.js`), so neither keeps anything of the session before; the port kept `needsSignIn`, `signInReason`, `offline`, the capabilities and `authError`, so a session that ended and was signed in again with a check that got no answer (offline, the 8 s limit, a 503) still asked for a sign-in on the new token. `bff.mjs` now runs a `callback` step, and the steps after a `signOut`, on a new client over the same storage (it had run both on one, which pinned the carry-over), with five listed scenarios for it; a run of 2,522 scenarios (11,184 steps, 815 returns, 836 sign-outs; seed 4242, 40 times the draws) agrees step by step.
- 2026-11-23, §2.2 `signOut()`, §3.4, §5.2 row 23 (unit 3a fixer round 1): `signOut()` forgets the session and yields before it sends the logout, where the web sends first. Run against the port: a sign-in that ended while the logout request was out was wiped when the request came back (the token in memory, the active pointer, now the new account's, and a signed-out yield), and the next launch was signed out too. The logout carries the token the client held when it was called.
- 2026-11-23, §2.2, §3.4 single-flight (unit 3a fixer round 1): a `revalidate()` check in flight is shared only by calls about the token it was sent with, and an ending check clears its place only if it still holds it. A new token's call had been handed the old token's check, which answers what the client stands at and never asks about the new token; and once `completeSignIn` starts afresh, an old check ending would have cleared the new one's place.
- 2026-11-23, §3.4, §5.2 row 24 (unit 3a fixer round 1): a request with no answer is worded `"The request timed out"` (`URLError(.timedOut)`) or `"fetch failed"` (anything else), where §3.4 said "the transport error's words". `localizedDescription` differs between Linux (`The operation could not be completed. (NSURLErrorDomain error -1001.)`, which `AuthWords.signInErrorWords` reads as the generic sentence) and Apple's English (`The request timed out.`, read as the host not answering), and follows the device's language. Both fixed words read as the host not answering (11 §11.1); "fetch failed" is Node's, which `js-bff-client.json` now records for each such row and the differential compares.
- 2026-11-23, §3.5 `FakeRepoAgent` (unit 3a fixer round 1): its repo listings go on with the rkeys below the cursor, by their bytes (the reference PDS's `rkey < cursor`, `scripts/preview/socialNet.mjs#listRecords`), where it looked for the record the cursor named and listed nothing when that record had gone, as a drain beside a load can make it. The spaces and the members are listed in the order they were made and keep the exact match.
- 2026-11-23, §3.7 (unit 3c): `xrpcURL` and `plcURL` answer `URL?`: nil unless the text is an http or https address with a host (`HostSettings.address`). The JS builds the text whatever the override holds and its `fetch` then throws a TypeError (an override of only "/"s reads as "", so the text has no host; a browser reads that against the page, which the app has none of), so `-> URL` could only be had by a force unwrap of the person's data; each reader throws `URLError(.badURL)` for a nil, which reads as no answer. `HTTPStatusError` is not declared here (00 §3.5 puts it in `Net/XRPCError.swift`, where unit 2w wrote it), and `appViewProxyHeader` is `AppViewProxy.header`, the one literal (`Net/BFF/RepoAgent.swift`). `PublicAppView` keeps `hosts` public, gives `get` a default of no parameters, reads the body only for a 2xx status (`json` nil otherwise; every caller reads `res.ok` first) and throws `JSONSyntaxError` for a 2xx body that is not JSON (`res.json()`'s SyntaxError, which the callers hand to `onError`); `profilesQuery(actors:)` is added, the one chunk's query bskyService.js#getProfiles builds, so §5.1's row has a function. `DidResolution` and `PdsRecord` are `Hashable` with public initializers.
- 2026-11-23, §2.7, §2.8.16, §3.7 (unit 3c): what `IdentityResolver` throws where the JS throws something other than its own `Error`s, so `remoteReadFailure` (05 §2.5.8) reads the same: the transport's own error for a request with no answer and `URLError(.badURL)` for an address that is no URL (both the JS `fetch`'s TypeError), `JSONSyntaxError` for a 2xx body that is not JSON (its SyntaxError), and `URLError(.badServerResponse)` where the JS throws a TypeError reading the answer (a resolveHandle answer of `null`; `resolvePdsEndpoint` for a handle that resolved to no DID, `undefined.startsWith`). The JS's own `Error`s are `HTTPStatusError` with its message, and the status where there is one (C-107), none for "Unsupported DID method" and "No PDS endpoint found". Where the JS hands on a value of another type the port reads none: a `handle` or `did` that is not text is nil, a PDS endpoint that is not text is no PDS, a record's `uri` that is not text gets the fallback address, a `cid` that is not text is nil, a `value` that is not an object is `[:]`, and a fetched document or page that is not a JSON object is `[:]`. `extractPdsEndpoint` answers nil where the JS throws a TypeError reading the document (a `service` that is not a list, a `null` in it before the entry). The handle cache is keyed by the DID's UTF-8 bytes (JS's `Map` tells apart what Swift's `==` calls one). `js-identity.json` (`identity.mjs`) runs the three web modules over a fake `localStorage` and `fetch`; a run of 3,644 scenarios (9,898 calls, 4,200 of them throwing; seed 1000, 40 times the draws) agrees call by call.
- 2026-11-23, §2.6, §3.6 (unit 3c): `PostgRESTError` is not declared beside `AppViewClient` (00 §3.5 puts it in `Net/XRPCError.swift`, where unit 3a wrote it). `PostgRESTQuery` and `QueryParam` (now public) are `Hashable` and compared by code units, where a synthesized `==` would call a query naming "é" and one naming "e" + U+0301 one request; the query shows `params`, `count`, `head` and `isMaybeSingle` read-only, and `PostgRESTResponse` is `Hashable` with a public initializer. `AppViewClient.init?` is also nil for an address supabase-js refuses (not http or https), where `createClient` throws as the web app loads; a cancelled task is the web's aborted request (never retried, nothing more sent; the web passes no AbortSignal); a wait past `setTimeout`'s 2^31 - 1 ms (a Retry-After of 25 days or more) is not waited, as the web's timer runs at once. §2.6 gains two readings the section left open, each run against postgrest-js 2.108.2: the count is `parseInt` with no radix (`*/0x1F` counts 31, `0-24/*` is NaN, read as nil), and an error body that is JSON JS reads as false (`null`, `false`, `0`, `""`) is no error, while other JSON that is not an object is read as `{ code: '', message: <body> }`. Not in §2.6, said in the code: a second `select` (the web's transform builder, which adds `Prefer: return=representation`) sets `select=` in place and keeps an earlier count or HEAD; a request with no answer is worded "TypeError: fetch failed" (Node's words, as the BFF client has them) or, aborted, "AbortError: This operation was aborted" with postgrest-js's hint, and its `details` is the error itself where the JS has a stack. `js-postgrest.json` (`postgrest.mjs`) runs the installed supabase-js over a fake fetch; a run of 6,449 queries and 6,475 reads (10,592 requests, 2,618 reads retried; seed 1000, 40 times the draws) agrees with it request by request.
- 2026-11-24, §2.7, §2.8.16, §3.7 (unit 3c fixer round 1): `resolvePdsEndpoint` throws `URLError(.badServerResponse)` where the JS throws a TypeError reading the DID document (`didDoc?.service?.find is not a function` for a `service` that is there and is not a list: text, an object, a number, a boolean; `Cannot read properties of null (reading 'id')` for a `null` entry reached before the PDS's), so `remoteReadFailure` reads it as failed, as the web does. The 3c line above had such a document name no PDS, which threw "No PDS endpoint found" and read as missing. `extractPdsEndpoint` still answers nil for it. `js-identity.json` now lists and draws these documents (`identity.mjs`); a run of 3,646 scenarios (9,897 calls, 4,318 throwing, 449 of them on such a document; seed 1000, 40 times the draws) agrees call by call.
- 2026-11-24, §3.7 (unit 3c fixer round 1): `fetchFromPlcDirectory` answers `JSONValue`, what the directory sent (`res.json()`), where it answered a `JSONObject` with `[:]` for anything else: the sub-paths it takes a `subPath` for, `/log` and `/log/audit`, answer lists, which came back empty. `fetchDidDocument` reads its answer as an object. `IdentityTests` compares a `plc` step's answer as it came; it had flattened the JS's to an object too, which hid this.
- 2026-11-24, §2.6, §2.7 (unit 3c fixer round 1; a deliberate difference from the web, added): a body nested deeper than `TrackerJSON.maxDepth` (64, 00 §3.1, which `JSON.parse` does not have). `AppViewClient` read every such body as not JSON, so one row whose `record` (another person's record as the consumer stored it) nested 63 deep made a whole page unreadable (the feed, Discover) where supabase-js 2.108.2 reads every row (run over a fake fetch at depths 63 to 66). Now a list is read row by row (`AppViewClient.rowsWithinDepth`, its own stack): each row that would take the list past the limit is left out unread beyond its brackets and strings, and the rest are read; a 404 list is still `data: []`; `maybeSingle` counts the rows left out (two or more is PGRST116, as on the web; one reads as not JSON, where the web hands on the row); an object past the limit (a 2xx one, or an error's, whose `code` the web reads) reads as not JSON. On the public hosts (§2.7) such a body is a `JSONSyntaxError`, read as failed: a record or a page of the owner's own repo. `AppViewClientTests` holds the cases; a probe of 3,000 random pages (1,369 past the limit, 1,762 rows left out) kept exactly the rows within it.
- 2026-11-24, §3.4 (unit 3b, a coordinator ruling): `AuthSession.logout(discardClock:now:)` is handed the time for the 60 s window (`now`, whole milliseconds as `Date.now()`; TrackerKit reads no clock, 00 C-31) and pushes no toast, since `ToastCenter` is the store's: a refused sign-out answers `SignOutResult(ok: false, reason: "clock")` and the caller pushes the toast, whose words and time `SignOutResult.clockWarning` and `clockWarningTTL` (6000 ms) carry. `SignOutResult` is `Hashable` (a superset of `Equatable`). `init(client:web:kv:coordinator:)` is unchanged.
- 2026-11-24, §3.4 (unit 3b, what the block left open, where the web loads a page and the app does not): `login(handle:)` first waits for `start()` (a handler of useAuth runs after ensureInit), clears `authError` as each attempt starts (each comes back to a new page on the web), and never throws: a failure before the callback sets `authError` to the `XRPCError`'s message, `WebAuthError.failed`'s words, `access_denied` for `.cancelled`, or `error` for anything else or no words (SignIn.jsx's `err?.message || 'error'`). Its callback is shown as a launch is (`completeSignIn` and the client's `authError`, `offline`, `needsSignIn` and `signInReason`, read in the same turn of the actor) and calls no `spacesNeedRefresh` (the fixer line below adds `signedInAgain`). `logout` settles the clock, then `client.signOut()`, then removes the hint and clears the state, `authError` included (the page the web reloads to has none), then `resetAfterSignOut()` (the fixer line below); a status the client yields while a sign-out runs is read and not mirrored, so a sign-out offline is no return online. `revalidate()` answers nothing: what it finds comes through `statusUpdates`. `connectivityRestored()` and `didBecomeActive()` start a check, not awaited, only while signed in and offline.
- 2026-11-24, §3.4 `SignOutCoordinator`, `login`, `logout` (unit 3b fixer round 1): the web's sign-in comes back to a new page, which boots the account afresh; the app's boot runs once per account. Added `signedInAgain()`, which `login(handle:)` calls when its callback leaves the same account signed in as before it (compared by code units): the new page's initTrackers resyncs (the writes an ended session held drain) and its initSpaces probes again through the new grant, where the probe on the dead grant (a 401, no evidence) had left spaces not yet known to work `unsupported`; `StoreSignOut` runs `store.refresh()` and `spaces.refresh()` (02 §3.9). Another account, or one signed in from signed out, is the boot's. Each attempt that leaves for the backend also forgets a sign-out refused for the clock (`_clockWarnedAt` is the page's; a build with no backend throws before it leaves and keeps it): a refused sign-out, a sign-in, then one within 60 s was taken as the confirmation and lost the clock with no second warning (44 of 4,137 scenarios on seed 1000, 41 on seed 2000 in a review's comparison against useAuth.js; none after). `logout` removes the hint and clears the state right after `client.signOut()`, then calls `resetAfterSignOut()`, whose store and spaces resets run before its first suspension: the web resets, clears and only then awaits `settleDeviceSignOut()`, where the port cleared after the whole awaited clean-up, so the gate drew the boot screen over reset stores and a kill then kept `tracker-had-session`. `AuthSessionTests` holds the cases.
- 2026-11-24, §3.8 `TrackerService`, `ProjectWriteChain` (unit 3d): the block shows what was built, with 00 §5's renames applied (`TrackerCollection` where it took a `String` collection, `patch: RecordPatch` for an update, `Int`, `TrackerVisibility`, `[FieldValue]` and `[EntryImage]`, the `(inout TrackerValue) -> Void` mutator of C-29); 03's `TrackerCollections`, `todayLocalDate`, `TrackerSort` and free `stripLinkedDone` / `projectPercent` are gone from it (00 §4.1, §5: `Model/Collections.swift`, `cal.dayKey`, `Model/RecordOrder.swift`, `RecordBuilders`). Added: the six named singleton loaders, which trackerService.js exports (`loadPreferences` … `loadProfile`); `bskyProfileCollection`; `createTracker`'s `fields = [:]` (the JS default); an internal init that takes the chain; and the chain's `joined` signal, told when a run has joined and before it waits, by which `TrackerServiceTests` queue a run behind a held one without a clock.
- 2026-11-24, §2.8.1 (unit 3d): what the port does where the JS meets an answer it was not built for. `updateTracker` and `mutateProject` throw `URLError(.badServerResponse)` and write nothing for a getRecord answer with no `data` at all (the JS throws a TypeError reading `existing.data.value`; read as `{}`, the put would carry none of the stored record's keys), and `toggleMilestone` throws the same, writing nothing, for a stored `milestones` that is not a list and not falsy (`.map is not a function`). A singleton's `uri` is the built address where the answer had none (the JS leaves it undefined; `RepoRecord.uri` is always set, 00 §3.3). `loadEntriesByTracker` files an entry whose `tracker` is not text under `String(tracker)`, as a JS object key is. A space project's `uri` is the plain join where `buildSpaceRecordUri` answers null (a part empty). `mutateProject`'s space branch is built over `RepoAgent`'s `com.atproto.space.getRecord` and `putRecord`, as the JS calls `agent.com.atproto.space` (no spaceService.js). `js-services-repo.json` (`services-repo.mjs`) runs trackerService.js over a scripted agent; a run of 2,042 list loads, 722 six-substrate reads, 139 singleton reads, 39 writes and 1,606 project chains (3,226 runs, 16,426 calls; seed 1000, 40 times the draws) agrees call by call.
- 2026-11-24, §3.5 `FakeRepoAgent` (unit 3d): `failNext` and `fail` take an optional `collection`, so one substrate's read among the six `loadAllTrackers` makes at once can be failed (§5.5's row); without it they match every call of the method, as before.
- 2026-11-24, §3.8 `ConnectionService`, `PostService` (unit 3d): the two blocks show what was built, with 00 §3.7 and §5 applied. `ConnectionService(agent:clock:)` takes the clock, since `previewConnection`'s `deriveEntries` puts each record on a local day (`clock.cal`, read when the read is done); `previewConnection` takes `ConnectionConfig?` (C-7); `SampleFields` is 00 §3.7's (`OrderedJSON?`, 05's `[SamplePath]`, `Hashable`). `PostService.sendComposedPost(did:post:)` takes 00 §3.7's `ComposedPost`, the shape `StoreServices` names (C-6), not six parameters; `createBskyPost` takes 06's `[Facet]?` (written with `Facet.json`) for `[JSONValue]?`. Added: `PostServiceError` (`notSignedIn`, `emptyPost`, whose descriptions are the JS's `'not signed in'` and `'empty post'`), and an internal init that takes the card image's timers.
- 2026-11-24, §2.1.9, §2.8.3, §5.7 (unit 3d): `fetchSampleFields` sorts with `jsLocaleCompare` (00 §3.10, `Util/Core/JSCollation.swift`, which keeps its own weight tables and so one order on every platform), not Foundation's `compare(_:locale:)`. Foundation's gives the same order on Linux for §5.7's seven paths and twelve more probed (`""`, `10`, `2`, `a.b`, `e`, `E`, `é` composed and decomposed, `e_`, `e-`, `text`, `Text`), so the old wording was not wrong, only not the one canonical helper.
- 2026-11-24, §2.8.3 (unit 3d): what the port does where the JS meets a page it was not built for. `listForeignRecords` reads a page raw (`agent.query`, not `ListRecordsOutput`, which leaves out a row with no `uri` and makes every value an object): a value is any JSON, and a row with no `value`, or one that is no object, is a record whose value is `null` (the JS pushes `undefined`; both are counted and `deriveEntries` reads them alike); a `records` that is a string is one such record per code point (`for…of`); a `null` row, or a `records` that is a number, `true` or an object, throws `URLError(.badServerResponse)` (the JS's TypeError), as `TrackerService` does. The cursor is carried while truthy, as its text. `fetchSampleFields` answers `SampleFields()` for those pages (the TypeError is inside its `try`), keeps a path by code unit (a `Map`'s keys: `é` and `e` + U+0301 are two paths) and sorts stably. `previewConnection` reads `connection.collection` as the JS does, any truthy value as its text. `listRepoCollections` goes through `RepoAgent.describeRepo`, so a name that is not text is left out. `js-services-post-connection.json` and `js-services-post.json` (`services-post.mjs`) run connectionService.js and postService.js over a scripted agent and a scripted `fetch`; a run of 2,008 listings, 1,204 previews, 979 samples and 2,417 posts (38 whose image was slower than the wait, 285 with a thumb uploaded) and 17 direct posts, 9,613 calls in all (seed 1000, 40 times the draws), agrees call by call.
- 2026-11-24, §2.8.4 (unit 3d): `!agent` has no counterpart (the agent is not optional), so an empty `did` alone is `'not signed in'`; `sendComposedPost` fetches and uploads the card image before `createBskyPost` refuses, as the JS does. The five seconds are a `StoreTimers` timer made on the main actor (00 §6.4 pitfall 47), not a sleeping task, and the upload that loses the race is not stopped (the JS's is not; it lands with nothing waiting for it). The image is fetched with a plain GET and no headers; its type is read by code unit (`/^image\//`: `IMAGE/PNG` is refused) and an empty one is `image/png` (`|| 'image/png'`). `{ ...embed, external: { ...embed.external, thumb } }` is ported as JS spreads: an `external` that is a list or a string gives its items or its UTF-16 units under their indexes (a unit that is half a pair becomes U+FFFD, which a Swift string must), a number or a boolean gives nothing.
- 2026-11-24, §2.8.1 (unit 3d fixer round 1): `toggleMilestone` also throws `URLError(.badServerResponse)` and writes nothing for stored steps with a `null` among them, wherever it is and whichever id is asked for: the JS's map reads `m.id` of every step (node: "Cannot read properties of null (reading 'id')"), inside `mutateProject` and before the put. 01's `RecordBuilders.toggledMilestones` still passes a null through (the pure mapper, 01's choice); the service refuses before it is called. `mutateProject` itself keeps a null step (`stripLinkedDone`'s `m && m.trackerUri`). `js-services-repo.json` gains the three rows (a null first, a null last with no match and the chain going on, a mutator over a null step), which services-repo.mjs had left out.
- 2026-11-24, §2.8.1, §3.8 (unit 3d fixer round 1): a deliberate difference in `loadEntriesByTracker`. Two `tracker` texts that are canonically equivalent but differ in code units (`Å` as U+00C5, as `A` + U+030A, as U+212B) are separate keys of the JS's object and one key here, the first one listed, holding both trackers' entries sorted together: the answer is a `String`-keyed dictionary (00 §3.1, 01 §3.12), which §3.8 and `StoreTypes`' `entriesByTracker` fix. No valid tracker URI meets it (a DID, an NSID and a record key are ASCII). `loadEntries` still filters by code unit (`JSText.utf8Equal`). `TrackerServiceTests.canonicallyEquivalentTrackersShareOneKey` pins it, built in memory (a JSON fixture cannot hold the keys apart).
- 2026-11-24, §3.8 `ConnectionService` (unit 3d fixer round 1): `previewConnection` runs `deriveEntries` in `@concurrent static func derive(_:_:scale:cal:)`, off the caller's actor, as `sampleFields(of:)` walks a page (00 §6.1): a preview reads up to 40 pages (about 4,000 records, 12 ms to derive in a release build) and the editor asks from the main actor. `clock.cal` is still read once the read is done.
- 2026-11-24, §3.8 `UserLevelCache` (unit 3f): a read that failed is not kept. hooks/useUserLevel.js sets the cache only `if (!failed)`, and 13 §5.2 already says so ("`failed` is never cached"); the old comment said a failed read was cached as known-none. `level(for:loader:)` gains `onError:` (the profile's Try again needs to know the read failed), reading through `LevelingService`'s internal `levelRead(_:)`, which returns the error beside the level (the rule §3.8 gives `blockEdgesRead`); `LevelingService` gains `isConfigured`; the cache has `init()`; an empty DID is never known (`!!did && cache.has(did)`). Keys are the DID's code units.
- 2026-11-24, §3.8 `OrderedProfiles`, `FriendsService` (unit 3f): `OrderedProfiles` keeps its profiles by the DID's code units, as the JS `Map` does, so it has no public `byDid` dictionary (a Swift `String` key merges `é` composed and decomposed); it reads through `subscript(did:)`, `profiles`, `count` and `set(_:for:)`. `loadPublicTrackerNames` answers `[String: [PublicTrackerName]]`, a struct for the `(name:createdAt:)` tuple, which could not be compared or kept. Its `byDid`, and `loadLevels`' answer, stay `String`-keyed (06's `FriendsBluesky` and `UserLevelCache.prime` take them so; DIDs are ASCII).
- 2026-11-24, §2.8.5, §2.8.6, §2.8.10 (unit 3f): where the JS meets an answer it was not built for, the port reads it as the JS's own `catch` does. A TypeError reading an answer (a search's `actors` truthy and no list, or a `null` in it; a leaderboard's rows truthy and no list) is `URLError(.badServerResponse)` to `onError`; a body that is not JSON is `JSONSyntaxError`. A `null` among `getProfiles`' profiles or `loadLevels`' rows ends that read with what came before it kept (the JS's `Map` holds them when the TypeError comes); a `follows` or `profiles` that is text is walked by character with nobody in it; one that is an object, a number or `true` is not iterable (the follow list stops with what came, answered). The follow cursor is sent as `String(cursor)`. What a Swift value cannot hold reads otherwise: an actor or a follow whose `did` is missing, `""` or not text is left out (the search's JS lists it), a profile, tracker row or level row whose `did` is not text is left out of a keyed answer, and a `handle`, `displayName`, `avatar`, `description`, `created_at` or level `handle` that is truthy and not text reads as none. `js-services-social.json` (`services-social.mjs`) runs bskyService.js, friendsService.js and levelingService.js against a scripted `fetch` and a real supabase-js client; a run of 9,136 reads (seed 7, 30 times the draws: 1,523 searches, 1,086 profile lists, 1,513 follow lists, 1,086 tracker-name reads, 1,512 level reads, 1,207 levels reads, 1,209 leaderboards) agrees request by request.
- 2026-11-24, §3.8 `ReportService`, `SupporterService`, §2.8.13 (unit 3f): the block is brought into line with 00. `ReportSubject` and `ReportSubjectType` are gone from it (06's `ReportSubject` and `ReportType` are taken, 00 §5); `reportingEnabled` reads `config.backendBase`, the JS's `!!BACKEND_URL` after `.replace(/\/+$/, '')` (a backend address of only "/"s is none), not `backendURL`. `SupporterService` loses `patreonURL`, `stripeEnabled`, `checkoutURL` and `portalURL` (C-93) and `SupporterInfo` gains 24 §6.6's `sources`, with `init(json:)` and `json`; `SupportInfo` gains `unknown`. One deliberate difference: a report's note cut at 1000 UTF-16 units inside a surrogate pair loses the half left at its end, where the JS sends it alone as `\udXXX`, which Postgres refuses (the web's report then fails to save; a Swift `String` cannot hold the half).
- 2026-11-24, §2.8.9, §2.8.12 to §2.8.14 (unit 3f): what the port does where the JS meets an answer it was not built for. `loadDiscoverTrackers` and `loadTrackerSavers` throw `URLError(.badServerResponse)` for an answer that is truthy and no list (the JS hands it on and Discover's screen fails on it); a Discover row that is no object is an empty `DiscoveryRow`, so the count stays the JS's, and a saver row that is no object is left out. The referral counts read `Number(referrals) || 0` and cut it toward zero; the leaderboard keeps a row on its uncut figure (> 0), and a `null` row or an answer that is no list makes it `[]` (the JS's `map` throws inside its `try`). `submitReport` throws `XRPCError` throughout: no answer is `(nil, nil, "fetch failed")` as the BFF client words it, a 2xx whose body is `null` is `(nil, nil, "Cannot read properties of null (reading 'report')")`, and an `error` that is truthy and not text is its `String(...)`. (A `code` that is not text was its `String(...)` too; the fixer's line below drops it.) `fetchSupportInfo` reads a list body as an answer with no supporter (`typeof [] === 'object'`). `readSupporterSet` keeps only the members that are text. `js-services-social-2.json` (`services-social-2.mjs`) runs the four modules against a scripted `fetch` and a real supabase-js client; a run of 8,433 rows (seed 7, 30 times the draws: 1,208 Discover reads, 487 saver reads, 1,210 counts read both ways, 907 leaderboards, 1,505 invite links, 54 captured refs, 939 reports, 1,211 status reads, 912 supporter sets) agrees request by request.
- 2026-11-24, §3.8 `ReportService`, §5.12 (unit 3f fixer round 1): `submitReport` keeps an error body's `code` only when it is text and not empty; one that is not text is left out (`XRPCError.code` nil). The JS keeps it as it is (`err.code = data.code`) and `utils/moderation.js#reportFailure` compares it with `===`, so a list never matches; its `String()` did (node 22: a 400 with `code: ['not_configured']` reads as `error` on the web and read as `unavailable` here, `['rate_limited']` at 400, 500 or 503 as `rate-limited`). Every other shape (a number, `true`, an object) was already read as the web reads it. `js-services-social-2.json` gains 40 rows of such codes and §5.12's three rows as written (a body with no `success`; `503 {code:"not_configured"}` words "Report failed (503)"), and each thrown row carries `reportFailure`'s word, which the suite checks.
- 2026-11-24, §3.8 `BskyProfile`, `UserLevel`, `OrderedProfiles` (unit 3f fixer round 1): `BskyProfile` and `UserLevel` hand-write `init(from:)` (00 §6.4 pitfall 5): synthesized `Decodable` threw `keyNotFound` for a Bluesky profile with no `avatar` or `description` and for a level with no `equippedBadge`. A profile decodes as `getProfiles` reads one, as `ActorSummary` does (a field that is missing or not text is ""; only a missing or non-text `did` throws); a level reads a missing `handle`, `xp` or `equippedBadge` as nil, 0 and "". `OrderedProfiles` is a `JSStringMap<BskyProfile>` (00 §3.10), so `order` is a get-only `[String]`, and `==` compares the DIDs by code unit, in order, and the profiles; `UserLevelCache` keys a `JSStringMap` too. The referral and level figures read `jsNumberOrZero` (`Util/Core/JSIdioms.swift`), and the services' `jsUniqueTexts` moved to `Util/Core/JSStringMap.swift` (00's Build corrections), where `CheckinText.uniqueStrings` reads through it.
- 2026-11-24, §2.8.2, §5.6 (unit 3e): `loadSpaceBundle`'s `failed` is in the order the reads are listed (the six substrates in `Substrate.order`, then entry, folder, challenge, challengeParticipant), not the order they failed. The JS pushes each NSID as its read rejects, which the network decides: over services-space.mjs's larger run (211 bundles, 30 helpings) 21 named the same collections in another order, where a later page of one read failed after another read's first. The store reads only membership (02 §2.10), and 00 §3.7 already says "in the order read"; §5.6's vector holds either way.
- 2026-11-24, §2.8.2, §3.8 (unit 3e): `loadSpaceLabel`'s winner is the JS's (the first folder, else challenge, whose `value.name` is truthy), and a winning name that is not text (`5`, `[]`, `{}`, which this app never writes) is `nil`, as `SpaceStore` reads a cached label that is no text. `loadSpaceChallengeField` takes `substrate: String?` (a challenge record may have none) and looks it up as `TRACKER_COLLECTIONS[substrate]` does, by the registry's keys (`dashboardWidget`, `entry` included; not by NSID suffix). `loadSpaceTrackers` asks `onError` once per failed substrate in `Substrate.order` after every read is back (the JS asks as each fails; the answer is placed by substrate either way).
- 2026-11-24, §3.8 (unit 3e): the SpaceService block as built. `SpaceSupportCache` gets `key` and `noTTL` and a second `init(kv:clock:)` (its `now` is the clock's, C-31); `SpaceProbe` and `SpaceProbeReason` are `Hashable` with a public init, and a probe error that is no `XRPCError` is kept as one (an `HTTPStatusError`'s status and words, else `BFFClient`'s fixed no-answer words), since `probe.error?.status`/`.message` is all `refreshSpaces` reads; `updateSpace`'s policies default to nil; `SpaceRecord` and `SpaceChallengeField` are `Hashable`. A row read across members with no did, collection, rkey or uri is left out (`BFFModels`), where the JS keeps it, so `loadSpaceChallengeField` never files a row with no `collection` under an unknown substrate's `undefined`.
- 2026-11-24, §3.8 (unit 3e builder 2): the `LiveStoreServices` block as built: its five services are public members, with a memberwise init and one that builds them all over one agent (`TrackerService`, `ConnectionService`, `SpaceService` with the app's one `SpaceSupportCache`, `PostService`); it does the adapting 00 §3.7 asks for and the services do not (C-6): `loadTrackers` sorts `TrackerService.loadTrackers` `byNewest`, `loadOwnCollection` reads each collection through its JS loader, and `getRecord` answers nil for a record the PDS says is not there.
