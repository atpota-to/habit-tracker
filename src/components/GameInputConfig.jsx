import { useEffect, useState } from 'react'
import StructuredFieldBuilder, { numericFieldKeys, serializeFields } from './StructuredFieldBuilder.jsx'
import RollupEditor from './RollupEditor.jsx'
import Words from './mt/Words.jsx'
import { Field } from './mt/Field.jsx'
import { GAME_TEMPLATES, toDraftRoundFields } from '../constants/gamePresets.js'

/**
 * The game fragment of step 2 — a scorecard.
 *
 * A two-level template picker (game, then variant) fills the whole card in one
 * tap; below it the format, the columns logged each round (the dataset's own
 * builder — a round is a row), how rounds add up, who wins, and any computed
 * columns. Cricket fixes its own schema: the dedicated engine renders and
 * scores it, so the builder stands down and says so.
 *
 * Writes into the draft `config` bag through `patch(partial)`.
 */
const FORMAT = [
  { id: 'versus', label: 'Head to head' },
  { id: 'solo', label: 'Solo score' },
]
const COMBINE = [
  { id: 'sum', label: 'Total' },
  { id: 'last', label: 'Last round' },
  { id: 'count', label: 'Rounds' },
  { id: 'mean', label: 'Average' },
]
const WINS = [
  { id: 'high', label: 'Higher wins' },
  { id: 'low', label: 'Lower wins' },
]

export default function GameInputConfig({ config, patch }) {
  // Which game's variants are showing (null = the list of games).
  const [game, setGame] = useState(null)

  // Hydrate serialized roundFields (a preset default carries no `id`) into
  // editable builder rows, once.
  useEffect(() => {
    const rows = config.roundFields || []
    if (rows.some((f) => !f.id)) patch({ roundFields: toDraftRoundFields(rows) })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  const roundFields = config.roundFields || []
  const scoring = config.scoring || { aggregation: 'sum', direction: 'high' }
  const format = config.format || 'versus'
  const isCricket = config.entryMode === 'cricket'

  const serialized = serializeFields(roundFields)
  const numericKeys = numericFieldKeys(roundFields)
  const rollupKeys = (config.rollups || []).map((r) => r.key).filter(Boolean)
  const scoreOptions = [
    { id: '', label: 'No total' },
    ...serialized.filter((f) => numericKeys.includes(f.key)).map((f) => ({ id: f.key, label: f.label || f.key })),
    ...rollupKeys.map((k) => ({ id: k, label: k })),
  ]

  // `entryMode` is not sticky in the draft: clear it when a non-Cricket
  // template takes over.
  const applyTemplate = (t) => patch({ entryMode: undefined, ...t.config() })
  const pickGame = (t) => {
    if (t.variants) setGame(t)
    else {
      applyTemplate(t)
      setGame(null)
    }
  }
  const setScoring = (p) => patch({ scoring: { ...scoring, ...p } })

  return (
    <>
      <Field
        k="Start from"
        as="div"
        top
        note={
          isCricket
            ? 'Cricket uses a fixed 15–20 and bull card, scored for you.'
            : 'A ready-made card you can tune below, or build your own.'
        }
      >
        {game ? (
          <div className="mt-words">
            <button type="button" className="mt-word" onClick={() => setGame(null)}>
              ‹ {game.label}
            </button>
            {game.variants.map((vt) => (
              <button key={vt.id} type="button" className="mt-word" onClick={() => applyTemplate(vt)} title={vt.blurb}>
                {vt.label}
              </button>
            ))}
          </div>
        ) : (
          <div className="mt-words">
            {GAME_TEMPLATES.map((t) => (
              <button key={t.id} type="button" className="mt-word" onClick={() => pickGame(t)} title={t.blurb}>
                {t.label}
                {t.variants ? ' ›' : ''}
              </button>
            ))}
          </div>
        )}
      </Field>

      {isCricket ? null : (
        <>
          <Field
            k="Format"
            as="div"
            note={
              format === 'versus'
                ? 'An opponent’s score beside yours each round; the win is worked out from the totals.'
                : 'A personal score — golf, high scores, no opponent.'
            }
          >
            <Words ariaLabel="Format" value={format} onChange={(v) => patch({ format: v })} options={FORMAT} />
          </Field>

          <div className="mt-ed-block">
            <div className="mt-caps--s mt-mb-1">Each round records</div>
            <StructuredFieldBuilder fields={roundFields} onChange={(f) => patch({ roundFields: f })} />
          </div>

          {scoreOptions.length > 1 ? (
            <>
              <Field k="Scored on" as="div" top note="Which column a match's total is worked out from.">
                <Words
                  ariaLabel="Scored on"
                  value={scoring.key || ''}
                  onChange={(v) => setScoring({ key: v })}
                  options={scoreOptions}
                />
              </Field>
              {scoring.key ? (
                <>
                  <Field k="Rounds add up" as="div">
                    <Words
                      ariaLabel="How rounds add up"
                      value={scoring.aggregation || 'sum'}
                      onChange={(v) => setScoring({ aggregation: v })}
                      options={COMBINE}
                    />
                  </Field>
                  <Field k="Who wins" as="div">
                    <Words
                      ariaLabel="Who wins"
                      value={scoring.direction || 'high'}
                      onChange={(v) => setScoring({ direction: v })}
                      options={WINS}
                    />
                  </Field>
                </>
              ) : null}
            </>
          ) : null}

          <div className="mt-ed-block">
            <div className="mt-caps--s mt-mb-1">Computed</div>
            <RollupEditor rollups={config.rollups || []} fieldKeys={numericKeys} onChange={(r) => patch({ rollups: r })} />
          </div>
        </>
      )}
    </>
  )
}
