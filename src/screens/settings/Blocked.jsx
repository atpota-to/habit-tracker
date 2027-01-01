// Blocked accounts (/settings/blocked; plan P5.5, P6.12): everyone you have
// blocked, each a row that opens their profile, with Unblock beside it
// (offline-first, with Undo in the toast). Names come from Bluesky when it
// answers; otherwise the row, its button and its toast name the handle or
// the short DID, so no two read alike. Undo puts the row back and focus on
// its Unblock. With your Bluesky blocks counted here (D-36) the list has the
// ones who use this app, a line says how many more there are, and an Unblock
// says it changed only here. Blocks are public records, as on Bluesky, and the page says
// so once. Opened from You or from Settings, its way back names which
// (hooks/useYouBack). An empty list is "No one is blocked" only once the
// store's lists are the whole of them (hooks/useOwnRecords 'known'): while a
// painted snapshot's load is on its way, a row's shape; after a first load
// that failed or came back partial (nothing on this device, or a read that
// left the blocks unread), the page says the blocks didn't load, with Try
// again online, and the app's toast stands aside.
import { useEffect, useId, useMemo, useRef } from 'react'
import { Link } from 'react-router-dom'
import { Avatar, Button, Empty, Icons, List, ListRow, Loading, PrivacyNote, SkeletonRow, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { profilePath } from '../../app/nav.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useAuth } from '../../hooks/useAuth.js'
import { unblockAccount } from '../../hooks/useChallengeBlocks.js'
import { useOwnGraph } from '../../hooks/useOwnRecords.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { useOnline } from '../../state/syncStore.js'
import { blockUser, blueskyHas, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { blockedAccountWords } from '../../utils/youSettings.js'
import { blockedElsewhere, stillOnBluesky } from '../../utils/bskyGraph.js'
import s from './Settings.module.css'

export default function Blocked() {
  const back = useYouBack('settings')
  const titleId = useId()
  const listId = useId()
  const { session } = useAuth()
  const { graph } = useTrackers()
  const online = useOnline()
  const own = useOwnGraph('block')
  const dids = graph.blocks
  const elsewhere = blockedElsewhere(graph)
  const unloaded = !dids.length && (own === 'failed' || own === 'offline')
  // The toast stands aside for the card; once a Try again lands, focus waits on <main>.
  const again = useLoadRetry('blocked', unloaded)
  const profiles = useProfiles(dids)
  const byDid = useMemo(() => new Map(profiles.map((p) => [p.did, p])), [profiles])

  // After an unblock the row goes, and its button with it: focus moves to
  // the next row's Unblock, else the last one, else the page. After Undo
  // (the toast's button goes too) it moves to the restored row's Unblock.
  const buttons = useRef(new Map())
  const focusAfter = useRef(null)
  const focusRestored = useRef(null)
  useEffect(() => {
    const back = focusRestored.current
    if (back && dids.includes(back)) {
      focusRestored.current = null
      focusAfter.current = null
      buttons.current.get(back)?.focus()
      return
    }
    const at = focusAfter.current
    if (at == null) return
    focusAfter.current = null
    const next = dids[Math.min(at, dids.length - 1)]
    const el = next ? buttons.current.get(next) : document.getElementById('main')
    el?.focus()
  }, [dids])

  const unblock = (did, index, who) => {
    focusAfter.current = index
    const words = blueskyHas('block', did) ? stillOnBluesky('block', who) : `Unblocked ${who}.`
    unblockAccount(session?.did, did).catch(() => pushToast('Couldn’t unblock. Try again.', 'error'))
    pushToast(words, 'info', 6000, {
      label: 'Undo',
      onAction: () => {
        focusRestored.current = did
        blockUser(did).catch(() => pushToast('Couldn’t block again. Try from their profile.', 'error'))
      },
    })
  }

  let body
  if (unloaded) {
    body = (
      <Empty
        key={again.attempt}
        title="Your blocks didn’t load"
        icon={<Icons.alert size={22} />}
        live
        action={
          online === false ? undefined : (
            <Button ref={again.ref} variant="secondary" busy={again.busy} busyLabel="Loading" onClick={again.retry}>
              Try again
            </Button>
          )
        }
      >
        {online === false ? 'They load when you’re back online.' : 'Check the connection and try again.'}
      </Empty>
    )
  } else if (!dids.length && own === 'wait') {
    body = (
      <Loading label="Loading your blocks">
        <div className={`${s.panel} ${s.blockedList}`}>
          <SkeletonRow />
        </div>
      </Loading>
    )
  } else if (!dids.length) {
    body = (
      <Empty title={elsewhere ? 'No one here is blocked' : 'No one is blocked'} icon={<Icons.block size={22} />}>
        {elsewhere || 'Block someone from their profile. Neither of you then sees the other’s activity, likes or replies here.'}
      </Empty>
    )
  } else {
    body = (
      <div className={s.stack}>
        <h2 id={listId} className="sr">
          {dids.length === 1 ? 'One blocked account' : `${dids.length} blocked accounts`}
        </h2>
        <div className={`${s.panel} ${s.blockedList}`}>
          <List labelledBy={listId}>
            {dids.map((did, i) => {
              const p = byDid.get(did)
              const handle = p?.handle || ''
              const w = blockedAccountWords(did, p)
              const who = w.who
              return (
                <ListRow
                  key={did}
                  title={w.name}
                  subtitle={w.sub}
                  leading={<Avatar name={p?.displayName || handle || ''} initials={w.initials} src={p?.avatar || undefined} size={40} />}
                  href={profilePath(handle || did)}
                  linkAs={Link}
                  trailing={
                    <Button
                      ref={(el) => {
                        if (el) buttons.current.set(did, el)
                        else buttons.current.delete(did)
                      }}
                      variant="secondary"
                      size="sm"
                      aria-label={`Unblock ${who}`}
                      onClick={() => unblock(did, i, who)}
                    >
                      Unblock
                    </Button>
                  }
                />
              )
            })}
          </List>
        </div>
        {elsewhere && <p className={s.sheetNote}>{elsewhere}</p>}
        <PrivacyNote kind="public">Blocks are public records, as on Bluesky: anyone can see who you blocked.</PrivacyNote>
      </div>
    )
  }

  return (
    <Screen name="blocked" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title="Blocked accounts" back={back} titleId={titleId} />
        <ScreenBody>{body}</ScreenBody>
      </SubColumn>
    </Screen>
  )
}
