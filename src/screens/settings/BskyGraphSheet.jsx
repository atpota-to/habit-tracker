// Settings → Bluesky follows and blocks (D-36): whether who you follow and
// block on Bluesky counts here. Each switch applies at once, like every other
// setting's sheet, and hands the store the lists just read, so the counts
// behind it answer straight away. While the lists can't be read (offline, a
// server error) one that is on can still be turned off.
import { Button, Loading, PrivacyNote, ResponsiveSheet, SkeletonRow } from '../../ui'
import { useBskyGraph } from '../../hooks/useBskyGraph.js'
import { useSync } from '../../state/syncStore.js'
import { setBskyGraph, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { GRAPH_PUBLIC, GRAPH_ROW, graphSettings } from '../../utils/bskyGraph.js'
import BskyGraphChoice from '../shared/BskyGraphChoice.jsx'
import s from './Settings.module.css'

export default function BskyGraphSheet({ open, onClose }) {
  const { preferences, bsky } = useTrackers()
  const { online } = useSync()
  const { status, read, retry } = useBskyGraph(open)
  const settings = graphSettings(preferences?.value)
  const on = settings.follows || settings.blocks
  const change = (next) => setBskyGraph(next, read).catch(() => pushToast('Couldn’t change that. Try again.', 'error'))
  const failed = status === 'failed' || (status === 'unavailable' && !on)

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={GRAPH_ROW}
      footer={
        <Button full onClick={onClose}>
          Done
        </Button>
      }
    >
      <div className={s.sheetBody}>
        {status === 'checking' && !on ? (
          <Loading label="Checking who you follow and block on Bluesky">
            <SkeletonRow />
            <SkeletonRow />
          </Loading>
        ) : status === 'none' && !on ? (
          <p className={s.sheetNote}>You don’t follow or block anyone on Bluesky.</p>
        ) : (
          <BskyGraphChoice read={read || bsky} settings={settings} value={settings} onChange={change} legend={GRAPH_ROW} />
        )}
        {failed && (
          <div className={s.sheetExtra}>
            <p className={s.sheetNote} role="status">
              {online === false ? 'You’re offline. Your Bluesky follows and blocks load when you’re back online.' : 'Couldn’t check who you follow and block on Bluesky.'}
            </p>
            {online !== false && (
              <div>
                <Button variant="secondary" size="sm" onClick={retry}>
                  Try again
                </Button>
              </div>
            )}
          </div>
        )}
        {(on || status === 'found') && <PrivacyNote kind="public">{GRAPH_PUBLIC}</PrivacyNote>}
      </div>
    </ResponsiveSheet>
  )
}
