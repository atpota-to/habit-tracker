// An invite's address (D-77): who is inviting, and what to, if to anything in
// particular. Pure, and imports nothing: the boot (main.jsx, through
// services/referralService.js), the Invite sheet and the link previews
// (utils/pagePreview.js, at the edge) all read it.
//
//   /invite/<handle>                          to the app
//   /invite/<handle>/challenge/<did>/<rkey>   to a public challenge
//   /invite/<handle>/group/<handle or DID>    to an Atmosphere Group
//
// It is an address of its own, not a page's with `?ref=` on it, because each
// has a card of its own: a link reader is shown who is inviting you and to
// what. A person never stays on it: the app keeps who invited them and goes to
// `path`. Links made before (`/?ref=<handle>`) still count.

export const INVITE_ROOT = '/invite'

const clean = (who) => String(who || '').trim().replace(/^@/, '')
// A DID keeps its colons, which an address may hold: the link is read by people.
const segment = (s) => encodeURIComponent(s).replace(/%3A/gi, ':')
const decoded = (s) => {
  try {
    return decodeURIComponent(s)
  } catch {
    return ''
  }
}
// A handle or a DID, and nothing that could be another part of an address.
const isActor = (s) => /^(did:[a-z0-9]+:[A-Za-z0-9._:%-]+|[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+)$/.test(s)
const isRkey = (s) => /^[A-Za-z0-9._~:-]{1,512}$/.test(s)

/** `to` as it may be linked: `{ kind: 'challenge', actor, rkey }` or `{ kind: 'group', actor }`, else null (the app). */
function cleanTo(to) {
  const actor = clean(to?.actor)
  if (!isActor(actor)) return null
  if (to.kind === 'challenge') return isRkey(String(to.rkey || '')) ? { kind: 'challenge', actor, rkey: to.rkey } : null
  return to.kind === 'group' ? { kind: 'group', actor } : null
}

/** An invite's address, or null with nobody to credit. */
export function invitePath({ ref, to = null } = {}) {
  const who = clean(ref)
  if (!isActor(who)) return null
  const t = cleanTo(to)
  const tail = !t ? [] : t.kind === 'challenge' ? ['challenge', t.actor, t.rkey] : ['group', t.actor]
  return [INVITE_ROOT, segment(who), ...tail.map(segment)].join('/')
}

/** Where an invite opens. */
export function inviteOpens(to) {
  const t = cleanTo(to)
  if (!t) return '/'
  return t.kind === 'challenge' ? `/challenge/${segment(t.actor)}/${segment(t.rkey)}` : `/friends/groups?group=${segment(t.actor)}`
}

/**
 * An address as an invite: `{ ref, to, path }`, or null when it isn't one. A
 * part after the name that reads as nothing is left out: the invite is then to
 * the app.
 */
export function readInvitePath(pathname) {
  const segs = String(pathname || '').split(/[?#]/)[0].replace(/^\/+|\/+$/g, '').split('/')
  if (segs[0] !== INVITE_ROOT.slice(1) || segs.length < 2) return null
  const [ref, kind, actor, rkey] = segs.slice(1).map(decoded)
  if (!isActor(clean(ref))) return null
  const to = cleanTo({ kind, actor, rkey })
  return { ref: clean(ref), to, path: inviteOpens(to) }
}
