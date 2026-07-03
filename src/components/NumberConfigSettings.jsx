import { useState, useEffect } from 'react'
import { ChevronDown, ChevronRight } from 'lucide-react'
import NumberInputConfig from './NumberInputConfig.jsx'
import { deserializePresets, serializePresets } from './PresetEditor.jsx'
import { cleanRating } from './RatingRangeEditor.jsx'
import { updateTracker, useTrackers, entriesFor } from '../state/trackerStore.js'
import { inputMethodOf } from '../constants/kinds.js'
import { pushToast } from '../state/toastStore.js'

// Post-create edit surface for a Number tracker's input config (unit / presets /
// rating labels / timer). Reuses the create-flow NumberInputConfig editor. Per R16,
// `scale`, rating min/max, and the input method itself are LOCKED once any entry
// exists — changing them would silently re-read stored scaled integers. Toggle has
// no config to edit.
function configFromRecord(v) {
  return {
    unit: v.unit || '',
    scale: v.scale || 0,
    step: v.entry?.step ?? 1,
    presets: deserializePresets(v.presets, v.scale || 0),
    rating: v.rating || { min: 1, max: 5, labels: [] },
  }
}

export default function NumberConfigSettings({ tracker }) {
  const [open, setOpen] = useState(false)
  useTrackers() // subscribe so `locked` re-evaluates as entries load
  const v = tracker.value || {}
  const inputMethod = inputMethodOf(tracker)
  const [config, setConfig] = useState(() => configFromRecord(v))
  const [dirty, setDirty] = useState(false)

  useEffect(() => {
    setConfig(configFromRecord(tracker.value || {}))
    setDirty(false)
    setOpen(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker.uri])

  if (inputMethod === 'toggle') return null // nothing configurable

  const locked = entriesFor(tracker.uri).length > 0
  const patch = (p) => {
    setConfig((c) => ({ ...c, ...p }))
    setDirty(true)
  }

  const save = () => {
    const s = v.scale || 0
    const fields = {}
    if (inputMethod === 'value' || inputMethod === 'counter' || inputMethod === 'timer') {
      fields.unit = (config.unit || '').trim() || undefined
      fields.presets = serializePresets(config.presets, s)
    }
    if (inputMethod === 'counter') {
      fields.entry = { ...(v.entry || {}), step: Math.max(1, Math.floor(Number(config.step) || 1)) }
    }
    if (inputMethod === 'rating') {
      fields.rating = cleanRating(config.rating) || v.rating
    }
    updateTracker(tracker, fields)
    setDirty(false)
    pushToast('Saved', 'success')
  }

  return (
    <div className="field">
      <button type="button" className="adv-toggle" onClick={() => setOpen((o) => !o)} aria-expanded={open}>
        {open ? <ChevronDown size={16} /> : <ChevronRight size={16} />}
        <span className="grow" style={{ textAlign: 'left' }}>
          Input &amp; presets
        </span>
      </button>
      {open && (
        <div className="stack" style={{ gap: 12, marginTop: 8 }}>
          <NumberInputConfig inputMethod={inputMethod} config={config} patch={patch} locked={locked} />
          {dirty && (
            <button className="btn btn-primary" onClick={save} style={{ marginTop: 4 }}>
              Save
            </button>
          )}
        </div>
      )}
    </div>
  )
}
