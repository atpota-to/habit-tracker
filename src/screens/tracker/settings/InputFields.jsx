// How a tracker is logged: the settings each kind has (D8 for an amount: the
// unit, how precise, the quick picks; the rest from data-map §6.7 and §6.8).
// The same pieces serve New tracker's details step, its one page and a
// tracker's settings; what a tracker with entries can no longer change says
// why (spec §7, "fixed once you log").
import { useId } from 'react'
import { Checkbox, Field, FieldLabel, Icons, PickGroup, Segmented, Select, Stepper } from '../../../ui'
import { GAME_TEMPLATES } from '../../../constants/gamePresets.js'
import { MAX_RATING_LABELS, cleanCategories } from '../../../utils/trackerDraft.js'
import { lockNote } from '../../../utils/trackerSettings.js'
import { NOTE_STYLES, NUMBER_INPUTS, SOURCES, inputWords, kindOf, setColumns, setNoteStyle, setPolarity, setPrecision, setTotals } from '../../../utils/trackerForm.js'
import { serializeFields, NUMERIC_FIELD_TYPES } from '../../../utils/dataset.js'
import FieldsEditor, { PrecisionField } from './FieldsEditor.jsx'
import PicksEditor from './PicksEditor.jsx'
import StepsEditor from './StepsEditor.jsx'
import WordsEditor from './WordsEditor.jsx'
import s from './Form.module.css'

/** "Fixed once you log: 71 entries already use it." with a lock. */
export function LockNote({ count, children }) {
  return (
    <p className={s.lock}>
      <Icons.lock size={14} />
      <span>{children || lockNote(count)}</span>
    </p>
  )
}

/** The unit and how precise (an amount), or the unit and each tap (a count). D8. */
export function UnitPrecision({ form }) {
  const { draft, patchConfig, setDraft, locks } = form
  const k = kindOf(draft)
  if (k !== 'amount' && k !== 'count' && k !== 'auto') return null
  const c = draft.config || {}
  const scaleLocked = !!locks?.scale
  return (
    <div className={s.tight}>
      <div className={s.pair}>
        <div className={s.pairNarrow}>
          <Field
            label="Unit"
            value={c.unit || ''}
            maxLength={16}
            placeholder={k === 'count' ? 'glasses' : k === 'amount' ? 'km' : undefined}
            autoComplete="off"
            onChange={(e) => patchConfig({ unit: e.target.value })}
          />
        </div>
        <div className={s.pairWide}>
          {k === 'count' ? (
            <CountStep form={form} />
          ) : (
            <PrecisionField value={Number(c.scale) || 0} locked={scaleLocked} onChange={(scale) => setDraft((d) => setPrecision(d, scale))} />
          )}
        </div>
      </div>
    </div>
  )
}

function CountStep({ form }) {
  const { draft, patchConfig } = form
  const id = useId()
  return (
    <div className={s.group}>
      <FieldLabel id={id}>Each tap adds</FieldLabel>
      <Stepper label="Each tap adds" value={Math.max(1, Number(draft.config?.step) || 1)} min={1} max={100} surface="page" onChange={(step) => patchConfig({ step })} />
    </div>
  )
}

/** "How it's logged": read-only once you log; a number's input can change before that. */
export function HowLogged({ form }) {
  const { draft, setDraft, locks } = form
  const id = useId()
  const locked = !!locks?.inputMethod
  if (draft.substrate === 'number' && !draft.connection && !locked) {
    return (
      <Select
        label="How it's logged"
        lead="Logged as"
        look="outline"
        value={draft.inputMethod}
        options={NUMBER_INPUTS}
        onChange={(inputMethod) =>
          setDraft((d) => {
            const config = { ...(d.config || {}) }
            if (inputMethod === 'rating' && !config.rating) config.rating = { min: 1, max: 5, labels: [] }
            if (inputMethod !== 'value') config.scale = 0
            return { ...d, inputMethod, config, goal: null }
          })
        }
      />
    )
  }
  return (
    <div className={s.tight}>
      <div className={s.readRow} id={id}>
        <span className={s.readTitle}>How it's logged</span>
        <span className={s.readValue}>{inputWords(draft)}</span>
      </div>
      {locked && <LockNote count={locks.count} />}
    </div>
  )
}

function RatingEditor({ form }) {
  const { draft, patchConfig, locks } = form
  const r = draft.config?.rating || { min: 1, max: 5, labels: [] }
  const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
  const max = Number.isFinite(Number(r.max)) ? Number(r.max) : 5
  const locked = !!locks?.ratingRange
  const wordsId = useId()
  const labels = r.labels || []
  const set = (p) => patchConfig({ rating: { ...r, ...p } })
  const names = []
  for (let n = min; n <= max && names.length < MAX_RATING_LABELS; n++) names.push(n)
  return (
    <div className={s.tight}>
      {locked ? (
        <div className={s.readRow}>
          <span className={s.readTitle}>From {min} to {max}</span>
          <span className={s.readValue}>Fixed once you log</span>
        </div>
      ) : (
        <div className={s.stepperPair}>
          <div>
            <span className={s.miniLabel}>Lowest</span>
            <Stepper label="Lowest rating" value={min} min={0} max={9} surface="page" onChange={(v) => set({ min: v, max: Math.max(v + 1, max) })} />
          </div>
          <div>
            <span className={s.miniLabel}>Highest</span>
            <Stepper label="Highest rating" value={max} min={min + 1} max={Math.min(min + MAX_RATING_LABELS - 1, 10)} surface="page" onChange={(v) => set({ max: v })} />
          </div>
        </div>
      )}
      <div className={s.tight} role="group" aria-labelledby={wordsId}>
        <span id={wordsId} className={s.miniLabel}>
          A word for each answer
        </span>
        <p className={s.note}>Left blank, an answer shows its number.</p>
        {names.map((n, i) => (
          <Field
            key={n}
            label={`Answer ${n}`}
            value={labels[i] || ''}
            maxLength={20}
            autoComplete="off"
            onChange={(e) => {
              const next = [...labels]
              while (next.length < names.length) next.push('')
              next[i] = e.target.value
              set({ labels: next })
            }}
          />
        ))}
      </div>
    </div>
  )
}

function NotesConfig({ form }) {
  const { draft, setDraft, patchConfig, locks } = form
  const id = useId()
  const locked = !!locks?.inputMethod
  return (
    <div className={s.tight}>
      {!locked && (
        <div className={s.group}>
          <FieldLabel id={id}>How you write it</FieldLabel>
          <Segmented kind="radio" labelledBy={id} value={draft.inputMethod} items={NOTE_STYLES} onChange={(m) => setDraft((d) => setNoteStyle(d, m))} />
        </div>
      )}
      {draft.inputMethod === 'choice' && (
        <WordsEditor
          label="The words to pick from"
          addLabel="Add a word"
          placeholder={['Pasta', 'Curry', 'Salad', 'Soup']}
          words={draft.config?.vocabulary || []}
          onChange={(vocabulary) => patchConfig({ vocabulary: cleanCategories(vocabulary) })}
          outline={form.surface === 'canvas'}
        />
      )}
    </div>
  )
}

const TEMPLATE_OPTIONS = [
  ...GAME_TEMPLATES.flatMap((t) => (t.variants ? t.variants.map((v) => ({ value: v.id, label: `${t.label}: ${v.label}`, config: v.config })) : [{ value: t.id, label: t.label, config: t.config }])),
]

function GameConfig({ form }) {
  const { draft, setDraft, patchConfig, locks } = form
  const c = draft.config || {}
  const fmtId = useId()
  const winId = useId()
  if (locks?.game && form.mode === 'settings') {
    return (
      <ul className={s.reads}>
        <li className={s.readRow}>
          <span className={s.readTitle}>Played</span>
          <span className={s.readValue}>{c.format === 'solo' ? 'On my own' : 'Against someone'}</span>
        </li>
        <li className={s.readRow}>
          <span className={s.readTitle}>Scores</span>
          <span className={s.readValue}>{serializeFields(c.roundFields || []).map((f) => f.label).join(', ') || 'None'}</span>
        </li>
        <li className={s.readRow}>
          <span className={s.readTitle}>Who wins</span>
          <span className={s.readValue}>{c.scoring?.direction === 'low' ? 'Lowest score' : c.entryMode === 'cricket' ? 'By cricket rules' : 'Highest score'}</span>
        </li>
        <li>
          <LockNote>A game's scorecard is fixed once it is made. Duplicate it to start a new one.</LockNote>
        </li>
      </ul>
    )
  }
  const scoreKey = (rows) => serializeFields(rows).find((f) => NUMERIC_FIELD_TYPES.includes(f.type))?.key
  return (
    <div className={s.stack}>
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
      <div className={s.group}>
        <FieldLabel id={fmtId}>Played</FieldLabel>
        <Segmented
          kind="radio"
          labelledBy={fmtId}
          value={c.format === 'solo' ? 'solo' : 'versus'}
          items={[
            { value: 'versus', label: 'Against someone' },
            { value: 'solo', label: 'On my own' },
          ]}
          onChange={(format) => patchConfig({ format })}
        />
      </div>
      {c.entryMode === 'cricket' ? (
        <p className={s.note}>Cricket keeps its own scorecard: 20 down to 15, and the bull.</p>
      ) : (
        <>
          <FieldsEditor
            noun="Score"
            withTotals={false}
            fields={c.roundFields || []}
            onFields={(roundFields) => {
              const key = scoreKey(roundFields)
              patchConfig({ roundFields, scoring: key ? { aggregation: 'sum', direction: 'high', ...(c.scoring || {}), key } : undefined })
            }}
          />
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
                const key = c.scoring?.key || scoreKey(c.roundFields || [])
                if (key) patchConfig({ scoring: { aggregation: 'sum', ...(c.scoring || {}), key, direction } })
              }}
            />
          </div>
        </>
      )}
    </div>
  )
}

function SourceConfig({ form }) {
  const { draft, setDraft, online = true } = form
  const id = useId()
  const conn = draft.connection || {}
  const known = SOURCES.some((o) => o.value === conn.collection)
  const setConn = (p) => setDraft((d) => ({ ...d, connection: { ...(d.connection || { metric: 'count', dateField: 'createdAt' }), ...p } }))
  return (
    <div className={s.tight}>
      <div className={s.group}>
        <FieldLabel id={id}>What it counts</FieldLabel>
        <PickGroup labelledBy={id} options={SOURCES} value={known ? conn.collection : null} onChange={(collection) => setConn({ collection })} color={draft.color || 'grey'} columns={1} />
      </div>
      <Field
        label="Or the records' name"
        hint="The records' name from the other app, like app.bsky.feed.post. One day's records make one day's figure."
        value={known ? '' : conn.collection || ''}
        placeholder="app.bsky.feed.post"
        spellCheck={false}
        autoComplete="off"
        onChange={(e) => setConn({ collection: e.target.value.trim() })}
      />
      <Checkbox
        label="Bring in the past too"
        description={
          online
            ? 'Days before today are added once it is made. Without this it starts counting from today.'
            : "Days before today come in once it is made, which needs a connection. You're offline, so bring them in from its settings later."
        }
        checked={!!draft.connectionBackfill && online}
        disabled={!online}
        onChange={(e) => setDraft((d) => ({ ...d, connectionBackfill: e.target.checked }))}
      />
    </div>
  )
}

function PolarityConfig({ form }) {
  const { draft, setDraft } = form
  const id = useId()
  return (
    <div className={s.group}>
      <FieldLabel id={id}>Is it something to do, or to stop?</FieldLabel>
      <Segmented
        kind="radio"
        labelledBy={id}
        value={draft.config?.polarity === 'bad' ? 'bad' : 'good'}
        items={[
          { value: 'good', label: 'To do' },
          { value: 'bad', label: 'To stop' },
        ]}
        onChange={(polarity) => setDraft((d) => setPolarity(d, polarity))}
      />
    </div>
  )
}

/**
 * The kind's own settings, after the unit and the picks: a yes or no's
 * direction (create only), a rating's range and words, a timer's categories,
 * a list's style and words, a form's columns and totals, a project's steps
 * and due date, a game's scorecard, and what another app counts.
 */
export function KindConfig({ form, linkedName }) {
  const { draft, setDraft, patchConfig, mode, locks } = form
  const k = kindOf(draft)
  if (k === 'yesno') return mode === 'settings' ? null : <PolarityConfig form={form} />
  if (k === 'rating') return <RatingEditor form={form} />
  if (k === 'time') {
    return (
      <WordsEditor
        label="Categories"
        addLabel="Add a category"
        placeholder={['Fiction', 'Non-fiction', 'Practice', 'Work']}
        hint={form.categoryNote || 'A session can go in one, like Fiction or Non-fiction.'}
        words={draft.config?.categories || []}
        onChange={(categories) => patchConfig({ categories: cleanCategories(categories) })}
        outline={form.surface === 'canvas'}
      />
    )
  }
  if (k === 'notes') return <NotesConfig form={form} />
  if (k === 'form') {
    return (
      <FieldsEditor
        fields={draft.config?.fields || []}
        rollups={draft.config?.rollups || []}
        lockedKeys={locks?.fieldKeys}
        storedKeys={form.storedKeys}
        storedRollupKeys={form.storedRollupKeys}
        onFields={(fields) => setDraft((d) => setColumns(d, fields))}
        onRollups={(rollups) => setDraft((d) => setTotals(d, rollups))}
      />
    )
  }
  if (k === 'project') {
    return (
      <div className={s.stack}>
        <StepsEditor steps={draft.config?.milestones || []} onChange={(milestones) => patchConfig({ milestones })} linkedName={linkedName} />
        <Field label="Finish by" note="optional" type="date" value={draft.config?.targetDate || ''} onChange={(e) => patchConfig({ targetDate: e.target.value })} />
      </div>
    )
  }
  if (k === 'game') return <GameConfig form={form} />
  if (k === 'auto') return mode === 'settings' ? null : <SourceConfig form={form} />
  return null
}

/** Everything about how it is logged, in D8's order: unit and precision, the picks, then the kind's own. */
export default function InputFields({ form, linkedName }) {
  const k = kindOf(form.draft)
  return (
    <>
      <UnitPrecision form={form} />
      {(k === 'amount' || k === 'count') && <PicksEditor form={form} />}
      <KindConfig form={form} linkedName={linkedName} />
    </>
  )
}
