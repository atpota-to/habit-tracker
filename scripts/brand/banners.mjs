// The five banners in brand/banners/: 3 to 1, drawn at 1500 by 500 as HTML
// and shot by render-brand.mjs. They are drawings in the app's look, not
// screenshots: the tiles and cards copy what the landing's board and a
// check-in card draw, simplified, from the landing's sample week.
//
// Kept in step by hand, since none of it can be imported into a string of
// HTML: the sample's figures and words (src/utils/landingSample.js and the
// check-in's own, src/utils/checkinFlow.js), the four tracker glyphs
// (src/ui/icons.jsx) and the headline (APP_TAGLINE, src/constants/app.js,
// broken over four lines). Every colour is read from src/ui/tokens.css;
// what is typed here is only white or black at a strength (the glass and
// the dim words on a card, the sheets' shadow), which are the banners' own.
//
// The lower left of each banner holds nothing a profile picture would hide:
// sites lay the picture over it (about x under 390 and y over 320 here).

import { MARK_CELLS } from '../../src/ui/brandMark.js'

export const BANNER_WIDTH = 1500
export const BANNER_HEIGHT = 500

const LABELS = ['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', 'grey']
const ROLES = ['solid', 'tint', 'ink', 'mark', 'soft', 'mid']

const r1 = (n) => Math.round(n * 10) / 10
const svg = (w, h, inner) => `<svg width="${r1(w)}" height="${h}" viewBox="0 0 ${r1(w)} ${h}">${inner}</svg>`

// ---- a tile's drawing, as the board draws it ----

function bars(c, w, vals) {
  const n = vals.length
  const g = 6
  const bw = (w - g * (n - 1)) / n
  const h = 64
  const max = Math.max(...vals.filter((v) => typeof v === 'number'))
  return svg(w, h, vals.map((v, i) => {
    const x = r1(i * (bw + g))
    if (v === 'today') return `<rect x="${r1(x + 1.25)}" y="${h - 39.75}" width="${r1(bw - 2.5)}" height="38.5" rx="6" fill="none" stroke="${c.mark}" stroke-width="2.5" stroke-dasharray="6 5"/>`
    if (!v) return `<rect x="${x}" y="${h - 4}" width="${r1(bw)}" height="4" rx="2" fill="${c.soft}"/>`
    const bh = r1(Math.max(14, (v / max) * (h - 12)))
    return `<rect x="${x}" y="${r1(h - bh)}" width="${r1(bw)}" height="${bh}" rx="7" fill="${c.mark}"/>`
  }).join(''))
}

function ring(c, ink, v, max) {
  const s = 92
  const r = 38
  const C = 2 * Math.PI * r
  return svg(s, s, `<circle cx="46" cy="46" r="${r}" fill="none" stroke="${c.soft}" stroke-width="10"/><circle cx="46" cy="46" r="${r}" fill="none" stroke="${c.mark}" stroke-width="10" stroke-linecap="round" stroke-dasharray="${r1((C * v) / max)} ${r1(C)}" transform="rotate(-90 46 46)"/><text x="46" y="55" text-anchor="middle" font-family="Gabarito, sans-serif" font-weight="800" font-size="26" fill="${ink}">${v}<tspan font-family="Rethink Sans, sans-serif" font-size="14" fill="${c.ink}">/${max}</tspan></text>`)
}

function boxes(c, w, days) {
  const n = days.length
  const g = 6
  const bw = (w - g * (n - 1)) / n
  const h = 18
  return svg(w, h, days.map((d, i) => {
    const x = r1(i * (bw + g))
    if (d === 1) return `<rect x="${x}" y="0" width="${r1(bw)}" height="${h}" rx="6" fill="${c.mark}"/>`
    return `<rect x="${r1(x + 1.25)}" y="1.25" width="${r1(bw - 2.5)}" height="${h - 2.5}" rx="5" fill="none" stroke="${c.mark}" stroke-width="2.5"${d === 'today' ? ' stroke-dasharray="5 4"' : ''}/>`
  }).join(''))
}

function line(c, w, vals, { min = 1, max = 5 } = {}) {
  const h = 64
  const n = vals.length + 1
  const X = (i) => r1(7 + (i * (w - 14)) / (n - 1))
  const Y = (v) => r1(h - 9 - ((v - min) / (max - min)) * (h - 18))
  const mid = Y((min + max) / 2 + 0.3)
  return svg(w, h, `<line x1="0" x2="${r1(w)}" y1="${mid}" y2="${mid}" stroke="${c.mid}" stroke-width="1.5" stroke-dasharray="2 6"/><polyline points="${vals.map((v, i) => `${X(i)},${Y(v)}`).join(' ')}" fill="none" stroke="${c.mark}" stroke-width="3" stroke-linejoin="round" stroke-linecap="round"/>${vals.map((v, i) => `<circle cx="${X(i)}" cy="${Y(v)}" r="4.5" fill="${c.mark}"/>`).join('')}<circle cx="${X(n - 1)}" cy="${mid}" r="5" fill="${c.tint}" stroke="${c.mark}" stroke-width="2" stroke-dasharray="3 3"/>`)
}

function trend(c, w, vals) {
  const h = 52
  const lo = Math.min(...vals)
  const hi = Math.max(...vals)
  return svg(w, h, `<polyline points="${vals.map((v, i) => `${r1(2 + (i * (w - 4)) / (vals.length - 1))},${r1(h - 6 - ((v - lo) / (hi - lo)) * (h - 12))}`).join(' ')}" fill="none" stroke="${c.mark}" stroke-width="2.5" stroke-linejoin="round" stroke-linecap="round"/>`)
}

const split = (c, w, f) => svg(w, 12, `<rect x="0" y="0" width="${r1((w - 3) * f)}" height="12" rx="6" fill="${c.mark}"/><rect x="${r1((w - 3) * f + 3)}" y="0" width="${r1((w - 3) * (1 - f))}" height="12" rx="6" fill="${c.mid}"/>`)

function steps(c, w, done, n) {
  const g = 5
  const bw = (w - g * (n - 1)) / n
  return svg(w, 14, Array.from({ length: n }, (_, i) => `<rect x="${r1(i * (bw + g))}" y="0" width="${r1(bw)}" height="14" rx="5" fill="${i < done ? c.mark : c.soft}"/>`).join(''))
}

function tile(c, { title, meta, value, unit, body = '', cap }) {
  return `<div class="eb-tile" style="--tint:${c.tint};--lk:${c.ink}"><div class="eb-hd"><span class="eb-tt">${title}</span>${meta ? `<span class="eb-mt">${meta}</span>` : ''}</div>${value ? `<div class="eb-val"><span class="eb-d eb-num">${value}</span>${unit ? `<span class="eb-un">${unit}</span>` : ''}</div>` : ''}<div class="eb-body">${body}</div>${cap ? `<div class="eb-cap">${cap}</div>` : ''}</div>`
}

// The sample week's trackers as the landing's board reads them on its Sunday
// evening. P is a theme's palette (below), w a tile's inner width.
const WEIGHT = [72.3, 72.1, 72.2, 72.0, 72.1, 71.9, 72.0, 71.8, 71.9, 71.7, 71.6, 71.6, 71.5, 71.4]
const TILES = {
  run: (P, w) => tile(P.brick, { title: 'Run', value: '14.1', unit: 'of 20 km', body: bars(P.brick, w, [0, 0, 0, 8, 0, 6.1, 'today']) }),
  water: (P) => tile(P.slate, { title: 'Water', body: ring(P.slate, P.ink, 5, 8) }),
  stretch: (P, w) => tile(P.moss, { title: 'Stretch', value: '5', unit: 'days running', body: boxes(P.moss, w, [0, 1, 1, 1, 1, 1, 'today']) }),
  mood: (P, w) => tile(P.plum, { title: 'Mood', meta: 'Average 3.3', body: line(P.plum, w, [3, 4, 2, 3, 4, 4]) }),
  reading: (P, w) => tile(P.mustard, { title: 'Reading', value: '4h 31m', body: split(P.mustard, w, 0.59), cap: 'Fiction 59%' }),
  kitchen: (P, w) => tile(P.kraft, { title: 'Kitchen reno', value: '5 of 9', body: steps(P.kraft, w, 5, 9), cap: 'Next: Splashback' }),
  weight: (P, w) => tile(P.grey, { title: 'Weight', meta: '\u22120.9 kg', value: '71.4', unit: 'kg', body: trend(P.grey, w, WEIGHT) }),
  garden: (P) => tile(P.mustard, { title: 'Garden log', body: '<p class="eb-q">\u201CGarlic in, bed three. Mulched with the last of the straw.\u201D</p>', cap: 'Thursday' }),
  meditate: (P, w) => tile(P.moss, { title: 'Meditate', value: '14', unit: 'days running', body: boxes(P.moss, w, [1, 1, 1, 1, 1, 1, 1]) }),
  strength: (P, w) => tile(P.kraft, { title: 'Strength', value: '2', unit: 'of 3 this week', body: boxes(P.kraft, w, [1, 0, 0, 1, 0, 0, 'today']) }),
}

const HEAD = 'Track anything<br>in your life,<br>alone or<br>with friends.'
const SITE = 'ethogram.app'

const glyph = (inner) => `<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">${inner}</svg>`
const GLYPHS = {
  water: glyph('<path d="M12 3.5c3 3.8 6 7.2 6 10.5a6 6 0 0 1-12 0c0-3.3 3-6.7 6-10.5z"/>'),
  mood: glyph('<circle cx="12" cy="12" r="8.5"/><path d="M8.6 14.2c.9 1.2 2 1.8 3.4 1.8s2.5-.6 3.4-1.8"/><path d="M9.2 9.6h.01M14.8 9.6h.01" stroke-width="2.6"/>'),
  stretch: glyph('<circle cx="12" cy="5.5" r="1.8"/><path d="M5 9.5l7 1.5 7-1.5M12 11v4l-3 5M12 15l3 5"/>'),
  run: glyph('<circle cx="6" cy="18" r="2.2"/><circle cx="18" cy="6" r="2.2"/><path d="M8.2 18H15a3 3 0 0 0 0-6H9a3 3 0 0 1 0-6h6.8"/>'),
}

/**
 * The banners and the stylesheet they share.
 *
 *   tokens   scripts/icons/lib.mjs#readTokens(): light(name) and dark(name)
 *   paints   the mark's paints (lib.mjs#markPaints().paints)
 *
 * Returns { css, banners: [{ key, name, html }] }; each html is one
 * 1500 by 500 box.
 */
export function buildBanners({ light, dark }, paints) {
  const palette = (read) => ({
    ink: read('ink'),
    ...Object.fromEntries(LABELS.map((id) => [id, Object.fromEntries(ROLES.map((role) => [role, read(`${id}-${role}`)]))])),
  })
  const LIGHT = palette(light)
  const DARK = palette(dark)
  const INK = light('checkin') // the one dark surface in light: the hero, the check-in
  const ON_INK = light('checkin-ink')
  const ON_INK_DIM = light('checkin-dim')
  const DIM = light('dim')
  const WHITE = light('white')

  const css = `
.eb{position:relative;width:${BANNER_WIDTH}px;height:${BANNER_HEIGHT}px;overflow:hidden;font-family:'Rethink Sans',ui-sans-serif,system-ui,sans-serif;color:${LIGHT.ink};-webkit-font-smoothing:antialiased}
.eb *{box-sizing:border-box;margin:0;padding:0}
.eb svg{display:block}
.eb-d{font-family:'Gabarito','Rethink Sans',sans-serif;font-weight:800;letter-spacing:-.02em}
.eb-site{font-size:20px;line-height:24px;font-weight:700;color:${ON_INK_DIM}}
.eb-tile{position:relative;border-radius:26px;padding:18px 20px;background:var(--tint);display:flex;flex-direction:column;min-width:0}
.eb-hd{display:flex;align-items:baseline;justify-content:space-between;gap:8px;white-space:nowrap}
.eb-tt{font-size:18px;line-height:24px;font-weight:800}
.eb-mt{font-size:15px;line-height:20px;font-weight:700;color:var(--lk)}
.eb-val{margin-top:2px;display:flex;align-items:baseline;column-gap:6px;white-space:nowrap}
.eb-num{font-size:42px;line-height:44px}
.eb-un{font-size:16px;line-height:20px;font-weight:700;color:var(--lk)}
.eb-body{margin-top:auto}
.eb-cap{margin-top:8px;font-size:15px;line-height:20px;font-weight:700;color:var(--lk);white-space:nowrap}
.eb-q{font-size:16px;line-height:22px;font-weight:600;color:var(--lk)}
.eb-sh{position:absolute;inset:0;border-radius:44px;box-shadow:6px 16px 32px rgba(0,0,0,.5);transform-origin:50% 160%}
.eb-lg{display:grid;grid-template-columns:118px repeat(14,38px);gap:8px 7px;align-items:center;padding:36px 40px}
.eb-lg b{font-size:19px;line-height:24px;font-weight:800;color:${LIGHT.ink}}
.eb-lg i{font-style:normal;font-size:14px;line-height:24px;font-weight:800;color:${DIM};text-align:center}
.eb-lg u{display:block;width:38px;height:38px;border-radius:12px;background:${paints.cell}}
.eb-lg u.t{background:none;border:2.5px dashed ${light('line-dash')}}
.eb-ck{position:absolute;top:60px;width:336px;height:480px;border-radius:36px;padding:24px 26px;color:${WHITE};box-shadow:${light('shadow-card')};transform-origin:50% 0}
.eb-ckh{display:flex;align-items:center;gap:12px;font-size:19px;line-height:24px;font-weight:700}
.eb-ckg{width:44px;height:44px;border-radius:50%;background:${light('on-solid-wash')};display:flex;align-items:center;justify-content:center}
.eb-ckq{margin-top:20px;font-size:36px;line-height:40px}
.eb-ckn{margin-top:10px;font-size:16px;line-height:22px;font-weight:500;color:rgba(255,255,255,.88)}
.eb-ckc{position:absolute;left:26px;right:26px;top:262px}
.eb-gl{background:rgba(255,255,255,.16);border-radius:18px}
`

  // 1. Board: the landing page as a strip, the headline's tile and eight of
  // the sample week's.
  function board() {
    const order = ['run', 'water', 'stretch', 'mood', 'reading', 'kitchen', 'weight', 'garden']
    return `<div class="eb" style="background:${light('canvas')}"><div style="position:absolute;left:36px;top:36px;width:500px;height:428px;border-radius:30px;background:${INK};color:${ON_INK};padding:40px 38px"><div class="eb-site">${SITE}</div><div class="eb-d" style="margin-top:14px;font-size:50px;line-height:52px">${HEAD}</div></div><div style="position:absolute;left:548px;top:36px;display:grid;grid-template-columns:repeat(4,220px);grid-auto-rows:208px;gap:12px">${order.map((k) => TILES[k](LIGHT, 180)).join('')}</div></div>`
  }

  // 2. Sheet: the mark's sheet as two weeks, a row a tracker, a cell a day,
  // on the mark's two sheets of paper.
  function sheet() {
    const all = (skip = []) => Array.from({ length: 14 }, (_, i) => (skip.includes(i) ? 0 : 1))
    const on = (list) => Array.from({ length: 14 }, (_, i) => (list.includes(i) ? 1 : 0))
    const today = (days) => [...days.slice(0, 13), 'today']
    const rows = [
      ['Run', paints.brick, today(on([1, 3, 5, 10, 12]))],
      ['Reading', paints.mustard, on([0, 1, 3, 4, 6, 7, 9, 10, 12, 13])],
      ['Stretch', paints.moss, today(all([3, 7]))],
      ['Water', paints.slate, all()],
      ['Mood', paints.plum, today(all())],
    ]
    const grid = `<span></span>${'MTWTFSSMTWTFSS'.split('').map((d) => `<i>${d}</i>`).join('')}${rows.map(([name, col, days]) => `<b>${name}</b>${days.map((d) => (d === 'today' ? '<u class="t"></u>' : d ? `<u style="background:${col}"></u>` : '<u></u>')).join('')}`).join('')}`
    return `<div class="eb" style="background:${INK};color:${ON_INK}"><div style="position:absolute;left:88px;top:68px"><div class="eb-site">${SITE}</div><div class="eb-d" style="margin-top:14px;font-size:52px;line-height:54px">${HEAD}</div></div><div style="position:absolute;left:600px;top:86px;width:832px;height:334px"><div class="eb-sh" style="background:${paints.paperFar};transform:rotate(6deg)"></div><div class="eb-sh" style="background:${paints.paper};transform:rotate(1deg)"></div><div class="eb-sh eb-lg" style="background:${paints.sheet};transform:rotate(-4deg)">${grid}</div></div></div>`
  }

  // 3. Cards: four questions from the sample's evening check-in.
  function card(x, deg, col, g, name, q, note, controls) {
    return `<div class="eb-ck" style="left:${x}px;background:${col};transform:rotate(${deg}deg)"><div class="eb-ckh"><span class="eb-ckg">${GLYPHS[g]}</span>${name}</div><div class="eb-d eb-ckq">${q}</div>${note ? `<div class="eb-ckn">${note}</div>` : ''}<div class="eb-ckc">${controls}</div></div>`
  }
  function cards() {
    const btn = (t, solid) => `<div class="eb-d${solid ? '' : ' eb-gl'}" style="height:60px;border-radius:20px;display:flex;align-items:center;justify-content:center;font-size:21px;letter-spacing:0;${solid ? `background:${WHITE};color:${INK}` : ''}">${t}</div>`
    const round = (plus) => `<div class="eb-gl" style="width:64px;height:64px;border-radius:50%;display:flex;align-items:center;justify-content:center"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round"><path d="M5 12h14${plus ? 'M12 5v14' : ''}"/></svg></div>`
    const water = `<div style="display:flex;align-items:center;justify-content:space-between">${round(false)}<div style="text-align:center"><div class="eb-d" style="font-size:84px;line-height:80px">5</div><div style="font-size:16px;line-height:22px;font-weight:700;color:rgba(255,255,255,.88)">glasses</div></div>${round(true)}</div>`
    const mood = `<div style="display:grid;grid-template-columns:repeat(5,1fr);gap:7px">${['Awful', 'Low', 'Okay', 'Good', 'Great'].map((w, i) => `<div class="eb-gl" style="height:128px;padding:12px 0;display:flex;flex-direction:column;align-items:center;justify-content:space-between"><span class="eb-d" style="font-size:26px;line-height:28px">${i + 1}</span><span style="font-size:13px;line-height:16px;font-weight:700">${w}</span></div>`).join('')}</div>`
    const stretch = `<div style="display:grid;gap:10px">${btn('Yes', true)}${btn('No, not today', false)}</div>`
    const run = `<div style="display:grid;gap:10px"><div class="eb-gl" style="height:84px;border-radius:20px;display:flex;align-items:baseline;justify-content:center;gap:8px;padding-top:14px"><span class="eb-d" style="font-size:56px;line-height:56px">6.1</span><span style="font-size:18px;font-weight:700;color:rgba(255,255,255,.88)">km</span></div><div style="display:grid;grid-template-columns:1fr 1fr;gap:10px">${btn('5 km', false)}${btn('10 km', false)}</div></div>`
    return `<div class="eb" style="background:${INK}">${card(48, -3, LIGHT.slate.solid, 'water', 'Water', 'How many glasses of water today?', '', water)}${card(404, 2, LIGHT.plum.solid, 'mood', 'Mood', 'How was today, overall?', 'Tap an answer to log it and move on.', mood)}${card(760, -2, LIGHT.moss.solid, 'stretch', 'Stretch', 'Did you stretch today?', 'Tap to log it.', stretch)}${card(1116, 3, LIGHT.brick.solid, 'run', 'Run', 'How far did you run?', '', run)}</div>`
  }

  // 4. Tiles: the board alone, dark, set at the mark's tilt. No words.
  function wall() {
    const seq = ['kitchen', 'run', 'stretch', 'water', 'reading', 'strength', 'mood', 'meditate', 'weight', 'garden']
    let out = ''
    for (let r = 0; r < 4; r++) for (let c = 0; c < 7; c++) out += TILES[seq[(c + 3 * r + 1) % seq.length]](DARK, 196)
    return `<div class="eb" style="background:${dark('canvas')};color:${DARK.ink}"><div style="position:absolute;left:50%;top:50%;width:1724px;height:820px;margin:-410px 0 0 -862px;transform:rotate(-8deg);display:grid;grid-template-columns:repeat(7,236px);grid-auto-rows:196px;gap:12px">${out}</div></div>`
  }

  // 5. Wordmark: the mark's E in its cells, then the rest of the name.
  function wordmark() {
    const s = 30
    const g = 5
    const left = Math.min(...MARK_CELLS.map((c) => c.x))
    const top = Math.min(...MARK_CELLS.map((c) => c.y))
    const pitch = MARK_CELLS.find((c) => c.x > left).x - left
    const e = MARK_CELLS.filter((c) => c.paint !== 'cell')
      .map((c) => `<rect x="${((c.x - left) / pitch) * (s + g)}" y="${((c.y - top) / pitch) * (s + g)}" width="${s}" height="${s}" rx="8.5" fill="${paints[c.paint]}"/>`)
      .join('')
    return `<div class="eb" style="background:${light('canvas')}"><div style="position:absolute;left:0;right:0;top:128px;padding-left:120px;display:flex;flex-direction:column;align-items:center"><div style="display:flex;align-items:baseline;gap:13px"><svg width="100" height="170" viewBox="0 0 100 170">${e}</svg><span class="eb-d" style="font-size:200px;line-height:200px">thogram</span></div><div style="margin-top:6px;font-size:30px;line-height:36px;font-weight:600;color:${DIM}">Check in once or twice a day. Track anything.</div></div></div>`
  }

  return {
    css,
    banners: [
      { key: 'board', name: 'Board', html: board() },
      { key: 'sheet', name: 'Sheet', html: sheet() },
      { key: 'cards', name: 'Cards', html: cards() },
      { key: 'tiles', name: 'Tiles', html: wall() },
      { key: 'wordmark', name: 'Wordmark', html: wordmark() },
    ],
  }
}
