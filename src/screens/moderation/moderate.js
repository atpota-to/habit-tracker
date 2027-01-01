// A moderator's choice, carried out, with its toast and Undo (D-65;
// docs/MODERATION.md §4). The one way every moderator control acts: the
// menus' items, the confirm sheet, a taken-down page's button and the
// Moderation page.
//
// Over the network, never the outbox: a moderator's action either landed on
// the server or didn't, and the toast says which. The person isn't told.
import { applyChoice, liftAction } from '../../state/moderationStore.js'
import { pushToast } from '../../state/toastStore.js'
import { alreadyWords, doneWords, moderationFailure } from '../../utils/moderator.js'

const online = () => typeof navigator === 'undefined' || navigator.onLine !== false
const fail = (error) => pushToast(moderationFailure(error, { online: online() }), 'error')

const subjectOf = (action) => (action.uri ? { type: action.type, did: action.did, uri: action.uri } : { type: 'account', did: action.did })

/**
 * Do `choice` (utils/moderator.js#moderatorChoices) to `target` as `mod`
 * (hooks/useModerator.js). Says what happened, with Undo: an action's Undo
 * lifts it and puts its reports back; a lift's Undo does it again.
 * → true when it went through.
 */
export async function runChoice(mod, choice, target, { undo = true } = {}) {
  if (!mod?.moderator || !choice) return false
  const res = await applyChoice(mod.client, mod.did, choice, target)
  if (!res.ok) {
    fail(res.error)
    return false
  }
  const action = res.action
  const again = choice.lift != null
  // Done already, by another moderator or from another tab: this press did
  // nothing, so its toast has no Undo (an Undo would lift THEIR action).
  if (res.already) {
    pushToast(alreadyWords(choice.key, action, target), 'info')
    return true
  }
  const label = doneWords(choice.key, target)
  if (!undo || !action) {
    pushToast(label, 'info')
    return true
  }
  pushToast(label, 'info', 8000, {
    label: 'Undo',
    onAction: async () => {
      const back = again
        ? await applyChoice(mod.client, mod.did, { action: action.action }, subjectOf(action))
        : await liftAction(mod.client, mod.did, action.id, { reopen: true })
      if (!back.ok) fail(back.error)
    },
  })
  return true
}

/** Undo a standing action from a list of them (the Moderation page). → true when it went through. */
export async function runLift(mod, action, person) {
  const key = { hide: 'show', limit: 'unlimit', stop: 'unstop' }[action?.action]
  if (!key) return false
  return runChoice(mod, { key, lift: action.id }, { ...subjectOf(action), handle: person?.handle, name: person?.name })
}

/** Dismiss the open reports about `target`, which hides nothing. */
export function runDismiss(mod, target) {
  return runChoice(mod, { key: 'dismiss', action: 'dismiss' }, target)
}
