import { useState, useEffect } from 'react'
import NumberInputConfig from './NumberInputConfig.jsx'
import { deserializePresets, serializePresets } from './PresetEditor.jsx'
import { cleanRating } from './RatingRangeEditor.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import Banner from './grain/Banner.jsx'
import { updateTracker, useTrackers, entriesFor } from '../state/trackerStore.js'
import { inputMethodOf } from '../constants/kinds.js'
import { pushToast } from '../state/toastStore.js'

// Post-create edit surface for a Number tracker's input config (unit / presets /
// rating labels). Reuses the create-flow NumberInputConfig editor. Per R16,
// `scale`, rating min/max, and the input method itself are LOCKED once any entry
// exists — changing them would silently re-read stored scaled integers. Toggle has
// no config to edit.
//
// GRAIN: no accordion. Every option a Number tracker has is on screen the moment
// Settings opens (rule 5); the only thing that comes and goes is the Save row,
// and only because there is nothing to save until something changes.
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
  useTrackers() // subscribe so `locked` re-evaluates as entries load
  const v = tracker.value || {}
  const inputMethod = inputMethodOf(tracker)
  const [config, setConfig] = useState(() => configFromRecord(v))
  const [dirty, setDirty] = useState(false)

  useEffect(() => {
    setConfig(configFromRecord(tracker.value || {}))
    setDirty(false)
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
    if (inputMethod === 'value' || inputMethod === 'counter') {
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
    <Section label="Input">
      <div className="g-stack">
        {locked && (
          <Banner>
            Decimals and the rating range are locked — entries already use them, and changing one would re-read numbers
            you have logged.
          </Banner>
        )}
        <NumberInputConfig inputMethod={inputMethod} config={config} patch={patch} locked={locked} />
        {dirty && (
          <Btn variant="primary" onClick={save}>
            Save input
          </Btn>
        )}
      </div>
    </Section>
  )
}
