// Which Bluesky app things open in (D-72): the account's pick, and every word
// of the list, its setting and the controls that lead to either.
//
// A target is what is being opened:
//   { kind: 'profile', did, handle }          someone's profile
//   { kind: 'post', uri, handle }             a post, by its at-uri
//   { kind: 'compose', text }                 a post still to be written
// Its address in an app is utils/bskyLinks.js's, the one file that loads the
// catalogue: nothing here does, so the shell can read these.
//
// PURE: no React, no store, no network. Asserted by scripts/check-bsky-apps.mjs.
import { BSKY_APPS } from '../constants/bskyApps.js'
import { mentionName, postableMentions } from './shareCompose.js'

/** The setting's other value: the list each time. What no pick reads as. */
export const ASK_EACH_TIME = 'ask'

/** An app the list has, by id, else null. */
export const bskyApp = (id) => BSKY_APPS.find((a) => a.id === id) || null

/**
 * The app the account opens things in, or null for the list each time: no
 * pick, and a pick the list no longer has (an app taken off it).
 */
export const bskyAppOf = (settings) => bskyApp(settings?.bskyApp)?.id || null

/** May `value` be saved as the setting? */
export const isBskyAppChoice = (value) => value === ASK_EACH_TIME || !!bskyApp(value)

/* ---- the setting ---- */

export const BSKY_APP_ROW = 'Bluesky app'
export const BSKY_APP_SHEET_WORDS = 'Where Bluesky profiles and posts open.'
/** The row's value: "Anisota", or "Ask each time". */
export const bskyAppWord = (id) => bskyApp(id)?.name || 'Ask each time'
export const bskyAppChoices = () => [{ value: ASK_EACH_TIME, title: 'Ask each time' }, ...BSKY_APPS.map((a) => ({ value: a.id, title: a.name }))]

/* ---- the controls ---- */

/** A profile's menu: "Open in Anisota" with a pick, else "Open on Bluesky", which asks. */
export const openWords = (id) => (bskyApp(id) ? `Open in ${bskyApp(id).name}` : 'Open on Bluesky')
/** The same, where a button's name lists what is behind it: "open in Anisota". */
export const openWordsInside = (id) => `o${openWords(id).slice(1)}`
/** The composer's way to another app. */
export const takeWords = (id) => (bskyApp(id) ? `Open in ${bskyApp(id).name}` : 'Open in another app')

/* ---- the list ---- */

/** The sheet's title, and under it what is being opened or, for a post still to be written, what happens to it. */
export function listWords(target) {
  if (target?.kind === 'compose') return { title: 'Write it in', description: 'Your words go too, and you post it there.' }
  if (target?.kind === 'post') return { title: 'Open in', description: 'The post you just made' }
  const who = String(target?.handle || '').replace(/^@/, '').trim()
  return { title: 'Open in', description: who ? `@${who}` : 'This profile' }
}
export const ALWAYS_WORDS = Object.freeze({ label: 'Always use the one I pick', description: 'You can change it in Settings.' })
/** A row's copy button, and what it says it did. */
export const copyWords = (name) => `Copy the ${name} link`
export const copiedWord = (name) => `${name} link`

/**
 * The words a post still to be written takes to another app, whose address
 * carries text alone: the message, the people it mentions, then the link,
 * unless the message has it already. The other app finds the people and draws
 * the link's card itself.
 */
export function takenText({ message = '', mentions = [], link = '' } = {}) {
  const words = String(message || '').trim()
  const people = postableMentions(mentions).map(mentionName).join(' ')
  const url = String(link || '').trim()
  return [words, people, url && !words.includes(url) ? url : ''].filter(Boolean).join('\n\n')
}
