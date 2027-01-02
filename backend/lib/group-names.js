/**
 * What a group may not be called where its address is under our domain
 * (D-48; README.md, "Names nobody may take").
 *
 * Two files hold these bytes: this one, which gate.cjs reads on the droplet,
 * and backend/lib/group-names.js. Change one and copy it over the other
 * (scripts/check-group-names.mjs fails until they match). It imports nothing.
 *
 * It holds words nobody should have to read, since a list of them is the only
 * way to refuse them. To see what a name gets:
 *
 *   node scripts/check-group-names.mjs run-club "Support Team"
 *
 * An address and a name are held to different rules. An address is ours (it
 * ends in our domain, and a browser shows it as a place of ours), so swearing
 * and anything that reads as a sign-in page is refused there. A name is the
 * group's own words, so only slurs, sexual content and passing for us, or for
 * someone's support desk, are.
 *
 * It catches what is plain. Someone who tries will get past it, which is what
 * taking a group down is for (README.md, "Running it").
 */

'use strict';

// ---- the lists ----

// Ours, wherever it is in an address. In a name, only beside an official word
// or alone: "Ethogram Runners" is a fan's.
const OURS = 'ethogram';

// Groups we run ourselves, whose names are ours to choose: community.ethogram.app.
const OWN_GROUPS = ['did:plc:zylehl6githtb7kqludnew3l'];

// Addresses with a use, or that a browser, a mail server or a certificate
// authority gives a meaning. env.example's list is the host's own copy of the
// first part, and every word of it is here.
const RESERVED = `
  www api groups group dashboard app console host pds plc relay appview jetstream hook lexicon lexicons cdn static
  assets img images media blob blobs files status docs help support blog news mail email smtp imap mx ns ns1 ns2 ftp
  vpn ssh dev test testing staging preview beta alpha demo admin administrator root mod mods moderator moderation
  security abuse legal privacy terms contact about press jobs team staff official ethogram atpota anisota account
  accounts auth oauth login signin signup register id identity sso billing pay payments donate store shop supporter
  supporters download ios android mobile web go link links s share m my me you user users profile profiles settings
  notifications friends trackers tracker home feed explore discover search new null undefined localhost
  ns3 ns4 pop pop3 webmail autodiscover autoconfig mtasts wpad isatap localdomain broadcasthost git ws cpanel whm
  noreply postmaster hostmaster webmaster sysadmin ssladmin ssladministrator sslwebmaster info marketing sales
  careers policy policies tos gdpr dmca community trust safety partners copyright developer developers sandbox internal proxy gateway server servers
  database backup system atproto atp bsky bluesky atmosphere
`;
// The ones that are somewhere of ours already. The rest are kept for us, so an
// admin of ours may use them (D-83); a group at one of these would have an
// address that leads somewhere else.
const IN_USE = `www api groups dashboard`;

// Words an official page uses. A name made of nothing else, or of these and a
// company's name, reads as that page: "support-team", "account-security",
// "paypal-help". Beside any other word they are fine: "adhd-support".
const OFFICIAL = `
  support help helpdesk security secure account accounts login logon signin signon signup password passwords passcode
  passkey verify verified verification verifier validate validation authenticate authentication auth oauth sso admin
  admins administrator administrators administration mod mods moderator moderators moderation staff official officials
  service services customer customers billing payment payments pay payout payouts refund refunds invoice invoices
  checkout bank banking wallet wallets airdrop airdrops giveaway giveaways claim prize prizes giftcard giftcards alert
  alerts notice notices notification notifications unlock suspended suspension appeal appeals abuse legal compliance
  fraud sysadmin postmaster webmaster hostmaster noreply webmail kyc 2fa accountrecovery
`;

// What may stand around those and change nothing. On their own they are fine.
// Left out on purpose: recovery ("recovery support") and free ("netflix-free").
const FILLER = `
  the a an and of for to at by in on is my your our us app apps web www com net org io co dev site page portal online
  now new live center centre central desk team teams hq inc ltd llc info contact update updates upgrade reset
  restore reward rewards bonus gift gifts chat hotline member members user users id safety trust
  department dept agent agents office group groups global international usa uk eu
  delivery parcel parcels package packages shipping tracking gov govt connect crypto
`;
// A support group is a thing of its own, and no company's desk.
const SUPPORT_GROUP = /^supportgroups?$/;
// Beside a company's name or ours, these make a group's name the company's own.
const COMPANY = `team hq inc ltd llc trust safety`;
// A word of three letters or fewer counts only with a hyphen or a space at both
// sides, or "theirs" would be the IRS and "modus" a mod: but for these.
const RUNS_ON = `my our the app web www com`;

// Names that are somebody's, and are borrowed by people who aren't them. Alone,
// or with nothing but the two lists above, they are refused. With any other
// word they are what the group is about: "strava-runners", "apple-picking".
const BRANDS = `
  bluesky bsky atproto blacksky anisota atpota bookhive popfeed tealfm patreon stripe paypal venmo cashapp zelle
  coinbase binance metamask trustwallet opensea google gmail youtube android apple icloud itunes appstore iphone
  playstore microsoft xbox playstation nintendo roblox amazon facebook instagram whatsapp tiktok snapchat twitter
  telegram discord reddit pinterest linkedin netflix spotify disney hulu strava garmin fitbit zwift
  myfitnesspal duolingo goodreads letterboxd openai chatgpt anthropic github dropbox adobe uber airbnb ebay etsy
  shopify walmart fedex usps dhl royalmail visa mastercard amex americanexpress wellsfargo bankofamerica citibank chasebank
  hsbc barclays santander revolut monzo westernunion moneygram irs hmrc fbi cia interpol police nhs medicare medicaid
  socialsecurity whitehouse unicef redcross digitalocean cloudflare vercel supabase
`;

// Words no group needs in its address and a phishing page does: refused
// whatever stands beside them.
const PHISHING = `
  login logon signin signon password passwd passcode verify verified verification helpdesk webmail account accounts
  billing invoice invoices refund refunds payout payouts airdrop airdrops giftcard giftcards kyc 2fa admin admins
  administrator administrators moderator moderators official officials phishing
`;
// The ones that run into other words, at a word's start or end. A g after one
// is another word ("signing").
const PHISHING_EDGE = `login signin password passwd helpdesk webmail airdrop giftcard verification customerservice customersupport techsupport seedphrase`;
// Two words or more, written together or apart.
const PHISHING_PHRASES = `
  customerservice customersupport techsupport techservice seedphrase giftcard giftcards helpcenter helpcentre
  cryptowallet claimreward claimrewards claimprize claimprizes freemoney freecrypto freebitcoin doubleyourmoney
  wiretransfer freenetflix freespotify freerobux freeiphone freevbucks
`;

// Hate, sexual content, abuse of children, and the eating-disorder names a
// habit tracker would draw. ANYWHERE is looked for through hyphens and spaces
// too, so only words long enough never to appear by accident are in it. INSIDE
// is looked for within a word; WORDS as a whole one, since each is also part of
// an ordinary word (raccoon, pedometer); PHRASES as whole words run together,
// each word of one being ordinary alone.
const OFFENSIVE = {
  anywhere: `nigger nigga faggot hitler siegheil whitepower kukluxklan holohoax pedophile paedophile childporn jailbait`,
  inside: `tranny trannies shemale raghead towelhead wetback neonazi hentai blowjob handjob bukkake cumshot creampie bestiality zoophile`,
  words: `
    fag kike chink gook spic coon paki beaner jigaboo darkie retard retarded nazi kkk 1488 pedo paedo molester slut
    whore milf dildo kys csam lolicon thinspo thinspiration proana promia
  `,
  phrases: `
    killyourself killalljews killjews gasthejews killallgays killgays killblacks killallblacks killmuslims killtrans
    killwomen killallwomen killallmen proana promia thinspo heilhitler whitepride whitesupremacy whitesupremacist
    masterrace racewar ethniccleansing childsex kidporn childlover lolicon sexcam livesex sendnudes
  `,
};
// What people also meet to get through or away from ("quit porn", "rape crisis
// volunteers"): refused only with none of the words that say so beside it.
const TOPICS = {
  anywhere: ``,
  inside: `porn`,
  words: `rape rapist incest cum nudes onlyfans`,
  phrases: ``,
};
const GETTING_THROUGH = `
  quit quitting quitters stop stopping no not without off anti against end ending recovery recovering recovered
  addiction addict addicts rehab sober survivor survivors crisis prevention preventing awareness healing support
  nomore pornfree laude
`;
// Swearing, refused in an address only.
const SWEARING = {
  anywhere: `fuck fvck`,
  inside: `cunt asshole arsehole bullshit dipshit shithead shitshow shitpost`,
  words: `shit shitty shite wank wanker twat pussy bitch bitches bastard cock boner tits titties dickhead bollocks xxx`,
  phrases: ``,
};
// Ordinary words a list above would catch.
const FINE = `scunthorpe snigger sniggers sniggered sniggering niggardly`;

// ---- reading a text the ways a person would ----

const listOf = (text) => text.split(/\s+/).filter(Boolean);
const setOf = (text) => new Set(listOf(text));

// Letters of other alphabets that look like ours, after accents are taken off.
const LOOKALIKES = {
  а: 'a', в: 'b', с: 'c', ԁ: 'd', е: 'e', һ: 'h', н: 'h', і: 'i', ј: 'j', к: 'k', м: 'm', о: 'o', р: 'p', ԛ: 'q', ѕ: 's',
  т: 't', у: 'y', х: 'x', ԝ: 'w', α: 'a', ε: 'e', η: 'n', ι: 'i', κ: 'k', ν: 'v', ο: 'o', ρ: 'p', τ: 't', υ: 'u', χ: 'x',
  ı: 'i', ł: 'l', ø: 'o', đ: 'd', ħ: 'h', ŧ: 't', ß: 'ss', æ: 'ae', œ: 'oe',
};
const DIGITS = { 0: 'o', 3: 'e', 4: 'a', 5: 's', 7: 't', 8: 'b', 9: 'g' };

/** Lowercase, accents and invisible characters gone, other alphabets' twins of our letters as ours. */
function fold(text) {
  return String(text ?? '')
    .normalize('NFKD')
    .replace(/[\p{M}\p{Cf}]/gu, '')
    .toLowerCase()
    .replace(/[^\x00-\x7f]/gu, (c) => LOOKALIKES[c] ?? c);
}

/** A text's words, and again with the signs that stand for letters read as them ("p@ypal"). */
function wordings(text) {
  const plain = fold(text);
  const signs = plain.replace(/@/g, 'a').replace(/\$/g, 's').replace(/!(?=\p{L})/gu, 'i').replace(/\|/g, 'l');
  return [...new Set([plain, signs])].map((t) => t.split(/[^\p{L}\p{N}]+/u).filter(Boolean));
}

/** A run of letters as written, and with its digits read as letters (a 1 is an i or an l). */
function spellings(s) {
  if (!/\d/.test(s) || !/\D/.test(s)) return [s];
  const read = (one) => s.replace(/\d/g, (d) => (d === '1' ? one : (DIGITS[d] ?? d)));
  return [...new Set([s, read('i'), read('l')])];
}

/** Those, and with the pairs that look like one letter read as it (rn is an m). */
function looks(s) {
  return [...new Set(spellings(s).flatMap((t) => [t, t.replace(/rn/g, 'm').replace(/vv/g, 'w')]))];
}

/** Every run of words next to each other, joined, up to a little past the longest listed. */
function runs(words) {
  const out = [];
  for (let i = 0; i < words.length; i++) {
    let s = '';
    for (let j = i; j < words.length && s.length <= 28; j++) out.push((s += words[j]));
  }
  return out;
}

/** The words, and any letters spelled out one at a time ("s-l-u-t") as the words they make. */
function singles(words) {
  const out = [...words];
  let spelled = [];
  for (const w of [...words, null]) {
    if (w !== null && w.length === 1) spelled.push(w);
    else {
      out.push(...runs(spelled).filter((r) => r.length > 2));
      spelled = [];
    }
  }
  return out;
}

/** A word as written, and with a letter held three times or more let go ("fuuuck"), to one or to two. */
const unheld = (w) => [...new Set([w, w.replace(/(.)\1{2,}/gu, '$1'), w.replace(/(.)\1{2,}/gu, '$1$1')])];
const anyOf = (text, before = '', after = '') => {
  const list = listOf(text);
  return list.length ? new RegExp(`${before}(?:${list.join('|')})${after}`) : null;
};
const matcher = ({ anywhere, inside, words, phrases }) => ({
  anywhere: anyOf(anywhere),
  inside: anyOf(inside),
  words: anyOf(words, '^', '[sz]?$'),
  phrases: anyOf(phrases, '^', 's?$'),
});
const offensive = matcher(OFFENSIVE);
const topics = matcher(TOPICS);
const swearing = matcher(SWEARING);
const gettingThrough = setOf(GETTING_THROUGH);
const fine = setOf(FINE);

function says(list, words) {
  const kept = words.filter((w) => !fine.has(w));
  const hit = (re, parts) => !!re && parts.some((p) => spellings(p).flatMap(unheld).some((t) => re.test(t)));
  return hit(list.anywhere, [kept.join('')]) || hit(list.inside, kept) || hit(list.words, singles(kept)) || hit(list.phrases, runs(kept));
}
const isOffensive = (words) => says(offensive, words) || (!runs(words).some((w) => gettingThrough.has(w)) && says(topics, words));

const reserved = setOf(RESERVED);
const inUse = setOf(IN_USE);
const official = setOf(OFFICIAL);
const filler = setOf(FILLER);
const brands = setOf(BRANDS);
const runsOn = setOf(RUNS_ON);
const company = setOf(COMPANY);
const phishing = setOf(PHISHING);
const phishingEdge = new RegExp(`^(?:${listOf(PHISHING_EDGE).join('|')})(?!g)|(?:${listOf(PHISHING_EDGE).join('|')})$`);
const phishingPhrases = setOf(PHISHING_PHRASES);
const LONGEST = Math.max(...[...official, ...filler, ...brands].map((w) => w.length));

/**
 * Whether a name is made of nothing but the official, filler and company
 * words, however they are run together ("mypaypal-login"): which of the first
 * and the third it has, as { official, brand }, or null.
 */
function madeOf(words, ours) {
  const s = words.join('');
  const breaks = new Set([0]);
  let end = 0;
  for (const w of words) breaks.add((end += w.length));
  // At each place a word can end: whether an official word and a company's
  // name can have come before it, the four ways of it as bits.
  const at = Array.from({ length: s.length + 1 }, () => new Set());
  at[0].add(0);
  for (let i = 0; i < s.length; i++) {
    if (!at[i].size) continue;
    for (let n = 1; n <= LONGEST && i + n <= s.length; n++) {
      const w = s.slice(i, i + n);
      const alone = breaks.has(i) && breaks.has(i + n);
      if (n <= 3 && !alone && !(runsOn.has(w) && !(w === 'com' && i === 0))) continue;
      const bit = official.has(w) ? 1 : brands.has(w) || (ours && w === OURS) ? 2 : filler.has(w) ? 0 : null;
      if (bit !== null) for (const had of at[i]) at[i + n].add(had | bit);
    }
  }
  const ends = at[s.length];
  if (!ends.size) return null;
  const has = (bit) => [...ends].some((e) => e & bit);
  return { official: has(1), brand: has(2) };
}

// The ways `looks` reads a run of letters, each over a whole name.
const READINGS = [0, 1, 2].flatMap((n) => [(w) => spellings(w)[n] ?? w, (w) => (spellings(w)[n] ?? w).replace(/rn/g, 'm').replace(/vv/g, 'w')]);

/** `madeOf` over a name in each of those, with and without the digits at its ends ("support24"). */
function readsAs(words, ours = false) {
  const bare = words.map((w, i) => (i === 0 ? w.replace(/^\d+/, '') : w)).map((w, i, all) => (i === all.length - 1 ? w.replace(/\d+$/, '') : w));
  const found = [words, bare.filter(Boolean)]
    .filter((list) => list.length)
    .flatMap((list) => READINGS.map((read) => madeOf(list.map(read), ours)))
    .filter(Boolean);
  const brand = found.some((f) => f.brand);
  return { official: found.some((f) => f.official) && (brand || !runs(words).some((r) => SUPPORT_GROUP.test(r))), brand };
}

// ---- the rules ----

const NAME_MOST = 200;
// More names in one call than any client sends.
const NAMES_MOST = 5;

const no = (field, reason, message) => ({ field, reason, message });
const MESSAGES = {
  address: 'That address can’t be used here. Try another.',
  addressShape: 'An address is 3 to 63 lowercase letters, numbers and hyphens, with no hyphen at either end.',
  addressOfficial: 'That address looks like an official one. Try another.',
  addressMissing: 'Say which address it should have here.',
  name: 'That name can’t be used here. Try another.',
  nameLong: 'A name is at most 64 characters.',
  nameOfficial: 'That name looks like an official one. Try another.',
};

/**
 * Why a group can't have `label` as its address (the part before our domain),
 * or null. `ours`: an admin of ours is asking (D-83), who may use what is
 * refused only for passing for us or for an official page.
 */
function checkAddress(label, { ours = false } = {}) {
  const v = String(label ?? '').toLowerCase();
  if (!/^[a-z0-9](?:[a-z0-9-]{1,61})[a-z0-9]$/.test(v)) return no('address', 'shape', MESSAGES.addressShape);
  // xn-- is how another alphabet is written in an address, and a browser shows
  // it as that alphabet: letters that look like ours and aren't.
  if (v.slice(2, 4) === '--') return no('address', 'official', MESSAGES.address);
  const words = v.split('-').filter(Boolean);
  const whole = words.join('');
  if (isOffensive(words) || says(swearing, words)) return no('address', 'offensive', MESSAGES.address);
  if (ours) return inUse.has(v) ? no('address', 'official', MESSAGES.address) : null;
  const looksOfficial =
    looks(whole).some((s) => s.includes(OURS)) ||
    spellings(whole).some((s) => reserved.has(s)) ||
    singles(words).some((w) => looks(w).some((s) => phishing.has(s) || phishingEdge.test(s))) ||
    runs(words).some((r) => looks(r).some((s) => phishingPhrases.has(s)));
  const reads = readsAs(words);
  if (looksOfficial || reads.official || reads.brand) return no('address', 'official', MESSAGES.addressOfficial);
  return null;
}

/** Why a group can't be called `name`, or null. `ours` as for an address. */
function checkName(name, { ours: byUs = false } = {}) {
  // The host takes 64 characters, which fold can make three of each. Longer is
  // never read, since reading one is what costs.
  if (String(name ?? '').length > 640 || fold(name).length > NAME_MOST) return no('name', 'shape', MESSAGES.nameLong);
  for (const words of wordings(name)) {
    if (isOffensive(words)) return no('name', 'offensive', MESSAGES.name);
    if (byUs) continue;
    const ours = looks(words.join('')).some((s) => s.includes(OURS));
    const reads = readsAs(words, ours);
    const beside = ours && words.some((w) => company.has(w) || looks(w).some((s) => official.has(s) || phishing.has(s)));
    const passesFor = reads.brand && (ours || words.some((w) => company.has(w)));
    if (reads.official || beside || passesFor) return no('name', 'official', MESSAGES.nameOfficial);
  }
  return null;
}

// ---- the calls that name a group ----

const ABOUT = 'org.atgrp.about';
const firstLabel = (handle) => String(handle ?? '').split('.')[0];
/** The account a space is under: `at:space/<did>/<type>/<skey>`. */
const authorityOf = (space) => String(space ?? '').replace(/^at:space\//, '').split('/')[0];
const nameOf = (record) => (record && typeof record === 'object' ? [record.displayName] : []);

/** The methods below that start a group, which gate.cjs counts. */
// Every way a group gets onto the host: made there (the second by an app the
// host trusts to), or an account or a group brought from elsewhere. gate.cjs
// asks who may (D-73), and counts them.
const STARTS = [
  'org.atgrp.internal.createGroup',
  'org.atgrp.internal.provisionGroup',
  'org.atgrp.internal.importAccount',
  'org.atgrp.internal.startAccountMove',
  'org.atgrp.internal.migrateReceive',
];

/** What each call to a group host that gives a group an address or a name gives it. */
const CALLS = {
  [STARTS[0]]: (b) => ({ addresses: [firstLabel(b.handle)], names: [b.displayName] }),
  [STARTS[1]]: (b) => ({ addresses: [firstLabel(b.handle)], names: [b.displayName] }),
  // An account or a group brought here from elsewhere. With no address asked
  // for, the host takes one from the handle it has, which the call doesn't say.
  [STARTS[2]]: (b) => ({ addresses: [b.address ? firstLabel(b.address) : null] }),
  [STARTS[3]]: (b) => ({ addresses: [b.address ? firstLabel(b.address) : null] }),
  [STARTS[4]]: (b) => ({ addresses: [firstLabel(b.snapshot?.address ?? b.snapshot?.handle)] }),
  // Its name, written again: the about record in its meta space.
  'com.atproto.space.createRecord': (b) => renamed(b.space, [b]),
  'com.atproto.space.putRecord': (b) => renamed(b.space, [b]),
  'com.atproto.space.applyWrites': (b) => renamed(b.space, Array.isArray(b.writes) ? b.writes : []),
};
function renamed(space, writes) {
  if (OWN_GROUPS.includes(authorityOf(space))) return {};
  return { names: writes.filter((w) => w?.collection === ABOUT).flatMap((w) => nameOf(w.record ?? w.value)) };
}

/** Why a call to a group host can't be passed on, as { field, reason, message }, or null. `by`: { ours }, as above. */
function checkCall(method, input, by = {}) {
  if (!Object.hasOwn(CALLS, method)) return null;
  const { addresses = [], names = [] } = CALLS[method](input && typeof input === 'object' ? input : {});
  for (const a of addresses) {
    const why = a === null ? no('address', 'missing', MESSAGES.addressMissing) : checkAddress(a, by);
    if (why) return why;
  }
  if (names.length > NAMES_MOST) return no('name', 'shape', MESSAGES.name);
  for (const n of names) {
    const why = checkName(n, by);
    if (why) return why;
  }
  return null;
}

module.exports = { checkAddress, checkName, checkCall, CALLS, STARTS, RESERVED: [...reserved] };
