// "You follow them on Bluesky" on Friends (D-56; DD5's last rail card):
// people you follow on Bluesky who use this app and whom you don't follow
// here yet (hooks/useFriendsBluesky, which Friends calls once and hands to
// each piece here), and Follow all, which counts your Bluesky follows here
// (D-36: live, nothing copied) with one press, and stops with another.
//
//   BlueskyCard   desktop's rail: the first three, each with what they track
//                 ("Tracks climbing, sleep") and Follow; See all once there
//                 are more; Follow all at its foot
//   BlueskyRow    a phone, over the Following feed: one row under the
//                 card's title that names the first two and how many more,
//                 and opens the sheet
//   BlueskyNone   in a Following feed with nobody in it, and over All while it
//                 stands in for one (D-65): that none of the
//                 accounts you follow there is here so far, and the same
//                 switch, which then is about those who join
//   the sheet     all of them, then what Follow all does that its label
//                 can't say, and Follow all
//
// Nothing is drawn while there is nobody to show: the AppView unable to say
// who is here, your follows unread, or all of them followed here already
// (never a guess). Someone you follow from here stays listed for the visit,
// their button turned to Following, and so do the card and the row after
// Follow all: focus never falls out from under you.
import { useId, useState } from 'react'
import { Link } from 'react-router-dom'
import { Avatar, AvatarStack, Button, Card, List, ListRow, ResponsiveSheet } from '../../ui'
import { profilePath } from '../../app/nav.js'
import { seeAllLabel } from '../../utils/format.js'
import { BLUESKY_TITLE, FOLLOW_ALL_NOTE, SUGGEST_MAX, followAllWords, moreLine, namesLine, noneHereLine } from '../../utils/friendsBluesky.js'
import FollowButton from '../profile/FollowButton.jsx'
import { followAll } from './followAll.js'
import s from './Friends.module.css'

const nameOf = (p) => p.displayName || (p.handle ? `@${p.handle}` : 'An account')

/** Follow all, or Following all: the switch as a button, as Follow is. */
function FollowAll({ bluesky, none = false, size = 'sm', full = false, primary = false, describedBy }) {
  const [busy, setBusy] = useState(false)
  const on = !!bluesky.offer?.on
  const w = followAllWords({ on, none })
  const press = async () => {
    setBusy(true)
    await followAll(!on, bluesky.read)
    setBusy(false)
  }
  return (
    <Button variant={primary && !on ? 'primary' : 'secondary'} size={size} full={full} busy={busy} busyLabel="Saving" aria-label={w.name} aria-describedby={describedBy} onClick={press}>
      {w.label}
    </Button>
  )
}

function People({ people, onOpen, face = 36 }) {
  return (
    <List label="People you follow on Bluesky">
      {people.map((p) => {
        const name = nameOf(p)
        return (
          <ListRow
            key={p.did}
            title={name}
            subtitle={p.line || (p.displayName && p.handle ? `@${p.handle}` : undefined)}
            leading={<Avatar name={p.displayName || p.handle || ''} src={p.avatar || undefined} size={face} />}
            href={profilePath(p.did)}
            linkAs={Link}
            onClick={onOpen}
            chevron={false}
            className={s.railRow}
            trailing={<FollowButton did={p.did} name={name} size="sm" variant="secondary" />}
          />
        )
      })}
    </List>
  )
}

function BlueskySheet({ open, onClose, bluesky }) {
  const { offer, people } = bluesky
  if (!offer) return null
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={BLUESKY_TITLE}
      note={<p className={s.bskyNote}>{FOLLOW_ALL_NOTE}</p>}
      footer={<FollowAll bluesky={bluesky} size="lg" full primary />}
    >
      <div className={s.bskySheet}>
        <People people={people} onOpen={onClose} face={40} />
        {offer.dids.length > people.length && <p className={s.bskyMore}>{moreLine(offer.dids.length - people.length)}</p>}
      </div>
    </ResponsiveSheet>
  )
}

export function BlueskyCard({ bluesky }) {
  const [open, setOpen] = useState(false)
  const { offer, people } = bluesky
  if (!offer || !people.length) return null
  const total = offer.dids.length
  return (
    <>
      <Card title={BLUESKY_TITLE} pad="list" action={total > SUGGEST_MAX ? { label: seeAllLabel(total), onClick: () => setOpen(true) } : undefined}>
        <People people={people.slice(0, SUGGEST_MAX)} />
        <div className={s.bskyFoot}>
          <FollowAll bluesky={bluesky} full />
        </div>
      </Card>
      <BlueskySheet open={open} onClose={() => setOpen(false)} bluesky={bluesky} />
    </>
  )
}

export function BlueskyRow({ bluesky }) {
  const [open, setOpen] = useState(false)
  const { offer, people } = bluesky
  if (!offer || !people.length) return null
  const total = offer.dids.length
  const faces = people.slice(0, 3)
  return (
    <>
      <ListRow
        as="div"
        variant="card"
        className={s.bskyRow}
        title={BLUESKY_TITLE}
        subtitle={namesLine(people, total)}
        leading={<AvatarStack names={faces.map((p) => p.displayName || p.handle || '')} srcs={faces.map((p) => p.avatar || '')} size={32} />}
        aria-haspopup="dialog"
        onClick={() => setOpen(true)}
      />
      <BlueskySheet open={open} onClose={() => setOpen(false)} bluesky={bluesky} />
    </>
  )
}

/** `note`: under the line over All, in its size, where All stands in for Following (D-65). */
export function BlueskyNone({ bluesky, note = false }) {
  const id = useId()
  const { offer } = bluesky
  if (!offer || offer.here > 0) return null
  return (
    <div className={s.bskyNone} data-note={note || undefined}>
      <p id={id} className={s.bskyNoneWords}>
        {noneHereLine(offer.total)}
      </p>
      <FollowAll bluesky={bluesky} none describedBy={id} />
    </div>
  )
}

export default BlueskyCard
