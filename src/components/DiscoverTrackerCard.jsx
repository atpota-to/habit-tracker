import { useState } from 'react'
import { Download, Check } from 'lucide-react'
import Row from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import { SUBSTRATE_META } from '../constants/kinds.js'
import { copyTracker } from '../state/trackerStore.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { pushToast } from '../state/toastStore.js'

// A public tracker surfaced on Discover (and on a public profile). "Save" copies
// it into the user's own repo with a backlink to the original (source_uri).
//
// GRAIN: one 2u row — name + who/what underneath, Save and the ⋯ menu at the
// right. No card, no border box, no substrate tint. `.g-row--pe` restores
// pointer events because the row nests real controls.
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

  const meta = [
    SUBSTRATE_META[substrate]?.label,
    `@${handle}`,
    item.save_count > 0 ? `saved ${item.save_count}×` : null,
  ]
    .filter(Boolean)
    .join(' · ')

  return (
    <Row units={2} rowClassName="g-row--pe">
      {/* Same leading glyph slot as every other tracker row on this tab, so the
          name column's left edge doesn't shift between scopes. */}
      <span className="g-row-icon">
        <TrackerGlyph icon={record.icon} substrate={substrate} size={15} />
      </span>
      <span className="g-k g-k--stack g-trunc">
        <b>{item.name || 'Untitled'}</b>
        <span className="g-sub g-trunc">{item.description ? `${meta} · ${item.description}` : meta}</span>
      </span>
      <span className="g-inline g-nowrap">
        <Btn
          size="sm"
          variant={saved ? 'quiet' : 'primary'}
          onClick={save}
          disabled={saving || saved}
          icon={saved ? <Check size={14} /> : <Download size={14} />}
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
    </Row>
  )
}
