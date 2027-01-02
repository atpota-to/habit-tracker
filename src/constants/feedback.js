// Feedback (D-61): where the app's feedback board lives and the names of the
// records it is made of.
//
// The records are userinput.app's shared lexicons (`app.userinput.*`), not
// ours: a board is a "space" record in its owner's repo, and everything said
// about it is a record in the repo of whoever said it, naming the space or
// the discussion it is about. So nothing here is published by this app, no
// server of ours keeps any of it, and another app that reads the same
// lexicons shows the same board.
//
// Plain values only, and nothing imported but the index's address (which
// trackers ask too, D-69): the check scripts and the preview harness import
// this file by a relative path.
import { LINK_INDEX_URL } from './links.js'

// A build's own settings (Vite's; absent in Node, where the checks run).
const env = (typeof import.meta !== 'undefined' && import.meta.env) || {}
const didOr = (value, fallback) => (/^did:[a-z]+:[A-Za-z0-9._:%-]+$/.test(String(value || '')) ? String(value) : fallback)

/**
 * The account the board belongs to: ethogram.app. A build's
 * VITE_FEEDBACK_OWNER_DID wins (a staging deployment with a board of its
 * own; the preview harness, whose sample account then owns the board).
 */
export const FEEDBACK_OWNER_DID = didOr(env.VITE_FEEDBACK_OWNER_DID, 'did:plc:t6nrcpfchakxdkz7zzeahgkd')

/** The collections, by what each is. Always go through the keys. */
export const USERINPUT = Object.freeze({
  space: 'app.userinput.space',
  discussion: 'app.userinput.discussion',
  reply: 'app.userinput.reply',
  upvote: 'app.userinput.upvote',
  status: 'app.userinput.status',
  member: 'app.userinput.member',
  pin: 'app.userinput.pin',
  hide: 'app.userinput.hide',
  lock: 'app.userinput.lock',
})

// The board's record key: the record the owner made at userinput.app. The app
// reads it from the owner's repo, and where there is none there, the owner's
// Set up feedback writes one at this key. A TID, as the lexicon asks.
export const FEEDBACK_SPACE_RKEY = '3n63bh3nzgg2q'
export const FEEDBACK_SPACE_URI = `at://${FEEDBACK_OWNER_DID}/${USERINPUT.space}/${FEEDBACK_SPACE_RKEY}`

// What each kind of person writes. Sign-in asks for none of them
// (backend/lib/scopes.js#INTEGRATIONS): the account's server is asked the
// first time one is needed, for the whole of that person's list at once.
export const FEEDBACK_WRITES = Object.freeze({
  everyone: Object.freeze([USERINPUT.discussion, USERINPUT.reply, USERINPUT.upvote]),
  moderator: Object.freeze([USERINPUT.status, USERINPUT.pin, USERINPUT.hide, USERINPUT.lock]),
  owner: Object.freeze([USERINPUT.space, USERINPUT.member]),
})

// The two public services the board is read through (microcosm.blue). An
// index of which records link to which: the discussions of a space, the
// replies and votes of a discussion. And a cache that answers for a record
// in anyone's repo. Named here and in services/feedbackService.js only; the
// privacy policy names both (constants/legal.js).
export const FEEDBACK_INDEX_URL = LINK_INDEX_URL
export const FEEDBACK_RECORDS_URL = 'https://slingshot.microcosm.blue'

// The board as its owner's first visit writes it. The kinds are the space's
// own `tags`, read back from the record, so a change made there (here or in
// another app) is what the form offers.
export const FEEDBACK_SPACE_DEFAULTS = Object.freeze({
  name: 'Ethogram',
  description: 'Bugs, suggestions and questions about Ethogram.',
  tags: Object.freeze([
    Object.freeze({ value: 'bug', label: 'Bug' }),
    Object.freeze({ value: 'suggestion', label: 'Suggestion' }),
    Object.freeze({ value: 'question', label: 'Question' }),
  ]),
})

// The lexicon's limits, in characters a person would count (graphemes).
export const FEEDBACK_LIMITS = Object.freeze({ title: 300, body: 10000, note: 1500 })

/** How many discussions a page of the board reads. */
export const FEEDBACK_PAGE = 50
