// A public page's first reads, begun before the app's code is here.
//
// Someone who opens a shared link has nothing of the app on their device. The
// address already names the record, but nothing was read until the whole app
// and the screen's own code had come and run. So index.html carries this
// script (EARLY_READS_SCRIPT, verbatim: scripts/check-page-reads.mjs fails if
// they drift), which asks, from the address alone, what the page asks first:
//
//   /profile/:actor                     who they are on Bluesky, and their own
//                                       profile record
//   /profile/:actor/:nsid/:rkey         the tracker (or the challenge, or the
//                                       entry), and who keeps it
//   /challenge/:did/:rkey               the challenge
//   /activity/:did/:rkey                the entry, then its tracker, and whose
//                                       it is
//
// each after the lookups it needs (a handle's DID, then the DID's host). The
// page's own reads take the answers by their exact address
// (utils/earlyFetch.js) and make them again where there is none, so nothing
// depends on this script: it may ask for less than the page does and never for
// anything else.
//
// It does nothing where an account has been on this device, one is being
// deleted or this is the way back from a sign-in: there the page may be theirs,
// their records come from the device first, and a deletion goes before every
// read. It asks only for the pages nav.js#publicPageOf opens signed out (not
// every form of them: a profile's tabs and a tracker's history wait for the
// app), only for records of the app's own, and never for one in a space, which
// no public address holds.
//
// `window.__early` is what it leaves: `page`, the screen the address draws
// ('profile' | 'tracker' | 'challenge' | 'activity'), which the line the build
// writes under it goes by (vite.config.js#screenAhead); `got`, address →
// `{ at, answer }`, the answer a promise of its text, once all of it is here;
// and `taken`, set by the page's first read to take one.
// From then on the page asks for what is left itself, so the script begins
// nothing more: an app that was on the device already can be here before the
// script has finished, and both would ask.
//
// The storage keys, the two default hosts, the collections and the addresses
// asked are copies of other modules', which the check holds to them. Nothing in
// the app imports this file.

const LINES = [
  // Nobody of this device's, and not on the way back from a sign-in.
  String.raw`var L=localStorage,e=encodeURIComponent,N='app.ethogram.',s=location.pathname.replace(/^\/|\/+$/g,'').split('/').map(decodeURIComponent),p=s[0],a=s[1],c,k;`,
  String.raw`if(/tracker-(backend|accounts|had|delet|erased)/.test(Object.keys(L)+Object.keys(sessionStorage))||/[?&](session|did|signin|error)=/.test(location.search))return;`,
  // The page p, and its record: a's c, named k.
  String.raw`if(s.length===3&&(p==='challenge'||p==='activity')){c=N+(p==='activity'?'entry':p);k=s[2]}`,
  String.raw`else if(p==='profile'&&s.length===2){c=N+p;k='self'}`,
  String.raw`else if(p==='profile'&&s.length===4&&/^app\.ethogram\.(number|time|list|dataset|game|project|challenge|entry)$/.test(s[2])){c=s[2];k=s[3];p=c===N+'challenge'?'challenge':c===N+'entry'?'activity':'tracker'}`,
  String.raw`else return;`,
  String.raw`a=a.replace(/^@/,'');if(!k||/^(edit)?$|\//i.test(a)||/\//.test(k))return;`,
  // h: a host this device has chosen, or the default. g: ask once, for the whole of an answer; nothing once the page is here.
  String.raw`var G={},W=window.__early={page:p,got:G},h=function(x){return x.replace(/\/+$/,'')},P=h(L.getItem('tracker-plc-directory-url')||'https://plc.directory')+'/',A=h(L.getItem('tracker-appview-url')||'https://public.api.bsky.app')+'/xrpc/',`,
  String.raw`g=function(u){if(W.taken)throw 0;if(!G[u])G[u]={at:Date.now(),answer:fetch(u).then(function(r){return r.ok?r.text():Promise.reject()})};return G[u].answer.then(JSON.parse)},`,
  // r: a record, off the host the directory names (did:web has no directory: left to the page).
  String.raw`r=function(d,c,k){return d.indexOf('did:plc:')?0:g(P+e(d)).then(function(o){return g(o.service.find(function(s){return s.id==='#atproto_pds'||s.type==='AtprotoPersonalDataServer'}).serviceEndpoint+'/xrpc/com.atproto.repo.getRecord?repo='+e(d)+'&collection='+e(c)+'&rkey='+e(k))})};`,
  String.raw`(a.indexOf('did:')?g(A+'com.atproto.identity.resolveHandle?handle='+e(a)).then(function(o){return o.did}):Promise.resolve(a))`,
  // A challenge's page draws no face of whoever made it to a visitor.
  String.raw`.then(function(d){if(p!=='challenge')g(A+'app.bsky.actor.getProfiles?actors='+e(d)).catch(function(){});return r(d,c,k)})`,
  String.raw`.then(function(o){var m=p==='activity'&&o&&/^at:\/\/([^/]+)\/(app\.ethogram\.\w+)\/([^/]+)$/.exec(o.value.tracker);return m&&r(m[1],m[2],m[3])})`,
  String.raw`.catch(function(){})`,
]

/** index.html's inline script, verbatim. */
export const EARLY_READS_SCRIPT = `(function(){try{${LINES.join('')}}catch(x){}})();`
