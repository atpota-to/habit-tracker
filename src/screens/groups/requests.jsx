// The people waiting to join an Atmosphere Group as rows, for its page (a few
// of them, over See all) and for the page of everyone waiting
// (GroupRequests.jsx), with their two answers.
//
//   const requests = useRequests({ groupDid, entry, may })
//     { list, failed, refused, retry }        list: null until they are read
//   const { rows, named } = useRequestRows(list)
//   <RequestRows rows={rows} groupDid={did} offline={offline} label="Waiting to join" />
//
// Several may be answered at once, each row busy until its own answer is in.
// An answered row goes, and its buttons with it: focus then moves to the next
// one's Let in, else the last one's, else the page (spec §8), unless it has
// moved on by itself. Answering is NET (the store toasts its failures):
// offline the buttons stay in reach and say why (architecture rule 8).
import { useEffect, useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Avatar, Button, ListRow } from '../../ui'
import { profilePath } from '../../app/nav.js'
import { admit, deny, loadRequests } from '../../state/groupStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useSteps } from '../../hooks/useSteps.js'
import { requestRow } from '../../utils/groupMembers.js'
import g from './GroupPage.module.css'
import a from './AtGroupPage.module.css'

export const LOADING_REQUESTS = 'Loading requests to join'
export const NOBODY_WAITING = 'Nobody is waiting to join'
export const ANSWER_NEEDS_NET = 'Answering a request needs a connection.'

/** Who is waiting, read where nothing is held of it yet and this person may let people in (`may`). */
export function useRequests({ groupDid, entry, may = true }) {
  const list = entry?.requests || null
  const state = entry?.requestsState
  useEffect(() => {
    if (may && groupDid && !list && state !== 'loading' && state !== 'refused') loadRequests(groupDid)
  }, [groupDid, may]) // eslint-disable-line react-hooks/exhaustive-deps
  return { list, failed: !list && state === 'error', refused: state === 'refused', retry: () => loadRequests(groupDid) }
}

const NONE = []
/** `named` is false until their names are in, so that nobody is drawn as "Someone" for a moment. */
export function useRequestRows(list) {
  const all = list || NONE
  const people = useProfiles(all.map((r) => r.member))
  const rows = useMemo(() => {
    const byDid = new Map(people.map((p) => [p.did, p]))
    return all.map((r) => requestRow(r, byDid.get(r.member)))
  }, [all, people])
  return { rows, named: !all.length || people.length > 0 }
}

const focusLost = () => !document.activeElement || document.activeElement === document.body

export function RequestRows({ rows, groupDid, offline, describedBy, label, labelledBy }) {
  const [drawn, last] = useSteps(rows.length)
  const [answering, setAnswering] = useState({}) // did: 'in' | 'out'
  const buttons = useRef(new Map())
  const answered = useRef(new Map()) // did: the rows as they were when it was answered

  useEffect(() => {
    if (!answered.current.size) return
    const here = new Set(rows.map((r) => r.did))
    for (const [did, was] of answered.current) {
      if (here.has(did)) continue
      answered.current.delete(did)
      const after = was.slice(was.findIndex((r) => r.did === did) + 1).find((r) => here.has(r.did))
      if (focusLost()) buttons.current.get((after || rows.at(-1))?.did)?.focus()
    }
  }, [rows])
  // The last one answered takes the list with it.
  useEffect(() => {
    const waiting = answered.current
    return () => {
      if (waiting.size && focusLost()) document.getElementById('main')?.focus({ preventScroll: true })
    }
  }, [])

  const answer = async (r, how) => {
    if (offline) return pushToast(ANSWER_NEEDS_NET, 'info')
    if (answering[r.did]) return
    setAnswering((now) => ({ ...now, [r.did]: how }))
    answered.current.set(r.did, rows)
    const done = await (how === 'in' ? admit : deny)(groupDid, r.did)
    if (done) pushToast(how === 'in' ? `${r.name} is in.` : `${r.name}’s request is turned down.`)
    else answered.current.delete(r.did)
    setAnswering(({ [r.did]: _, ...rest }) => rest)
  }

  return (
    <ul className={g.challenges} role="list" aria-label={label} aria-labelledby={labelledBy}>
      {rows.slice(0, drawn).map((r, i) => {
        const how = answering[r.did]
        const held = (mine) => (offline || (how && how !== mine) ? true : undefined)
        // The answers go under the request, so its message keeps the row's
        // width (the rail on desktop is narrow).
        return (
          <li key={r.did} ref={i === drawn - 1 ? last : undefined} className={g.challenge}>
            <ListRow
              as="div"
              title={r.name}
              subtitle={r.sub || undefined}
              leading={<Avatar name={r.displayName || r.handle || '?'} src={r.avatar || undefined} size={36} />}
              href={profilePath(r.did)}
              linkAs={Link}
            />
            <div className={a.requestButtons}>
              <Button
                ref={(el) => {
                  if (el) buttons.current.set(r.did, el)
                  else buttons.current.delete(r.did)
                }}
                size="sm"
                onClick={() => answer(r, 'in')}
                busy={how === 'in'}
                busyLabel="Letting in"
                aria-label={`Let in ${r.name}`}
                aria-disabled={held('in')}
                aria-describedby={describedBy}
              >
                Let in
              </Button>
              <Button
                variant="secondary"
                size="sm"
                onClick={() => answer(r, 'out')}
                busy={how === 'out'}
                busyLabel="Turning down"
                aria-label={`Turn down ${r.name}’s request`}
                aria-disabled={held('out')}
                aria-describedby={describedBy}
              >
                Turn down
              </Button>
            </div>
          </li>
        )
      })}
    </ul>
  )
}
