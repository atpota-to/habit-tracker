// The kinds a new challenge sets up with New tracker's own editors (D-57): a
// rating, a workout, a form, a project, Books, Films, Coffee and what another app
// counts. Each is a New tracker draft (utils/trackerDraft.js) kept in the
// challenge's (`draft.make`), less what is a tracker's own and not everyone's:
// its name, its emoji, its colour, its goal, who can see it, its question.
// What the draft makes reads as a tracker of yours does
// (utils/groups.js#draftSource), so its template, its words and how it can be
// won come from the one place.
//
// Apart from groups.js, which the challenge's page and Home load, since New
// tracker's drafts are only needed where a challenge is made. Pure
// (architecture rule 10); scripts/check-groups.mjs asserts it.
import { scratchKind } from './groups.js'
import { isHeartKey } from './healthData.js'
import { EMPTY_DRAFT, buildFields } from './trackerDraft.js'
import { createBlocker, kindOf, pickKind, setWorkoutColumn } from './trackerForm.js'

/** A fresh draft for a kind with a setup of its own (a workout's asks its sport next); null for a simple one. */
export function makeFor(kindId) {
  return scratchKind(kindId)?.own ? pickKind(EMPTY_DRAFT, kindId) : null
}

/**
 * That draft after an edit (`next`, from `make`). A workout whose sport was
 * just picked starts without its heart rate column, which a tracker of your
 * own starts with: a challenge never turns that on for everyone by itself
 * (D-35). Ticking it puts it back.
 */
export function editedMake(make, next) {
  if (!next || next === make || kindOf(next) !== 'workout') return next
  if ((next.config?.sport || null) === (make?.config?.sport || null)) return next
  return (next.config?.fields || []).filter((f) => isHeartKey(f?.key)).reduce((d, f) => setWorkoutColumn(d, f.key, false, { create: true }), next)
}

/** What that draft still lacks, as a sentence ("Pick a sport."), or ''. */
export function makeProblem(make) {
  if (!make) return ''
  // A name is the challenge's, and its emoji is optional here.
  const why = createBlocker({ ...make, name: 'It' }, { goal: false, emoji: false })
  if (why) return `${why.replace(/ to continue$/, '')}.`
  if (make.substrate === 'project' && !(make.config?.milestones || []).some((m) => String(m?.title || '').trim())) return 'Add a step.'
  return ''
}

/** What it makes, as a tracker (`{ substrate, value }`, no address); null while something is missing. */
export function builtFrom(make, { now = new Date(), system } = {}) {
  if (!make || makeProblem(make)) return null
  return { substrate: make.substrate, value: buildFields({ ...make, name: make.name || '', goal: null }, { now, ...(system ? { system } : {}) }) }
}
