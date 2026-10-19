// Making a private group, step by step (plan P6.10; data-map §2.20). A
// group is several NET writes in a row: the space itself, then each person
// (you first), then its name (the descriptor record, docs/SPACES.md). Any of
// them can fail, so a failure part way leaves a group that exists without
// everyone in it, or without its name. This runs the steps that are left
// and says exactly where it stopped, so New group can word what happened
// and finish the rest later with the same draft.
//
//   const r = await runGroupSteps(plan, resume, ops)
//   plan    { owner: did, members: [did], name }
//   resume  an earlier result to carry on from ({ uri, pending, named }), or null
//   ops     { createSpace() → uri, putMember(uri, did), writeName(uri) }
//   r       { uri, failed: null | 'space' | 'members' | 'name', pending: [did], named, error }
//
// `uri` is null only when the space itself wasn't made (or its answer was
// lost: the caller lists the spaces again to tell, utils/spacesView.js
// #afterFailedCreate). `pending` is who isn't added yet, in order, yours
// first when it stopped there. Pure apart from the writes it is handed: no
// store, no network of its own (scripts/check-spaces.mjs drives it with
// fakes that fail on cue).

/** Everyone a new group adds, in order: you, then each person once. */
export function groupMembersToAdd(owner, members = []) {
  const seen = new Set()
  const out = []
  for (const d of [owner, ...(members || [])]) {
    if (!d || seen.has(d)) continue
    seen.add(d)
    out.push(d)
  }
  return out
}

export async function runGroupSteps(plan = {}, resume = null, ops = {}) {
  let uri = resume?.uri || null
  let pending = resume ? [...(resume.pending || [])] : groupMembersToAdd(plan.owner, plan.members)
  let named = !!resume?.named
  const out = (failed, error = null) => ({ uri, failed, pending: [...pending], named, error })

  if (!uri) {
    try {
      uri = (await ops.createSpace()) || null
    } catch (error) {
      return out('space', error)
    }
    if (!uri) return out('space')
  }
  while (pending.length) {
    try {
      await ops.putMember(uri, pending[0])
    } catch (error) {
      return out('members', error)
    }
    pending = pending.slice(1)
  }
  if (!named && String(plan.name || '').trim()) {
    try {
      await ops.writeName(uri)
      named = true
    } catch (error) {
      return out('name', error)
    }
  }
  return out(null)
}
