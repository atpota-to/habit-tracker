/**
 * Read a listing to its end: `page` asks from a cursor (none for the first
 * page) and resolves to the next one, or to nothing after the last page or
 * when it has read enough. A host whose cursors go in a circle would be read
 * for ever, the same records counted again each time round, so a cursor seen
 * before fails the read.
 */
export async function eachCursor(page) {
  const seen = new Set()
  let cursor
  do {
    cursor = (await page(cursor)) || undefined
    // By its words: JSON makes an object cursor a new one in every answer.
    if (cursor && seen.has(String(cursor))) throw new Error('The list goes in a circle')
    if (cursor) seen.add(String(cursor))
  } while (cursor)
}

/** The rows a page lists under `key`; `null` is some hosts' empty list, and a page with none was never answered. */
export function rowsOf(res, key) {
  const rows = res?.data?.[key]
  if (Array.isArray(rows)) return rows
  if (rows === null) return []
  throw new Error(`An answer with no ${key} in it`)
}
