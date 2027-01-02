// moveTile(group, from, to): one of a group's tiles to another place in it
// (D-80), by a drag on the board or the two buttons in a tile's sheet. Each
// kind of group keeps its own order, and the move is written there: an area's
// in its members (and its private part), a check-in's in the order it asks, and
// the trackers in neither on the trackers themselves. Members a group holds but
// doesn't draw here (archived, a challenge, a tracker drawn under an earlier
// check-in) keep their slots. Written at once, offline too.
import { areaOrderOf, arrangeTrackers, checkinById, getTrackerState, setAreaMembers, updateCheckin } from '../../state/trackerStore.js'
import { moveMember } from '../../utils/folders.js'
import { movedTo } from '../../utils/trackerOrder.js'

export async function moveTile(group, from, to) {
  const drawn = group.trackers.map((t) => t.uri)
  if (group.kind === 'none') {
    const next = movedTo(drawn, from, to)
    return next === drawn ? undefined : arrangeTrackers(next, drawn[from])
  }
  const isDrawn = (uri) => drawn.includes(uri)
  if (group.kind === 'checkin') {
    const asks = checkinById(group.checkinId)?.trackers || []
    const next = moveMember(asks, from, to, isDrawn)
    return next === asks ? undefined : updateCheckin(group.checkinId, { trackers: next })
  }
  const folder = getTrackerState().folders.find((f) => f.uri === group.key)
  if (!folder) return undefined
  const order = areaOrderOf(folder)
  const next = moveMember(order, from, to, isDrawn)
  return next === order ? undefined : setAreaMembers(folder, next)
}

export default moveTile
