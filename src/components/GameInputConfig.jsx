import { useEffect, useState } from 'react'
import { ChevronLeft } from 'lucide-react'
import Segmented from './Segmented.jsx'
import StructuredFieldBuilder, { serializeFields, numericFieldKeys } from './StructuredFieldBuilder.jsx'
import RollupEditor from './RollupEditor.jsx'
import Field from './grain/Field.jsx'
import Select from './grain/Select.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import { GAME_TEMPLATES, toDraftRoundFields } from '../constants/gamePresets.js'

// Config fragment for a Game (scorecard) tracker. A two-level template picker
// (game type → variant) pre-fills the whole scorecard; below it the format
// (solo/versus), the per-round field builder (reused from dataset), the scoring
// rule, and optional rollups. Cricket (entryMode) locks the schema — its columns +
// scoring are fixed and rendered/scored by the dedicated engine. Writes into the
// draft `config` bag via `patch(partial)` (patchConfig from CreateInputConfig).
export default function GameInputConfig({ config, patch }) {
  // Which game type's variants are showing (null = the top-level type row).
  const [gameType, setGameType] = useState(null)

  // Hydrate serialized roundFields (e.g. from the preset default, which has no
  // `id`) into editable builder rows once on mount.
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
    <>
      <Field
        label="Start from a template"
        hint={
          isCricket
            ? 'Cricket uses a fixed 15–20 + bull scorecard with automatic scoring.'
            : 'Picks a ready-made scorecard you can tune below, or build your own.'
        }
      >
        {gameType ? (
          <ChipStrip>
            <Chip icon={<ChevronLeft size={13} />} onClick={() => setGameType(null)}>
              {gameType.label}
            </Chip>
            {gameType.variants.map((vt) => (
              <Chip key={vt.id} onClick={() => applyTemplate(vt)} title={vt.blurb}>
                {vt.label}
              </Chip>
            ))}
          </ChipStrip>
        ) : (
          <ChipStrip>
            {GAME_TEMPLATES.map((t) => (
              <Chip key={t.id} onClick={() => pickType(t)} title={t.blurb}>
                {t.label}
                {t.variants ? ' ›' : ''}
              </Chip>
            ))}
          </ChipStrip>
        )}
      </Field>

      {isCricket ? null : (
        <>
          <Field
            label="Format"
            className="g-mt-4"
            hint={
              format === 'versus'
                ? 'Log an opponent’s score alongside yours each round; win/loss is worked out from the totals.'
                : 'A personal score log — no opponent (golf, high scores).'
            }
          >
            <Segmented
              value={format}
              onChange={(v) => patch({ format: v })}
              options={[
                { value: 'versus', label: 'Head-to-head', short: 'Versus' },
                { value: 'solo', label: 'Solo score', short: 'Solo' },
              ]}
            />
          </Field>

          <Field label="Round fields" className="g-mt-4" hint="The columns you log each round (leg / set / hole).">
            <StructuredFieldBuilder fields={roundFields} onChange={(f) => patch({ roundFields: f })} />
          </Field>

          {scoreOptions.length > 0 && (
            <>
              <Select
                label="Scoring"
                className="g-mt-4"
                value={scoring.key || ''}
                onChange={(v) => setScoring({ key: v })}
                options={[{ value: '', label: 'No total (just log rounds)' }, ...scoreOptions]}
                hint="How a match’s rounds add up, and which side wins on that total."
              />
              {scoring.key && (
                <>
                  <Field label="Rounds combine by" className="g-mt-4">
                    <Segmented
                      value={scoring.aggregation || 'sum'}
                      onChange={(v) => setScoring({ aggregation: v })}
                      options={[
                        { value: 'sum', label: 'Total', short: 'Total' },
                        { value: 'last', label: 'Last round', short: 'Last' },
                        { value: 'count', label: 'Round count', short: 'Count' },
                        { value: 'mean', label: 'Average', short: 'Avg' },
                      ]}
                    />
                  </Field>
                  <Field label="Who wins" className="g-mt-4">
                    <Segmented
                      value={scoring.direction || 'high'}
                      onChange={(v) => setScoring({ direction: v })}
                      options={[
                        { value: 'high', label: 'Higher wins', short: 'Higher' },
                        { value: 'low', label: 'Lower wins', short: 'Lower' },
                      ]}
                    />
                  </Field>
                </>
              )}
            </>
          )}

          <Field label="Rollups" className="g-mt-4" hint="Optional computed columns (e.g. reps × weight).">
            <RollupEditor rollups={config.rollups || []} fieldKeys={numericKeys} onChange={(r) => patch({ rollups: r })} />
          </Field>
        </>
      )}
    </>
  )
}
