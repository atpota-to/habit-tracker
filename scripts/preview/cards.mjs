// The harness's /api/og: a page's card drawn as api/og.js draws it (the same
// reader, og/read.js, and the same look, og/board.js), over this run's fake
// hosts and its clock, so a screen that shows a card (the Invite sheet, D-77)
// shows a true one. Emoji are left out, as the real card leaves them out when
// they can't be fetched: the harness reaches no host.
//
//   const cards = makeCards({ net, appview, now })
//   await cards(url)   { status, contentType, body }, a PNG (or the app's own card)
import { readFileSync } from 'node:fs'
import { cardFor } from '../../og/read.js'
import { drawCard, HEIGHT, WIDTH } from '../../og/board.js'
import { APPVIEW_ANON_KEY, APPVIEW_PATH } from './appview.mjs'

const INDEX = 'https://index.sample.org'
const ENV = { VITE_SUPABASE_URL: `${INDEX}${APPVIEW_PATH}`, VITE_SUPABASE_ANON_KEY: APPVIEW_ANON_KEY }

const face = (rel) => readFileSync(new URL(`../../node_modules/@fontsource/${rel}`, import.meta.url))
let drawer = null
/** @vercel/og and the four faces, asked for with the first card. */
const loadDrawer = () =>
  (drawer ||= import('@vercel/og').then(({ ImageResponse }) => ({
    ImageResponse,
    fonts: [
      { name: 'Gabarito', weight: 800, style: 'normal', data: face('gabarito/files/gabarito-latin-800-normal.woff') },
      { name: 'Gabarito Ext', weight: 800, style: 'normal', data: face('gabarito/files/gabarito-latin-ext-800-normal.woff') },
      { name: 'Rethink Sans', weight: 500, style: 'normal', data: face('rethink-sans/files/rethink-sans-latin-500-normal.woff') },
      { name: 'Rethink Sans Ext', weight: 500, style: 'normal', data: face('rethink-sans/files/rethink-sans-latin-ext-500-normal.woff') },
    ],
  })))

export function makeCards({ net = null, appview = null, now }) {
  const drawn = new Map()
  const fetch = async (u, init = {}) => {
    const url = new URL(String(u?.url ?? u))
    const headers = {}
    new Headers(init.headers || {}).forEach((v, k) => (headers[k] = v))
    const res = url.origin === INDEX ? appview?.handle({ method: init.method || 'GET', url, headers }) : net?.handle(url, 'fetch')
    if (!res) return new Response('{}', { status: 404, headers: { 'content-type': 'application/json' } })
    return new Response(res.status === 204 ? null : res.body, { status: res.status, headers: { 'content-type': res.contentType, ...res.headers } })
  }
  const draw = async (path) => {
    const { ImageResponse, fonts } = await loadDrawer()
    const { card, avatar } = await cardFor(path, { now, fetch, env: ENV })
    return Buffer.from(await new ImageResponse(drawCard(card, { avatar, plain: true }), { width: WIDTH, height: HEIGHT, fonts }).arrayBuffer())
  }
  return async (url) => {
    const path = url.searchParams.get('path') || ''
    if (!drawn.has(path)) drawn.set(path, draw(path))
    return { status: 200, contentType: 'image/png', body: await drawn.get(path) }
  }
}
