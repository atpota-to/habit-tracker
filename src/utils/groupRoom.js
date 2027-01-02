// Who may start an Atmosphere Group on the app's own host, as New group says
// it (D-73, docs/GROUPS.md "Who may start a group"). The rule and its numbers
// are the server's (backend/lib/group-room.js), asked each time the form opens
// and never kept: this only reads its answer and words it. Pure; asserted by
// scripts/check-atgroups.mjs.

const count = (n) => (Number.isInteger(n) && n >= 0 ? n : null)

/**
 * The server's answer as the screens may go by it, or null for one that says
 * nothing (an older backend, a failed read). Null never means no: the form
 * stays, and the server answers for itself when a group is started.
 */
export function cleanRoom(raw) {
  if (!raw || typeof raw !== 'object' || typeof raw.may !== 'boolean') return null
  if (raw.may) return { may: true }
  return {
    may: false,
    reason: typeof raw.reason === 'string' ? raw.reason : null,
    days: count(raw.days) ?? 0,
    daysNeeded: count(raw.daysNeeded) ?? 0,
    groups: count(raw.groups) ?? 0,
    most: count(raw.most) ?? 0,
    supporter: raw.supporter === true,
    supporterMost: count(raw.supporterMost),
  }
}

const days = (n) => `${n} ${n === 1 ? 'day' : 'days'}`

/**
 * What New group shows in place of its form, or null where the form shows:
 * `{ line, notes, progress, support }`. `progress` is `{ value, max, words }`
 * on the way to the days it takes; `support` whether supporting the app would
 * help, so its button is offered. `hasPrivate`: they keep trackers in a space,
 * whose logs the server never hears of.
 */
export function roomView(room, { hasPrivate = false } = {}) {
  if (!room || room.may) return null
  const { reason, most, supporter, supporterMost } = room
  const more = !supporter && supporterMost > most
  if (reason === 'days' && room.daysNeeded > 0) {
    return {
      line: `You can start a group once you’ve logged on ${room.daysNeeded === 1 ? 'a day' : `${room.daysNeeded} different days`}.`,
      notes: [
        hasPrivate ? 'Logs in a private space don’t count toward it.' : '',
        supporterMost > 0 ? `Supporters don’t wait, and can have ${supporterMost === 1 ? 'one group' : `${supporterMost} groups`} at a time.` : '',
      ].filter(Boolean),
      progress: { value: room.days, max: room.daysNeeded, words: `${room.days} of ${days(room.daysNeeded)}` },
      support: supporterMost > 0,
    }
  }
  if (reason === 'full' && !most) {
    return { line: more ? 'Starting a group here is for supporters.' : 'You can’t start a group here.', notes: [], progress: null, support: more }
  }
  if (reason === 'full') {
    return {
      line: `You’ve started ${room.groups === 1 ? 'a group' : `${room.groups} groups`}, and ${most === 1 ? 'one' : most} is the most you can have at a time. Deleting ${room.groups === 1 ? 'it' : 'one'} makes room.`,
      notes: more ? [`Supporters can have ${supporterMost}.`] : [],
      progress: null,
      support: more,
    }
  }
  return { line: 'You can’t start a group here.', notes: [], progress: null, support: false }
}

/** What support adds where groups can be started, for the Support sheet: how many at a time, or null. */
export function supporterGroups(raw) {
  const most = count(raw?.supporters)
  return most && most > (count(raw?.free) ?? 0) ? most : null
}
