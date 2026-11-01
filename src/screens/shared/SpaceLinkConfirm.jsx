// The ask before a group that isn't one of yours is read (data-map §5, §6;
// docs/SPACES.md): a group's own page (screens/groups/GroupPage) and a link
// into one, to a member's tracker (screens/tracker/RemoteTracker), a check-in
// (screens/friends/Activity) or a challenge (screens/challenge/Challenge).
// Reading a group tells whoever runs it who you are, so nothing of it is read
// until you say Open it (spaceStore#spaceLinkState 'confirm',
// SPACE_COPY.openUnknown); Back leaves. The words are the group page's
// (utils/spacesView.js#openGroupWords): its address (who made it, or the
// group host's handle), then what opening it tells whom.
//
//   <SpaceLinkConfirm name="tracker" uri={spaceUri} back={back} onOpen={open} />
//
// `name` is the screen's key (the harness and the shell read it), `uri` the
// group's space URI, `onOpen` says to open it (it may return a promise; the
// button is busy until it settles). Offline Open it stays in reach and says
// it needs a connection (architecture rule 8).
//
// StatePage is the page these are drawn on, shared with the group page's
// other one-state pages (loading, refused, didn't open).
import { useEffect, useId, useState } from 'react'
import { Button, Card, Icons, List, ListRow, RowIcon } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useSync } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { groupKindOf, parseSpaceUri } from '../../utils/spaceUri.js'
import { openGroupWords } from '../../utils/spacesView.js'
import s from './SpaceLinkConfirm.module.css'

export const OPEN_NEEDS_NET = 'Opening it needs a connection.'

/**
 * Open it goes with this page: the group's page, or the record's, takes its
 * place, through its own loading page, so the <main> holding focus is
 * replaced once or twice. Focus never drops to <body> (spec §8): for a few
 * seconds, until a key or a press moves on, focus left on nothing goes to the
 * <main> on the page (as useRetryFocus does for one swap).
 */
function keepFocusOnMain(ms = 8000) {
  if (typeof document === 'undefined' || typeof MutationObserver === 'undefined') return
  let timer = 0
  const obs = new MutationObserver(() => {
    const at = document.activeElement
    if (!at || at === document.body) document.getElementById('main')?.focus({ preventScroll: true })
  })
  const stop = () => {
    obs.disconnect()
    clearTimeout(timer)
    document.removeEventListener('keydown', stop, true)
    document.removeEventListener('pointerdown', stop, true)
  }
  obs.observe(document.body, { childList: true, subtree: true })
  document.addEventListener('keydown', stop, true)
  document.addEventListener('pointerdown', stop, true)
  timer = setTimeout(stop, ms)
}

/**
 * A page that is one state: the header and what goes in the body. One page
 * turning into another (loading into refused) says the new one politely:
 * `announce`, in a status whose words arrive just after it mounts, so a
 * screen reader hears them once (as ReadFailed does).
 */
export function StatePage({ name = 'groups', title, kicker, back, announce = '', children }) {
  const titleId = useId()
  const [said, setSaid] = useState('')
  useEffect(() => {
    const t = setTimeout(() => setSaid(announce), 60)
    return () => clearTimeout(t)
  }, [announce])
  return (
    <Screen name={name} labelledBy={titleId}>
      <ScreenHeader back={back} kicker={kicker} title={title} titleId={titleId} />
      <ScreenBody className={s.body}>
        <p className="sr" role="status">
          {said}
        </p>
        <div className={s.state}>{children}</div>
      </ScreenBody>
    </Screen>
  )
}

/** A link into a group that isn't one of yours: its address, what opening it tells whom, then Back or Open it. */
export default function SpaceLinkConfirm({ name = 'groups', uri, back, onOpen }) {
  const kind = groupKindOf(uri)
  const authority = parseSpaceUri(uri)?.authority || null
  const [profile] = useProfiles(authority ? [authority] : [])
  const { online } = useSync()
  const offline = online === false
  const netId = useId()
  const [busy, setBusy] = useState(false)
  const words = openGroupWords(kind, { handle: profile?.handle || null, did: authority })
  const open = async (e) => {
    if (busy) return
    if (offline) {
      pushToast(OPEN_NEEDS_NET, 'info')
      return
    }
    // The button holding focus goes with the page: focus waits on <main>.
    if (e?.currentTarget && document.activeElement === e.currentTarget) keepFocusOnMain()
    setBusy(true)
    try {
      await onOpen?.()
    } finally {
      setBusy(false)
    }
  }
  return (
    <StatePage name={name} title={words.title} back={back} announce={words.title}>
      <Card pad="list">
        <List label="The group">
          <ListRow title={words.address.title} subtitle={words.address.subtitle || undefined} leading={<RowIcon tone="neutral" icon={<Icons.lock size={18} />} />} />
        </List>
      </Card>
      <p className={s.lede}>{words.line}</p>
      <div className={s.actions}>
        <Button variant="secondary" href={back?.href} linkAs={back?.linkAs} state={back?.linkAs ? back?.state : undefined} onClick={back?.onClick}>
          Back
        </Button>
        <Button onClick={open} busy={busy} busyLabel="Opening" aria-disabled={offline || undefined} aria-describedby={offline ? netId : undefined}>
          {words.open}
        </Button>
      </div>
      <p id={netId} className={s.netLine} role="status">
        {offline ? OPEN_NEEDS_NET : ''}
      </p>
    </StatePage>
  )
}
