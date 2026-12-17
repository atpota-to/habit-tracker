// Finding a book or a film to keep (D-30, P10): Bookhive's own catalogue for
// books, Wikidata for films. Both are public, need no account and no key, and
// answer a browser directly (CORS `*`); nothing here goes through the
// backend. Network only (architecture rule 8): the sheets say so offline.
//
//   searchBooks(q)   Bookhive's buzz.bookhive.searchBooks: books with a hiveId,
//                    the id Bookhive keeps a record by (utils/library.js#catalogBook)
//   searchFilms(q)   one SPARQL query to Wikidata: films with a TMDB id (P4947),
//                    their IMDb id (P345), first release (P577) and directors
//                    (P57), in Wikidata's own search order (utils/library.js#catalogFilm)
//
// Wikidata is the keyless stand-in for TMDB (spec §10.33): it gives the ids
// Popfeed matches a film by, but no posters. Its query service asks callers
// to stay light: one query a search, after a pause in typing (the sheet's).

import { catalogBook, catalogFilm } from '../utils/library.js'

const env = (typeof import.meta !== 'undefined' && import.meta.env) || {}
export const BOOKHIVE_URL = String(env.VITE_BOOKHIVE_URL || 'https://bookhive.buzz').replace(/\/+$/, '')
export const WIKIDATA_SPARQL_URL = String(env.VITE_WIKIDATA_SPARQL_URL || 'https://query.wikidata.org/sparql')

/** The shortest search worth sending. */
export const MIN_QUERY = 2

async function getJson(url, { signal, headers } = {}) {
  const res = await fetch(url, { signal, headers })
  if (!res.ok) {
    const err = new Error(`Search failed (${res.status})`)
    err.status = res.status
    throw err
  }
  return res.json()
}

/** Books in Bookhive's catalogue matching `query` (a title, an author or an ISBN). */
export async function searchBooks(query, { signal, limit = 12 } = {}) {
  const q = String(query || '').trim()
  if (q.length < MIN_QUERY) return []
  const url = `${BOOKHIVE_URL}/xrpc/buzz.bookhive.searchBooks?${new URLSearchParams({ q, limit: String(limit) })}`
  const data = await getJson(url, { signal })
  const seen = new Set()
  const out = []
  for (const hit of Array.isArray(data?.books) ? data.books : []) {
    const b = catalogBook(hit)
    if (!b || seen.has(b.hiveId)) continue
    seen.add(b.hiveId)
    out.push(b)
  }
  return out
}

// A SPARQL string literal: backslashes and quotes escaped, no line breaks.
function literal(s) {
  return `"${String(s).replace(/[\r\n\t]+/g, ' ').replace(/\\/g, '\\\\').replace(/"/g, '\\"')}"`
}

/** The query `searchFilms` sends (exported for the check script and the harness). */
export function filmQuery(q, limit = 12) {
  return `SELECT ?item ?title ?tmdb (SAMPLE(?imdb0) AS ?imdb) (MIN(?date) AS ?released) (GROUP_CONCAT(DISTINCT ?dirName; separator="|") AS ?directors) (MIN(?ord) AS ?rank) WHERE {
  SERVICE wikibase:mwapi {
    bd:serviceParam wikibase:endpoint "www.wikidata.org"; wikibase:api "EntitySearch"; mwapi:search ${literal(q)}; mwapi:language "en"; mwapi:limit "30".
    ?item wikibase:apiOutputItem mwapi:item.
    ?ord wikibase:apiOrdinal true.
  }
  ?item wdt:P4947 ?tmdb.
  OPTIONAL { ?item rdfs:label ?title. FILTER(LANG(?title) = "en") }
  OPTIONAL { ?item wdt:P345 ?imdb0 }
  OPTIONAL { ?item wdt:P577 ?date }
  OPTIONAL { ?item wdt:P57 ?dir. ?dir rdfs:label ?dirName. FILTER(LANG(?dirName) = "en") }
}
GROUP BY ?item ?title ?tmdb
ORDER BY ?rank
LIMIT ${Math.max(1, Math.min(30, Number(limit) || 12))}`
}

/** A SPARQL answer's rows as the film model reads them. */
export function filmsFromSparql(data) {
  const out = []
  const seen = new Set()
  for (const b of data?.results?.bindings || []) {
    const v = (k) => (b?.[k]?.value != null ? String(b[k].value) : '')
    const released = v('released')
    const film = catalogFilm({
      tmdbId: v('tmdb'),
      imdbId: v('imdb'),
      title: v('title'),
      year: /^\d{4}/.test(released) ? Number(released.slice(0, 4)) : null,
      releaseDate: /^\d{4}-\d{2}-\d{2}/.test(released) ? released.slice(0, 10) : null,
      directors: v('directors') ? v('directors').split('|') : [],
    })
    if (!film || seen.has(film.tmdbId)) continue
    seen.add(film.tmdbId)
    out.push(film)
  }
  return out
}

/** Films matching `query` (a title), with the ids Popfeed keeps a diary by. */
export async function searchFilms(query, { signal, limit = 12 } = {}) {
  const q = String(query || '').trim()
  if (q.length < MIN_QUERY) return []
  const url = `${WIKIDATA_SPARQL_URL}?${new URLSearchParams({ query: filmQuery(q, limit), format: 'json' })}`
  const data = await getJson(url, { signal, headers: { Accept: 'application/sparql-results+json' } })
  return filmsFromSparql(data)
}
