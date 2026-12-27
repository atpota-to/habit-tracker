// Reads behind counting your Bluesky follows and blocks here (D-35,
// utils/bskyGraph.js):
//
//   readBskyList(did, 'follow' | 'block')  → DIDs, newest first; throws when
//                                            any page didn't come back
//   accountsHere(dids)                     → those of them who use this app,
//                                            or null when the AppView can't say
//
// The lists are records in your own repo, public like any other, so they are
// read straight off your PDS with no scope and nothing of ours in between.
// `accountsHere` asks the AppView (`trackerapp_accounts_here`, sql/032) by
// POST, since hundreds of DIDs don't fit a URL. It answers null on an AppView
// without 032 and until the consumer that indexes other people's Bluesky
// follows and blocks is running: counting yours with nobody else's counted
// would hide you from no one you block. So null also means "don't offer it".
import { supabase } from './supabase.js'
import { listRecordsFromPds, resolvePdsEndpoint } from '../utils/didResolver.js'
import { BSKY_BLOCK, BSKY_FOLLOW, subjectsOf } from '../utils/bskyGraph.js'

/** Records a page, and the most pages: 10,000 follows. The oldest past that are left out. */
const PAGE = 100
const MAX_PAGES = 100
/** DIDs in one question to the AppView. */
const ASK = 1000

export async function readBskyList(did, kind) {
  const collection = kind === 'block' ? BSKY_BLOCK : BSKY_FOLLOW
  const { pdsEndpoint } = await resolvePdsEndpoint(did)
  const out = []
  // A cursor seen before would ask for the same pages for ever.
  const seen = new Set()
  let cursor
  for (let i = 0; i < MAX_PAGES; i++) {
    const page = await listRecordsFromPds(pdsEndpoint, did, collection, { cursor, limit: PAGE })
    if (!Array.isArray(page?.records)) throw new Error(`listRecords gave no list for ${collection}`)
    out.push(...subjectsOf(page.records))
    cursor = page.cursor && String(page.cursor)
    if (!cursor || seen.has(cursor) || !page.records.length) break
    seen.add(cursor)
  }
  return [...new Set(out)].filter((d) => d !== did)
}

export async function accountsHere(dids = []) {
  if (!supabase) return null
  const all = [...new Set(dids)]
  const here = []
  // With nobody to ask about, one empty question still says whether it can answer.
  for (let i = 0; i < Math.max(1, all.length); i += ASK) {
    try {
      const { data, error } = await supabase.rpc('trackerapp_accounts_here', { p_dids: all.slice(i, i + ASK) })
      if (error || !Array.isArray(data)) return null
      here.push(...data)
    } catch {
      return null
    }
  }
  return here
}
