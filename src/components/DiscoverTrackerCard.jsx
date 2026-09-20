import { useState } from 'react'
import Row from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import { SUBSTRATE_META } from '../constants/kinds.js'
import { copyTracker } from '../state/trackerStore.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { pushToast } from '../state/toastStore.js'

// A PUBLIC TRACK SOMEONE ELSE MADE — one row (MULTITRACK §G "Sessions").
//
// The key names the kind, the value is the track (its tape swatch and name),
// and the trailing word is the verb: Save. Who made it, how often it has been
// saved and what it is for read as the quiet note under the row. Saving
// copies the record into your own repo with a backlink to the original.
export default function DiscoverTrackerCard({ item }) {
  const [saved, setSaved] = useState(false)
  const [saving, setSaving] = useState(false)
  // The discovery view's `kind` column stores the substrate now.
  const substrate = item.kind || 'number'
  const record = item.record || {}
  const handle = item.handle || (item.did ? `${item.did.slice(0, 18)}…` : 'someone')

  const save = async () => {
    if (saving || saved) return
    setSaving(true)
    try {
      await copyTracker(substrate, record, { uri: item.uri, did: item.did, handle: item.handle })
      setSaved(true)
      pushToast('Saved to your tracks', 'success')
    } catch {
      pushToast('Couldn’t save this track', 'error')
    } finally {
      setSaving(false)
    }
  }

  const meta = [`@${handle}`, item.save_count > 0 ? `saved ${item.save_count}×` : null, item.description]
    .filter(Boolean)
    .join(' · ')

  return (
    <Row
      k={SUBSTRATE_META[substrate]?.label || 'Track'}
      note={meta}
      swatch={record.color || null}
      v={item.name || 'Untitled'}
      t={
        <span className="mt-flex mt-gap-2">
          <Btn
            variant={saved ? 'text' : 'line'}
            size="s"
            onClick={save}
            disabled={saving || saved}
            ariaLabel={saved ? `${item.name || 'Track'} saved` : `Save ${item.name || 'this track'}`}
          >
            {saved ? 'Saved' : saving ? 'Saving…' : 'Save'}
          </Btn>
          <ModerationMenu
            target={{
              type: 'tracker',
              uri: item.uri,
              did: item.did,
              collection: TRACKER_COLLECTIONS[substrate],
              handle: item.handle,
              label: 'this tracker',
            }}
          />
        </span>
      }
    />
  )
}
