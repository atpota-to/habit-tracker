// A game's scorecard settings (P6.6; data-map §6.7, the gap "game settings
// have no editor after create" closed): what to start from, whether it is
// played against someone, the score columns, which column adds up to the
// score, who wins, and who decides a match's result. New tracker and a
// tracker's settings share it.
//
// Once matches exist (utils/gameScorecard.js#gameLocks), the format and a
// cricket scorecard are fixed (past matches were played that way), a score
// column that holds data keeps its type and precision, and the column the
// score adds up is fixed and can't be removed (every match stores its total
// from it, which charts and the record read); renaming a column, adding one,
// removing another (Save asks first), who wins and who decides stay open, and
// the rows say that past results stay as they were recorded.
import { useId } from 'react'
import { FieldLabel, Icons, Segmented, Select } from '../../../ui'
import { GAME_TEMPLATES } from '../../../constants/gamePresets.js'
import { NUMERIC_FIELD_TYPES, serializeFields } from '../../../utils/dataset.js'
import { draftResultMode, gameLocks, resultModes, scoreFieldOptions } from '../../../utils/gameScorecard.js'
import FieldsEditor from './FieldsEditor.jsx'
import s from './Form.module.css'

const TEMPLATE_OPTIONS = GAME_TEMPLATES.flatMap((t) =>
  t.variants ? t.variants.map((v) => ({ value: v.id, label: `${t.label}: ${v.label}`, config: v.config })) : [{ value: t.id, label: t.label, config: t.config }],
)

const FORMATS = [
  { value: 'versus', label: 'Against someone' },
  { value: 'solo', label: 'On my own' },
]

// The lock line InputFields draws, kept here so the two files don't import each other.
function LockNote({ children }) {
  return (
    <p className={s.lock}>
      <Icons.lock size={14} />
      <span>{children}</span>
    </p>
  )
}

const firstScoreKey = (rows) => serializeFields(rows).find((f) => NUMERIC_FIELD_TYPES.includes(f.type) && f.type !== 'toggle')?.key

export default function GameEditor({ form }) {
  const { draft, setDraft, patchConfig, locks, mode } = form
  const c = draft.config || {}
  const settings = mode === 'settings'
  const lock = gameLocks({ value: { entryMode: c.entryMode } }, settings && locks?.game ? locks.count : 0)
  const fmtId = useId()
  const winId = useId()
  const resultId = useId()
  const format = c.format === 'solo' ? 'solo' : 'versus'
  const cricket = c.entryMode === 'cricket'
  const scoreOptions = scoreFieldOptions(c.roundFields || [])
  // With matches, the scored column stays (trackerForm.settingsPatch holds it to the stored one).
  const scoredKey = c.scoring?.key && scoreOptions.some((o) => o.value === c.scoring.key) ? c.scoring.key : null
  const scoreLocked = lock.format && !!scoredKey && !!form.storedKeys?.has?.(scoredKey)
  const scoredName = scoreOptions.find((o) => o.value === scoredKey)?.label || ''

  return (
    <div className={s.stack}>
      {!lock.format && (
        <Select
          label="Start from"
          lead="Start from"
          look="outline"
          value={c.templateId || 'custom'}
          options={TEMPLATE_OPTIONS.map(({ value, label }) => ({ value, label }))}
          onChange={(id) => {
            const t = TEMPLATE_OPTIONS.find((o) => o.value === id)
            if (t) setDraft((d) => ({ ...d, config: { ...t.config(), templateId: id } }))
          }}
        />
      )}

      {lock.format ? (
        <div className={s.tight}>
          <div className={s.readRow}>
            <span className={s.readTitle}>Played</span>
            <span className={s.readValue}>{cricket ? 'Darts cricket, against someone' : format === 'solo' ? 'On my own' : 'Against someone'}</span>
          </div>
          <LockNote>{lock.words}</LockNote>
        </div>
      ) : (
        <div className={s.group}>
          <FieldLabel id={fmtId}>Played</FieldLabel>
          <Segmented
            kind="radio"
            labelledBy={fmtId}
            value={format}
            items={FORMATS}
            onChange={(next) => {
              // A result worked out from the scores needs someone to score against.
              const modes = resultModes(next).map((m) => m.value)
              patchConfig(modes.includes(c.resultMode) ? { format: next } : { format: next, resultMode: modes[0] })
            }}
          />
        </div>
      )}

      {cricket ? (
        <p className={s.note}>Cricket keeps its own scorecard: 20 down to 15, and the bull. Three marks close a number.</p>
      ) : (
        <>
          <FieldsEditor
            noun="Score"
            withTotals={false}
            fields={c.roundFields || []}
            lockedKeys={settings && locks?.game ? locks.fieldKeys : undefined}
            storedKeys={form.storedKeys}
            keepKeys={scoreLocked ? new Set([scoredKey]) : undefined}
            onFields={(roundFields) => {
              const keep = c.scoring?.key && serializeFields(roundFields).some((f) => f.key === c.scoring.key) ? c.scoring.key : firstScoreKey(roundFields)
              patchConfig({ roundFields, scoring: keep ? { aggregation: 'sum', direction: 'high', ...(c.scoring || {}), key: keep } : undefined })
            }}
          />
          {/* With one column there is nothing to choose or remove, so nothing to say. */}
          {scoreLocked && (c.roundFields || []).length > 1 ? (
            <div className={s.tight}>
              <div className={s.readRow}>
                <span className={s.readTitle}>The score adds up</span>
                <span className={s.readValue}>{scoredName}</span>
              </div>
              <LockNote>{`Fixed once you play: ${lock.count} ${lock.count === 1 ? 'match is' : 'matches are'} scored with it.`}</LockNote>
            </div>
          ) : !scoreLocked && scoreOptions.length > 1 && (
            <Select
              label="The score adds up"
              lead="The score adds up"
              look="outline"
              value={c.scoring?.key || scoreOptions[0].value}
              options={scoreOptions}
              onChange={(key) => patchConfig({ scoring: { aggregation: 'sum', direction: 'high', ...(c.scoring || {}), key } })}
            />
          )}
          {scoreOptions.length > 0 && (
            <div className={s.group}>
              <FieldLabel id={winId}>Who wins</FieldLabel>
              <Segmented
                kind="radio"
                labelledBy={winId}
                value={c.scoring?.direction === 'low' ? 'low' : 'high'}
                items={[
                  { value: 'high', label: 'Highest score' },
                  { value: 'low', label: 'Lowest score' },
                ]}
                onChange={(direction) => {
                  const key = c.scoring?.key || firstScoreKey(c.roundFields || [])
                  if (key) patchConfig({ scoring: { aggregation: 'sum', ...(c.scoring || {}), key, direction } })
                }}
              />
            </div>
          )}
        </>
      )}

      <div className={s.group}>
        <FieldLabel id={resultId}>Who decides the result</FieldLabel>
        <Segmented kind="radio" labelledBy={resultId} value={draftResultMode(c)} items={resultModes(format)} onChange={(resultMode) => patchConfig({ resultMode })} />
        {lock.format && <p className={s.note}>Past results stay as they were recorded.</p>}
      </div>
    </div>
  )
}
