// Making a private group, step by step (plan P6.10; data-map §2.20). A
// group is several NET writes in a row: the space itself, then its name (the
// descriptor record, docs/SPACES.md), then each person you picked. Any of
// them can fail, so a failure part way leaves a group that exists without
// its name, or without everyone in it. This runs the steps that are left
// and says exactly where it stopped, so New group can word what happened
// and finish the rest later with the same draft.
//
//   const r = await runGroupSteps(plan, resume, ops)
//   plan    { owner: did, members: [did], name }
//   resume  an earlier result to carry on from ({ uri, pending, named }), or null
//   ops     { createSpace() → uri, writeName(uri), putMember(uri, did) }
//   r       { uri, failed: null | 'space' | 'name' | 'members', pending: [did], named, error }
//
// The name goes first: a group that stopped part way still has its name, so
// it reads as itself (not "A private group") in your list while you finish
// it. You are never added: the authority of a space reads and writes it by
// being its authority, so the people are only the ones you picked.
//
// `uri` is null only when the space itself wasn't made (or its answer was
// lost: the caller lists the spaces again to tell, utils/spacesView.js
// #afterFailedCreate). `pending` is who isn't added yet, in order. Pure
// apart from the writes it is handed: no store, no network of its own
// (scripts/check-spaces.mjs drives it with fakes that fail on cue).

/** Everyone a new group adds, in order: each person you picked once, never you. */
export function groupMembersToAdd(owner, members = []) {
  const seen = new Set(owner ? [owner] : [])
  const out = []
  for (const d of members || []) {
    if (!d || seen.has(d)) continue
    seen.add(d)
    out.push(d)
  }
  return out
}

export async function runGroupSteps(plan = {}, resume = null, ops = {}) {
  let uri = resume?.uri || null
  let pending = resume ? groupMembersToAdd(plan.owner, resume.pending || []) : groupMembersToAdd(plan.owner, plan.members)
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
  if (!named && String(plan.name || '').trim()) {
    try {
      await ops.writeName(uri)
      named = true
    } catch (error) {
      return out('name', error)
    }
  }
  while (pending.length) {
    try {
      await ops.putMember(uri, pending[0])
    } catch (error) {
      return out('members', error)
    }
    pending = pending.slice(1)
  }
  return out(null)
}
