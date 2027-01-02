// How a tracker is logged: the settings each kind has (D8 for an amount: the
// unit, how precise, the quick picks; the rest from data-map §6.7 and §6.8).
// The same pieces serve New tracker's details step, its one page and a
// tracker's settings; what a tracker with entries can no longer change says
// why (spec §7, "fixed once you log").
//
// Measures (D-24, P8.1): an amount, and a form's number column, can measure
// a distance, a weight… (a Measures select before the unit; no artboard, so
// built from Select, Button and the read row and lock patterns here). Then
// its unit is a select of that dimension's units, with how precise it is
// read beside it (D-54, never locked: no stored figure changes); a typed unit
// the app knows is offered as one ("Measure as distance"), never applied.
import { useEffect, useId, useRef, useState } from 'react'
import { Button, Field, FieldLabel, Icons, Segmented, Select, Stepper } from '../../../ui'
import { MAX_RATING_LABELS, cleanCategories } from '../../../utils/trackerDraft.js'
import { lockNote } from '../../../utils/trackerSettings.js'
import { DIMENSIONS, recogniseUnit } from '../../../utils/units.js'
import { metricsOnInputSwitch } from '../../../utils/metricForm.js'
import {
  NOTE_STYLES,
  NUMBER_INPUTS,
  draftMeasure,
  inputWords,
  kindOf,
  setColumnMeasure,
  setColumnPlaces,
  setColumns,
  setMeasure,
  setMeasureUnit,
  setNoteStyle,
  setPlaces,
  setPolarity,
  setPrecision,
  setTotals,
  tapAddsWords,
  tapStep,
} from '../../../utils/trackerForm.js'
import FieldsEditor, { MEASURE_FIXED_NOTE, MeasureOffer, MeasuredPair, MeasuresSelect, PrecisionField } from './FieldsEditor.jsx'
import PicksEditor from './PicksEditor.jsx'
import StepsEditor from './StepsEditor.jsx'
import WordsEditor from './WordsEditor.jsx'
import CategoryEditor from './CategoryEditor.jsx'
import GameEditor from './GameEditor.jsx'
import WorkoutEditor from './WorkoutEditor.jsx'
import LibraryDraftFields from '../../library/LibraryDraftFields.jsx'
import { LIBRARY_IDS, libraryOf } from '../../../utils/library.js'
import { ConnectionDraftFields, autoUnitHint } from './ConnectionFields.jsx'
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

/** The unit and how precise (an amount), or the unit and, under it, what each tap adds (a count). D8. */
export function UnitPrecision({ form }) {
  const measuresRef = useRef(null)
  const { draft, patchConfig, setDraft, locks } = form
  const k = kindOf(draft)
  if (k !== 'amount' && k !== 'count' && k !== 'auto') return null
  const c = draft.config || {}
  const scaleLocked = !!locks?.scale
  // An amount says what it measures: changeable until it is logged (and
  // then fixed, said beside Measures once a dimension is chosen, as How
  // precise says it for a typed unit). Once logged, a measured one reads it
  // under How it's logged (HowLogged) and keeps its unit and how precise open
  // (neither changes a stored figure); a free-text one stays as it always was.
  const dm = k === 'amount' ? draftMeasure(draft) : null
  const canMeasure = k === 'amount' && !locks?.dimension
  const measure = (dim, unit = null) => setDraft((d) => setMeasure(d, dim, unit))
  const offer = canMeasure && !dm ? recogniseUnit(c.unit) : null
  return (
    <div className={s.tight}>
      {/* The one Measures select, first whatever it measures, so choosing keeps its focus. */}
      {canMeasure && <MeasuresSelect ref={measuresRef} value={dm?.dimension || ''} note={dm ? MEASURE_FIXED_NOTE : undefined} onChange={(dim) => measure(dim)} />}
      {dm ? (
        <MeasuredPair measure={dm} onUnit={(unit) => setDraft((d) => setMeasureUnit(d, unit))} onPlaces={(places) => setDraft((d) => setPlaces(d, places))} />
      ) : (
        <div className={s.pair}>
          <div className={k === 'count' ? s.pairWide : s.pairNarrow}>
            <Field
              label="Unit"
              value={c.unit || ''}
              maxLength={16}
              placeholder={k === 'count' ? 'glasses' : k === 'amount' ? 'km' : autoUnitHint(draft.connection)}
              autoComplete="off"
              onChange={(e) => patchConfig({ unit: e.target.value })}
            />
          </div>
          {/* Counting records is whole numbers: only a total has a precision. */}
          {k !== 'count' && (k !== 'auto' || draft.connection?.metric === 'sum') && (
            <div className={s.pairWide}>
              <PrecisionField value={Number(c.scale) || 0} locked={scaleLocked} onChange={(scale) => setDraft((d) => setPrecision(d, scale))} />
            </div>
          )}
        </div>
      )}
      {k === 'count' && <CountStep form={form} />}
      <MeasureOffer offer={offer} onMeasure={measure} focusRef={measuresRef} />
    </div>
  )
}

/**
 * What each tap adds (spec §10.95): a sentence, its figure behind Change. Most
 * counts go up by one, and a large 1 to turn up, the only figure in New
 * tracker's details, was taken for the goal, which the next step asks for.
 */
function CountStep({ form }) {
  const { draft, patchConfig } = form
  const id = useId()
  const fieldRef = useRef(null)
  const [open, setOpen] = useState(false)
  useEffect(() => {
    if (open) fieldRef.current?.focus()
  }, [open])
  if (!open) {
    return (
      <div className={s.tapRow}>
        <span className={s.tapWords}>{tapAddsWords(draft)}</span>
        <Button variant="outline" size="sm" aria-label="Change what each tap adds" onClick={() => setOpen(true)}>
          Change
        </Button>
      </div>
    )
  }
  const step = tapStep(draft)
  const unit = (draft.config?.unit || '').trim()
  // Change opened it, so a phone keeps the focus (utils/mobileAutofocus.js).
  return (
    <div className={s.group} data-tap-focus="">
      <FieldLabel id={id}>Each tap adds</FieldLabel>
      <Stepper ref={fieldRef} label="Each tap adds" value={step} unit={step === 1 ? undefined : unit || undefined} lessLabel="1 less" moreLabel="1 more" min={1} max={100} surface="page" onChange={(v) => patchConfig({ step: v })} />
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
        label="Logged as"
        lead="Logged as"
        look="outline"
        value={draft.inputMethod}
        options={NUMBER_INPUTS}
        onChange={(inputMethod) =>
          setDraft((d) => {
            const config = { ...(d.config || {}) }
            if (inputMethod === 'rating' && !config.rating) config.rating = { min: 1, max: 5, labels: [] }
            if (inputMethod !== 'value') {
              config.scale = 0
              // Only an amount measures (D-24).
              delete config.dimension
              delete config.unitPick
              delete config.precision
            }
            // Its metrics (D-26): none on a yes or no or a rating; an amount's
            // targets go when it becomes a count, or back (another precision).
            const metrics = Array.isArray(d.metrics) ? { metrics: metricsOnInputSwitch(d.metrics, d.inputMethod, inputMethod) } : {}
            return { ...d, inputMethod, config, goal: null, ...metrics }
          })
        }
      />
    )
  }
  // A measured amount, once logged, reads what it measures here too: both
  // rows over the one lock line (its unit stays open, in UnitPrecision).
  const dm = locks?.dimension && kindOf(draft) === 'amount' ? draftMeasure(draft) : null
  return (
    <div className={s.tight}>
      <div className={s.readRow} id={id}>
        <span className={s.readTitle}>How it's logged</span>
        <span className={s.readValue}>{inputWords(draft)}</span>
      </div>
      {dm && (
        <div className={s.readRow}>
          <span className={s.readTitle}>Measures</span>
          <span className={s.readValue}>{DIMENSIONS[dm.dimension].label}</span>
        </div>
      )}
      {/* One that logs itself changes under From another app, not here. */}
      {/* Books, Films and Coffee are kept in their app and never logged by hand: the row says where. */}
      {draft.connection ? !libraryOf(draft) && <LockNote>Disconnect it under From another app to log it by hand.</LockNote> : locked && <LockNote count={locks.count} />}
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
 * a list's style and words, a form's columns and totals, a workout's known
 * columns turned on and off (D-28: never FieldsEditor, so no retyping,
 * renaming, columns of its own or totals; the owner's Unit pin for a
 * measured column is in WorkoutEditor's column cards, and its Routes after
 * them, both in settings), a
 * project's steps and due date, a game's scorecard, and what another app
 * counts. `form.shared`: it sets up a challenge everyone joins (D-57), so
 * what is a tracker's own is left out (a step's link, its finish by, its past
 * brought in, a measured column's unit and how precise it is read).
 */
export function KindConfig({ form, linkedName }) {
  const { draft, setDraft, patchConfig, mode, locks } = form
  const k = kindOf(draft)
  if (k === 'yesno') return mode === 'settings' ? null : <PolarityConfig form={form} />
  if (k === 'rating') return <RatingEditor form={form} />
  if (k === 'time') {
    // Raw words while editing (a row being renamed may be blank for a moment); Save cleans them.
    return (
      <CategoryEditor
        hint={form.categoryNote || 'A session can go in one, like Fiction or Non-fiction.'}
        words={draft.config?.categories || []}
        sessions={mode === 'settings' ? locks?.count || 0 : 0}
        onChange={(categories) => patchConfig({ categories })}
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
        measures
        onMeasure={(rowId, dimension, unit) => setDraft((d) => setColumnMeasure(d, rowId, dimension, unit))}
        onPlaces={form.shared ? undefined : (rowId, places) => setDraft((d) => setColumnPlaces(d, rowId, places))}
        privacy={form.privacy}
        storedVisibility={form.storedVisibility}
        loggedRows={mode === 'settings' ? locks?.count || 0 : 0}
      />
    )
  }
  if (k === 'workout') return <WorkoutEditor form={form} />
  if (k === 'project') {
    return (
      <div className={s.stack}>
        <StepsEditor steps={draft.config?.milestones || []} onChange={(milestones) => patchConfig({ milestones })} space={draft.space || null} links={!form.shared} />
        {!form.shared && <Field label="Finish by" note="optional" type="date" value={draft.config?.targetDate || ''} onChange={(e) => patchConfig({ targetDate: e.target.value })} />}
      </div>
    )
  }
  if (k === 'game') return <GameEditor form={form} />
  // From another app: its source, counts and import (P6.9); in a tracker's
  // settings that is its own section (ConnectionSection).
  if (k === 'auto') return mode === 'settings' ? null : <ConnectionDraftFields form={form} tried={!!form.tried} />
  // Books, Films and Coffee (D-31, D-82): their connection is fixed, so New tracker asks
  // only whether to count what is already there; settings read it under
  // From another app (LibrarySection).
  if (LIBRARY_IDS.includes(k)) return mode === 'settings' ? null : <LibraryDraftFields form={form} />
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
