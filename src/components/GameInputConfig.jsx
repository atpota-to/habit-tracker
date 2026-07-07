import { useEffect, useState } from 'react'
import { ChevronLeft } from 'lucide-react'
import Segmented from './Segmented.jsx'
import StructuredFieldBuilder, { serializeFields, numericFieldKeys } from './StructuredFieldBuilder.jsx'
import RollupEditor from './RollupEditor.jsx'
import { GAME_TEMPLATES, toDraftRoundFields } from '../constants/gamePresets.js'

// Step-2 config fragment for a Game (scorecard) tracker. A two-level template
// picker (game type → variant) pre-fills the whole scorecard; below it the format
// (solo/versus), the per-round field builder (reused from dataset), the scoring
// rule, and optional rollups. Cricket (entryMode) locks the schema — its columns +
// scoring are fixed and rendered/scored by the dedicated engine. Writes into the
// draft `config` bag via `patch(partial)` (patchConfig from CreateInputConfig).
export default function GameInputConfig({ config, patch }) {
  // Which game type's variants are showing (null = the top-level type row).
  const [gameType, setGameType] = useState(null)

  // Hydrate serialized roundFields (e.g. from the PRESET_CATALOG tile default,
  // which has no `id`) into editable builder rows once on mount.
  useEffect(() => {
    const rows = config.roundFields || []
    if (rows.some((f) => !f.id)) patch({ roundFields: toDraftRoundFields(rows) })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  const roundFields = config.roundFields || []
  const scoring = config.scoring || { aggregation: 'sum', direction: 'high' }
  const format = config.format || 'versus'
  const isCricket = config.entryMode === 'cricket'

  // Numeric round fields (+ any rollups) are the candidate scoring keys.
  const serialized = serializeFields(roundFields)
  const numericKeys = numericFieldKeys(roundFields)
  const rollupKeys = (config.rollups || []).map((r) => r.key).filter(Boolean)
  const scoreOptions = [
    ...serialized.filter((f) => numericKeys.includes(f.key)).map((f) => ({ value: f.key, label: f.label || f.key })),
    ...rollupKeys.map((k) => ({ value: k, label: k })),
  ]

  // Apply a leaf/variant's config. `entryMode` isn't sticky in the draft, so clear
  // it when switching to a non-Cricket template.
  const applyTemplate = (t) => patch({ entryMode: undefined, ...t.config() })
  const pickType = (t) => {
    if (t.variants) setGameType(t)
    else {
      applyTemplate(t)
      setGameType(null)
    }
  }
  const setScoring = (p) => patch({ scoring: { ...scoring, ...p } })

  return (
    <div className="stack gap-16">
      <div className="field">
        <label>Start from a template</label>
        {gameType ? (
          <div className="stack" style={{ gap: 8 }}>
            <button type="button" className="chip" onClick={() => setGameType(null)} style={{ alignSelf: 'flex-start' }}>
              <ChevronLeft size={13} /> {gameType.label}
            </button>
            <div className="row" style={{ gap: 8, flexWrap: 'wrap' }}>
              {gameType.variants.map((vt) => (
                <button key={vt.id} type="button" className="chip" onClick={() => applyTemplate(vt)} title={vt.blurb}>
                  {vt.label}
                </button>
              ))}
            </div>
          </div>
        ) : (
          <div className="row" style={{ gap: 8, flexWrap: 'wrap' }}>
            {GAME_TEMPLATES.map((t) => (
              <button key={t.id} type="button" className="chip" onClick={() => pickType(t)} title={t.blurb}>
                {t.label}
                {t.variants ? ' ›' : ''}
              </button>
            ))}
          </div>
        )}
        <p className="tiny muted" style={{ marginTop: 6 }}>
          {isCricket
            ? 'Cricket uses a fixed 15–20 + bull scorecard with automatic scoring.'
            : 'Picks a ready-made scorecard you can tune below, or build your own.'}
        </p>
      </div>

      {isCricket ? null : (
      <>
      <div className="field">
        <label>Format</label>
        <Segmented
          value={format}
          onChange={(v) => patch({ format: v })}
          options={[
            { value: 'versus', label: 'Head-to-head' },
            { value: 'solo', label: 'Solo score' },
          ]}
        />
        <p className="tiny muted" style={{ marginTop: 6 }}>
          {format === 'versus'
            ? 'Log an opponent’s score alongside yours each round; win/loss is worked out from the totals.'
            : 'A personal score log — no opponent (golf, high scores).'}
        </p>
      </div>

      <div className="field">
        <label>Round fields</label>
        <StructuredFieldBuilder fields={roundFields} onChange={(f) => patch({ roundFields: f })} />
        <p className="tiny muted" style={{ marginTop: 6 }}>
          The columns you log each round (leg / set / hole).
        </p>
      </div>

      {scoreOptions.length > 0 && (
        <div className="field">
          <label>Scoring</label>
          <div className="stack" style={{ gap: 8 }}>
            <select className="select" value={scoring.key || ''} onChange={(e) => setScoring({ key: e.target.value })}>
              <option value="">No total (just log rounds)</option>
              {scoreOptions.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.label}
                </option>
              ))}
            </select>
            {scoring.key && (
              <>
                <Segmented
                  value={scoring.aggregation || 'sum'}
                  onChange={(v) => setScoring({ aggregation: v })}
                  options={[
                    { value: 'sum', label: 'Total' },
                    { value: 'last', label: 'Last round' },
                    { value: 'count', label: 'Round count' },
                    { value: 'mean', label: 'Average' },
                  ]}
                />
                <Segmented
                  value={scoring.direction || 'high'}
                  onChange={(v) => setScoring({ direction: v })}
                  options={[
                    { value: 'high', label: 'Higher wins' },
                    { value: 'low', label: 'Lower wins' },
                  ]}
                />
              </>
            )}
          </div>
          <p className="tiny muted" style={{ marginTop: 6 }}>
            How a match’s rounds add up, and which side wins on that total.
          </p>
        </div>
      )}

      <div className="field">
        <label>Rollups (optional)</label>
        <RollupEditor rollups={config.rollups || []} fieldKeys={numericKeys} onChange={(r) => patch({ rollups: r })} />
      </div>
      </>
      )}
    </div>
  )
}
