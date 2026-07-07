import { useState } from 'react'
import { Download, Check } from 'lucide-react'
import TrackerGlyph from './TrackerGlyph.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import { SUBSTRATE_META, substrateStyle } from '../constants/kinds.js'
import { copyTracker } from '../state/trackerStore.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { pushToast } from '../state/toastStore.js'

// A public tracker surfaced on the Discover tab. "Save" copies it into the
// user's own repo with a backlink to the original (source_uri).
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
      pushToast('Saved to your trackers', 'success')
    } catch {
      pushToast('Couldn’t save this tracker', 'error')
    } finally {
      setSaving(false)
    }
  }

  return (
    <div className="disc-card" style={substrateStyle(substrate)}>
      <div className="disc-head">
        <div className="tcard-icon">
          <TrackerGlyph icon={record.icon || item.icon} substrate={substrate} size={20} />
        </div>
        <div className="grow" style={{ minWidth: 0 }}>
          <div className="disc-name truncate">{item.name || 'Untitled'}</div>
          <div className="tiny muted truncate">
            {SUBSTRATE_META[substrate]?.label} · @{handle}
          </div>
        </div>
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
      </div>
      {item.description && <p className="small secondary disc-desc">{item.description}</p>}
      <div className="disc-foot">
        <span className="tiny muted">{item.save_count > 0 ? `Saved ${item.save_count}×` : 'Not saved yet'}</span>
        <button className="btn btn-primary" onClick={save} disabled={saving || saved}>
          {saved ? (
            <>
              <Check size={15} /> Saved
            </>
          ) : (
            <>
              <Download size={15} /> {saving ? 'Saving…' : 'Save'}
            </>
          )}
        </button>
      </div>
    </div>
  )
}
