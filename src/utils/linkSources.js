// Records that name you (D-68): the other kind of source a tracker can count.
//
// A connected tracker counts records in the account's own repo (Bluesky posts,
// teal.fm plays). A follow is the other way round: it is a record in the repo
// of whoever followed you, and what it says about you is a link, your DID at
// one place inside it. So a connection may carry a `linkPath`: the place, as
// the public index of links writes it (constants/links.js), and then it counts
// the records in anyone else's repo that name the tracker's owner there. Who
// they name is never stored: it is whoever the tracker belongs to, so a copy of
// it, or a challenge's template, counts its new owner's.
//
// Pure, no network (services/linkIndex.js asks) and no imports but the key's
// clock. What the index gives for each record is only its address, and a
// record's key is a TID, which carries the moment it was made: that puts it on
// a day without reading the record itself out of a stranger's repo. A key that
// carries no moment, one from before there were any, or one that hasn't come
// yet says nothing about when, and isn't counted (`linkRecord`). Strangers
// write these keys.
import { tidMillis } from './tid.js'

/** Where a post names someone in its text, as the index writes it. */
const MENTION = '.facets[app.bsky.richtext.facet].features[app.bsky.richtext.facet#mention].did'

/**
 * The links we can name, as connection.js#KNOWN_SOURCES names collections.
 * `metric`: how the source is counted, where there is one way to say it (a
 * person follows you once, so a follower is a person). `once`: nobody has two
 * of them, so a read for the days since one day can stop there, whatever is
 * counted. `gone`: what taking the record back does to the count, said where
 * the source is picked. `suggested`: a name for a tracker of it. `paths`: every way the same link is written (a facet with no type of
 * its own is filed apart), the first the one a tracker stores.
 */
export const LINK_SOURCES = [
  { collection: 'app.bsky.graph.follow', linkPath: '.subject', name: 'Bluesky followers', one: 'follower', many: 'followers', about: 'Each person who follows you', gone: 'Someone who unfollows you comes off the day they followed.', suggested: 'New followers', metric: 'distinct', once: true, dateField: 'createdAt' },
  { collection: 'app.bsky.feed.post', linkPath: MENTION, paths: [MENTION, MENTION.replace('[app.bsky.richtext.facet].', '[].')], name: 'Bluesky mentions', one: 'mention', many: 'mentions', about: 'Each post that mentions you', gone: 'A post that’s deleted comes off its day.', suggested: 'Mentions', dateField: 'createdAt' },
]

/** What a connection reads to tell one person from another (`distinct`): whose repo the record is in. */
export const LINK_FIELD = 'did'

const textOf = (x) => String(x ?? '').trim()

/** Does a connection count records that name its owner, in other people's repos? True for a `linkPath` of any shape: one that can't be read is never taken for a count of the owner's own records. */
export const isLinked = (connection) => !!connection?.collection && connection.linkPath != null

/** Is this a place inside a record, as the index writes one (".subject", ".facets[…].did")? */
export const isLinkPath = (path) => typeof path === 'string' && path.length <= 512 && /^\.[^\s\u0000-\u001f]*$/.test(path)

/** One text for where a connection counts from: two with the same one read the same records. */
export const sourceKey = (connection) => {
  const collection = textOf(connection?.collection)
  return collection && isLinked(connection) ? `${collection}#${connection.linkPath}` : collection
}

/** `sourceKey` read back: `{ collection, linkPath? }`. */
export function sourceFromKey(key) {
  const text = textOf(key)
  const at = text.indexOf('#')
  return at < 0 ? { collection: text } : { collection: text.slice(0, at), linkPath: text.slice(at + 1) }
}

const KNOWN = new Map(LINK_SOURCES.flatMap((s) => (s.paths || [s.linkPath]).map((linkPath) => [sourceKey({ ...s, linkPath }), s])))

/** A link's entry in LINK_SOURCES, or null. */
export const knownLink = (connection) => (isLinked(connection) ? KNOWN.get(sourceKey(connection)) || null : null)

/** Every place the index is asked about for one connection. */
export const pathsOf = (connection) => knownLink(connection)?.paths || [connection.linkPath]

/** Can a read for the days since one day stop at the first records from before it? Not where a person is new only if they weren't there before. */
export const stopsAtADay = (connection) => (connection?.metric || 'count') === 'count' || !!knownLink(connection)?.once

// The earliest a key can be from: nobody had a repo before then.
const FIRST_MOMENT = Date.UTC(2022, 0, 1)
// How far ahead of this device's clock another's may be.
const AHEAD_MS = 10 * 60 * 1000

/**
 * A row of the index (`{ did, rkey }`) as the record a count reads (utils/connection.js#deriveEntries):
 * `{ did, rkey, createdAt }`. null for one that can't be put on a day, and for
 * one of your own (`me`): a post that mentions its author is nobody naming you.
 */
export function linkRecord(row, { me = null, now = Date.now() } = {}) {
  if (!row?.did || row.did === me) return null
  const ms = tidMillis(row.rkey)
  if (ms == null || ms < FIRST_MOMENT || ms > now + AHEAD_MS) return null
  return { did: row.did, rkey: row.rkey, createdAt: new Date(Math.min(ms, now)).toISOString() }
}

// Never offered: who blocked or listed you is public too, and nothing this app
// should put in front of anyone as a figure to watch; and this app's own
// records, whose keys aren't moments, and which the app counts for itself.
const UNKIND = /\.(block|listblock|listitem|mute)$/i
/** Is this link left out of what is offered? `own`: this app's own namespace. */
export const isHiddenLink = (collection, own) => UNKIND.test(collection) || collection === own || collection.startsWith(`${own}.`)

/**
 * What the index says links to an account (`/links/all`'s `links`), as the
 * choices after the ones we can name: `[{ collection, linkPath, records, people }]`,
 * the most first. Whatever in it isn't what it should be is left out.
 */
export function otherLinks(links, { own = 'app.ethogram', max = 24 } = {}) {
  const out = []
  for (const [collection, paths] of Object.entries(links && typeof links === 'object' ? links : {})) {
    if (!/^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*){2,}$/i.test(collection) || isHiddenLink(collection, own)) continue
    for (const [linkPath, n] of Object.entries(paths && typeof paths === 'object' ? paths : {})) {
      const records = Number(n?.records)
      if (!isLinkPath(linkPath) || !(records > 0) || knownLink({ collection, linkPath })) continue
      out.push({ collection, linkPath, records, people: Number(n?.distinct_dids) || 0 })
    }
  }
  return out.sort((a, b) => b.records - a.records || sourceKey(a).localeCompare(sourceKey(b))).slice(0, max)
}
