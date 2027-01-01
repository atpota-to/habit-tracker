// A form's columns and totals (a workout: exercise, sets, reps, weight, and
// a "volume" total), and a game's score columns. Each column is a sunken
// card of fields; a column that already holds data keeps its type and
// precision (fixed once you log, spec §7). A total is arithmetic over the
// number columns, checked by the one rollup parser as it is typed.
//
// A form's number column can measure (D-24, P8.1): the same Measures select
// and unit an amount has (the pieces here are shared with InputFields; no
// artboard, built from Select and Button). It is fixed with the column's
// type once it holds data, its unit and how precise (D-54) staying open. A
// total's measure is worked out from what it multiplies (utils/dataset.js),
// never chosen.
//
// A form's duration column names its unit (P8.2): min, h or s, so a
// metric reads its figures as time (Pace and Speed beside a distance, a
// total in hours and minutes). A new one counts minutes. It is fixed with
// the column's type once it holds data: a minute read as an hour would
// change every figure logged. A game's duration column is left as it was.
//
// A form's column says who can see its values (D-26, P8.3): Who can see it,
// drawn last in its card, after Required, from the tracker's own pattern
// (WhoFields' ChoiceGroup and ChoiceCards in the same three words; no
// artboard draws it). It offers what trackerForm.columnVisibilityChoice
// gives (never more than the tracker shows; A private space only where
// spaces work; nothing in a space) and stays open once the column holds
// rows: a change applies to rows logged from then on, which it says. A game
// passes no `privacy`, so its score columns never show it.
import { forwardRef, useId, useMemo, useRef } from 'react'
import { Button, Checkbox, Field, FieldLabel, Icons, Segmented, Select, Stepper } from '../../../ui'
import { FIELD_TYPES, isValidExpr, numericFieldKeys, serializeFields, slug } from '../../../utils/dataset.js'
import { columnMeasure, columnPrivacy, columnVisibilityChoice, pickColumnVisibility, precisionOptions } from '../../../utils/trackerForm.js'
import { ownFieldVisibility } from '../../../utils/fieldPrivacy.js'
import { DIMENSIONS, DIMENSION_ORDER, placesOffered, recogniseUnit, unitsForDimension } from '../../../utils/units.js'
import { durationUnitSeconds } from '../../../utils/trackerMetrics.js'
import { generateRkey } from '../../../utils/tid.js'
import WordsEditor from './WordsEditor.jsx'
import { ColumnVisibility } from './WhoFields.jsx'
import s from './Form.module.css'

const MAX_FIELDS = 32
const MAX_ROLLUPS = 16

export function blankColumn() {
  return {
    id: generateRkey(),
    key: '',
    label: '',
    type: 'number',
    unit: '',
    scale: 0,
    rating: { min: 1, max: 5, labels: [] },
    vocabulary: [],
    required: false,
  }
}

const TYPE_OPTIONS = FIELD_TYPES.map((t) => ({ value: t.id, label: t.label }))
const TYPE_WORDS = Object.fromEntries(FIELD_TYPES.map((t) => [t.id, t.label]))

// Examples for an empty column, by place (a workout's, D2c), and a unit only
// where the column's name asks for one: no "kg" under Sets or Reps.
const NAME_EXAMPLES = ['Exercise', 'Sets', 'Reps', 'Weight']
function unitExample(name, noun) {
  if (noun === 'Score') return 'points'
  const n = String(name || '').toLowerCase()
  if (/weight|load|lift/.test(n)) return 'kg'
  if (/distance/.test(n)) return 'km'
  if (/calorie/.test(n)) return 'kcal'
  return undefined
}

/** What it measures (D-24): Something else (a typed unit), or a dimension. */
export const MEASURE_OPTIONS = [{ value: '', label: 'Something else' }, ...DIMENSION_ORDER.map((id) => ({ value: id, label: DIMENSIONS[id].label }))]

/** A dimension's units, each its own id ("km", "mi"). */
export const unitOptions = (dimension) => unitsForDimension(dimension).map((id) => ({ value: id, label: id }))

/** "Measure as distance": a typed unit the app knows, offered (mass reads "weight"). */
export function measureOfferWords(dimension) {
  return `Measure as ${DIMENSIONS[dimension].label.toLowerCase()}`
}

/** "Measures · fixed once you log": said while a measure is chosen and still open. */
export const MEASURE_FIXED_NOTE = 'fixed once you log'

/**
 * The Measures select (an amount's, or a form column's): a field with its
 * label above, like the Unit and How precise beside it. `note` follows the
 * label ("Measures · fixed once you log") and is part of its name. Keep it
 * in one place whatever it measures, so choosing keeps its focus. The ref is
 * the <select>.
 */
export const MeasuresSelect = forwardRef(function MeasuresSelect({ value, onChange, note }, ref) {
  const id = useId()
  const labelId = `${id}-label`
  return (
    <div className={s.group}>
      <FieldLabel id={labelId} htmlFor={id} note={note || undefined}>
        Measures
      </FieldLabel>
      <Select ref={ref} id={id} aria-labelledby={labelId} look="field" value={value || ''} options={MEASURE_OPTIONS} onChange={onChange} />
    </div>
  )
})

/** A measured unit's select: the units of what it measures, a field in the free-text Unit's place. */
export function MeasuredUnit({ dimension, value, onChange }) {
  const id = useId()
  return (
    <div className={s.group}>
      <FieldLabel htmlFor={id}>Unit</FieldLabel>
      <Select id={id} label="Unit" look="field" value={value} options={unitOptions(dimension)} onChange={onChange} />
    </div>
  )
}

/**
 * A measured amount's or column's Unit with How precise beside it (D-54), as
 * a typed unit has: `measure` is trackerForm's draftMeasure or columnMeasure.
 * Neither changes a stored figure, so neither is ever locked.
 */
export function MeasuredPair({ measure, onUnit, onPlaces, surface }) {
  const { dimension, unit, places } = measure
  return (
    <div className={s.pair}>
      <div className={s.pairNarrow}>
        <MeasuredUnit dimension={dimension} value={unit} onChange={onUnit} />
      </div>
      <div className={s.pairWide}>
        <PrecisionField value={places} offered={placesOffered(unit, dimension)} onChange={onPlaces} surface={surface} note={null} />
      </div>
    </div>
  )
}

/**
 * "Measure as distance", for a typed unit the app knows (`offer` from
 * units.recogniseUnit); nothing without one. Taking it takes the button
 * away, so focus moves to `focusRef` (the Measures select it set).
 */
export function MeasureOffer({ offer, onMeasure, focusRef }) {
  if (!offer) return null
  const take = () => {
    onMeasure(offer.dimension, offer.unit)
    if (focusRef) requestAnimationFrame(() => focusRef.current?.focus())
  }
  return (
    <div>
      <Button variant="outline" size="sm" onClick={take}>
        {measureOfferWords(offer.dimension)}
      </Button>
    </div>
  )
}

/**
 * A form's duration column's units, each its own word as a figure prints it
 * ("72 min") and as it is stored, the way a measured column's select reads
 * "km": short enough for the Unit beside How precise on a phone.
 */
export const DURATION_UNITS = ['min', 'h', 's'].map((id) => ({ value: id, label: id }))
/** What a new duration column counts until its owner picks another. */
export const DEFAULT_DURATION_UNIT = 'min'

// The units offered, and the one a column holds when it isn't one of them
// (a record made elsewhere: "mins", or none at all), so the select shows it.
function durationUnitOptions(unit) {
  return DURATION_UNITS.some((o) => o.value === unit) ? DURATION_UNITS : [{ value: unit, label: unit || 'None' }, ...DURATION_UNITS]
}

/** A duration column's Unit select (a form's): min, h or s, a field in the free-text Unit's place. */
function DurationUnit({ value, onChange }) {
  const id = useId()
  return (
    <div className={s.group}>
      <FieldLabel htmlFor={id}>Unit</FieldLabel>
      <Select id={id} label="Unit" look="field" value={value} options={durationUnitOptions(value)} onChange={onChange} />
    </div>
  )
}

// A column given another type: only a number measures, so the keys go. A
// form's column made a duration counts minutes unless its unit already
// names a time (`timeUnit`: a form's, never a game's).
function withType(row, type, { timeUnit = false } = {}) {
  let out = { ...row, type }
  if (type !== 'number' && (row.dimension !== undefined || row.unitPick !== undefined)) {
    const { dimension, unitPick, precision, ...rest } = out
    out = rest
  }
  if (timeUnit && type === 'duration' && durationUnitSeconds(out.unit) == null) out = { ...out, unit: DEFAULT_DURATION_UNIT }
  return out
}

function Column({ row, index, onChange, onRemove, canRemove, locked, keepKey, noun, measures = false, onMeasure, onPlaces, privacy = null, stored, rows = 0 }) {
  const headId = useId()
  const measuresRef = useRef(null)
  const hasPrecision = row.type === 'number' || row.type === 'duration'
  const nameExample = noun === 'Score' ? 'Points' : NAME_EXAMPLES[index]
  const set = (p) => onChange({ ...row, ...p })
  const name = row.label?.trim() || `${noun} ${index + 1}`
  // A number column that measures (a form's, not a game's): its unit is a
  // select, with how precise it is read beside it. One that holds data keeps
  // what it measures; a free-text one with data stays as it always was.
  const isNumber = (row.type || 'number') === 'number'
  const cm = measures && isNumber ? columnMeasure(row) : null
  const canMeasure = measures && isNumber && !locked
  const measure = (dimension, unit = null) => onMeasure?.(row.id, dimension, unit)
  // A form's duration column names its unit (min, h, s); a stored one
  // without a unit, and a game's, read as they always have.
  const timeUnit = measures && row.type === 'duration'
  const durationUnit = String(row.unit || '').trim()
  const lockedUnit = locked && timeUnit && durationUnit !== ''
  // The list item stays a list item (a list holds items); the group inside
  // it names its fields by the column ("Exercise, Name").
  return (
    <li>
      <div className={s.item} role="group" aria-labelledby={headId}>
        <div className={s.itemHead}>
          <h3 id={headId} className={s.itemTitle}>
            {name}
          </h3>
          {canRemove && (
            <Button variant="text" size="sm" icon={<Icons.close size={16} />} onClick={onRemove} aria-label={`Remove ${name}`}>
              Remove
            </Button>
          )}
        </div>
        <Field
          label="Name"
          value={row.label}
          maxLength={64}
          autoComplete="off"
          placeholder={nameExample}
          onChange={(e) => {
            const label = e.target.value
            // A new column's key is made from its name; a stored one keeps its
            // key, which entries, totals and a goal already point at.
            set(keepKey ? { label } : { label, key: slug(label) })
          }}
        />
        {locked ? (
          <div className={s.tight}>
            <div className={s.readRow}>
              <span className={s.readTitle}>Type</span>
              <span className={s.readValue}>{TYPE_WORDS[row.type || 'number'] || 'Number'}</span>
            </div>
            {cm && (
              <div className={s.readRow}>
                <span className={s.readTitle}>Measures</span>
                <span className={s.readValue}>{DIMENSIONS[cm.dimension].label}</span>
              </div>
            )}
            {lockedUnit && (
              <div className={s.readRow}>
                <span className={s.readTitle}>Unit</span>
                <span className={s.readValue}>{durationUnit}</span>
              </div>
            )}
            {row.type === 'rating' && (
              <div className={s.readRow}>
                <span className={s.readTitle}>From</span>
                <span className={s.readValue}>{`${Number(row.rating?.min ?? 1)} to ${Number(row.rating?.max ?? 5)}`}</span>
              </div>
            )}
            {/* One lock line for the column: its type, and its range, precision, unit or what it measures where it has one. */}
            <p className={s.lock}>
              <Icons.lock size={14} />
              <span>
                {cm
                  ? 'Type and what it measures are fixed once you log'
                  : lockedUnit
                    ? 'Type, unit and precision are fixed once you log'
                    : `${hasPrecision ? 'Type and precision are fixed' : 'Fixed'} once you ${noun === 'Score' ? 'play' : 'log'}`}
              </span>
            </p>
          </div>
        ) : (
          <Select label="Type" lead="Type" look="outline" value={row.type || 'number'} options={TYPE_OPTIONS} onChange={(type) => onChange(withType(row, type, { timeUnit: measures }))} />
        )}
        {canMeasure && <MeasuresSelect ref={measuresRef} value={cm?.dimension || ''} note={cm ? MEASURE_FIXED_NOTE : undefined} onChange={(dim) => measure(dim)} />}
        {cm && onPlaces && <MeasuredPair measure={cm} onUnit={(unit) => measure(cm.dimension, unit)} onPlaces={(places) => onPlaces(row.id, places)} surface="sunken" />}
        {!cm && (row.type === 'number' || row.type === 'duration') && (
          <div className={s.pair}>
            {row.type === 'number' && (
              <div className={s.pairNarrow}>
                <Field
                  label="Unit"
                  value={row.unit || ''}
                  maxLength={16}
                  placeholder={unitExample(row.label || nameExample, noun)}
                  autoComplete="off"
                  onChange={(e) => set({ unit: e.target.value })}
                />
              </div>
            )}
            {timeUnit && !locked && (
              <div className={s.pairNarrow}>
                <DurationUnit value={durationUnit} onChange={(unit) => set({ unit })} />
              </div>
            )}
            <div className={s.pairWide}>
              <PrecisionField value={row.scale || 0} onChange={(scale) => set({ scale })} locked={locked} surface="sunken" note={locked ? null : undefined} />
            </div>
          </div>
        )}
        {canMeasure && !cm && <MeasureOffer offer={recogniseUnit(row.unit)} onMeasure={measure} focusRef={measuresRef} />}
        {row.type === 'rating' && !locked && (
          <div className={s.stepperPair}>
            <div>
              <span className={s.miniLabel}>From</span>
              <Stepper label="Lowest" value={Number(row.rating?.min ?? 1)} min={0} max={9} surface="page" onChange={(min) => set({ rating: { ...row.rating, min, max: Math.max(min + 1, Number(row.rating?.max ?? 5)) } })} />
            </div>
            <div>
              <span className={s.miniLabel}>To</span>
              <Stepper label="Highest" value={Number(row.rating?.max ?? 5)} min={Number(row.rating?.min ?? 1) + 1} max={10} surface="page" onChange={(max) => set({ rating: { ...row.rating, max } })} />
            </div>
          </div>
        )}
        {row.type === 'choice' && (
          <WordsEditor label="Choices" addLabel="Add a choice" words={row.vocabulary || []} onChange={(vocabulary) => set({ vocabulary })} placeholder={['Squat', 'Bench', 'Deadlift', 'Row']} />
        )}
        <Checkbox label="Required" description="A row can't be logged without it." checked={!!row.required} onChange={(e) => set({ required: e.target.checked })} />
        <ColumnWho row={row} privacy={privacy} stored={stored} locked={locked} rows={rows} onChange={onChange} />
      </div>
    </li>
  )
}

/**
 * A form column's Who can see it (P8.3), last in its card: what
 * trackerForm.columnVisibilityChoice offers for the column, read against
 * `privacy` and what it holds now (`stored`, settings), saying where logged
 * rows' values stay once it moves (`locked`: it holds rows, `rows` of them);
 * nothing when it offers no choice. A workout's cards (WorkoutEditor.jsx)
 * draw it the same way. `onChange` gets the column row with its choice.
 */
export function ColumnWho({ row, privacy = null, stored, locked = false, rows = 0, onChange }) {
  // Who can see its values (a form's; `stored`: what the column holds now, in settings).
  const seen = privacy ? { ...columnPrivacy(privacy, row.key), stored } : null
  const who = seen ? columnVisibilityChoice(row, seen) : null
  if (!who) return null
  const moved = locked && stored !== undefined && ownFieldVisibility(row) !== stored
  return (
    <ColumnVisibility
      value={who.value}
      options={who.options}
      moved={moved}
      from={stored}
      rows={rows}
      name={row.label?.trim() || ''}
      unavailable={who.unavailable}
      onChange={(v) => onChange(pickColumnVisibility(row, v, seen))}
    />
  )
}

/**
 * "How precise" for a number (a Segmented radio, 5 | 5.2 | 5.25), with its
 * lock. `note` null drops "fixed once you log" where a lock line beside it
 * says so already (a stored column's). `offered` names the places a measured
 * unit takes.
 */
export function PrecisionField({ value = 0, onChange, offered = null, locked = false, surface = 'page', note = 'fixed once you log' }) {
  const id = useId()
  const items = precisionOptions(value, offered).map((o) => ({ ...o, disabled: locked && o.value !== value }))
  return (
    <div className={s.group}>
      <FieldLabel id={id} note={note || undefined}>
        How precise
      </FieldLabel>
      <Segmented kind="radio" labelledBy={id} value={value} onChange={onChange} items={items} surface={surface} />
    </div>
  )
}

function Total({ row, index, onChange, onRemove, keys, keepKey }) {
  const headId = useId()
  const set = (p) => onChange({ ...row, ...p })
  const name = row.label?.trim() || `Total ${index + 1}`
  const expr = String(row.expr || '').trim()
  const bad = expr !== '' && !isValidExpr(expr, keys)
  return (
    <li>
      <div className={s.item} role="group" aria-labelledby={headId}>
        <div className={s.itemHead}>
          <h3 id={headId} className={s.itemTitle}>
            {name}
          </h3>
          <Button variant="text" size="sm" icon={<Icons.close size={16} />} onClick={onRemove} aria-label={`Remove ${name}`}>
            Remove
          </Button>
        </div>
        <Field
          label="Name"
          value={row.label || ''}
          maxLength={40}
          placeholder="Volume"
          autoComplete="off"
          onChange={(e) => {
            // A stored total keeps its key (a goal or a chart may name it).
            const label = e.target.value
            set(keepKey ? { label } : { label, key: slug(label) })
          }}
        />
        <Field
          label="Worked out as"
          value={row.expr || ''}
          maxLength={200}
          placeholder={keys.length >= 2 ? `${keys[0]} * ${keys[1]}` : 'sets * reps'}
          autoComplete="off"
          spellCheck={false}
          error={bad ? `Use the number columns with + - * /, like ${keys.slice(0, 3).join(' * ') || 'sets * reps'}.` : undefined}
          onChange={(e) => set({ expr: e.target.value })}
        />
      </div>
    </li>
  )
}

/**
 * @param {{ fields: object[], rollups?: object[], onFields: Function, onRollups?: Function,
 *   lockedKeys?: Set<string>, storedKeys?: Set<string>, storedRollupKeys?: Set<string>,
 *   noun?: string, withTotals?: boolean, minFields?: number, keepKeys?: Set<string>,
 *   measures?: boolean, onMeasure?: (rowId: string, dimension: string, unit?: string) => void }} props
 *   storedKeys / storedRollupKeys: the columns and totals already stored, which
 *   keep their keys when renamed; keepKeys: columns that can't be removed (a
 *   game's scored column once matches exist; the caller says why);
 *   measures: a number column can measure (a form's, D-24; a game's never),
 *   each change through onMeasure (trackerForm.setColumnMeasure, so a goal
 *   bound to the column moves with it), and a duration column names its
 *   unit (min, h or s; P8.2), so a metric reads it as time;
 *   onPlaces: a measured column's Unit and How precise are offered (D-54);
 *   without it neither is, as for a challenge's form, which everyone reads
 *   in their own units (D-57);
 *   privacy: a form's column says who can see it (P8.3): `{ visibility,
 *   inSpace, privateOffered }` (trackerForm.columnVisibilityChoice), none
 *   for a game; storedVisibility: a Map of each stored column's key to its
 *   visibility now (settings), so a choice made and undone saves nothing
 *   and a column holding rows says they stay where they are; loggedRows:
 *   how many rows are logged (settings only; 0 in New tracker), so that
 *   note can count them ("The 15 rows already logged keep their …")
 */
export default function FieldsEditor({
  fields = [],
  rollups = [],
  onFields,
  onRollups,
  lockedKeys = new Set(),
  storedKeys = new Set(),
  storedRollupKeys = new Set(),
  noun = 'Column',
  withTotals = true,
  minFields = 1,
  keepKeys = new Set(),
  measures = false,
  onMeasure,
  onPlaces,
  privacy = null,
  storedVisibility = null,
  loggedRows = 0,
}) {
  const keys = useMemo(() => numericFieldKeys(fields), [fields])
  const named = useMemo(() => serializeFields(fields), [fields])
  const update = (i, row) => onFields(fields.map((f, j) => (j === i ? row : f)))
  const remove = (i) => onFields(fields.filter((_, j) => j !== i))
  return (
    <div className={s.stack}>
      <ul className={s.list} aria-label={`${noun}s`}>
        {fields.map((row, i) => (
          <Column
            key={row.id || i}
            row={row}
            index={i}
            noun={noun}
            locked={!!row.key && lockedKeys.has(row.key)}
            keepKey={!!row.key && storedKeys.has(row.key)}
            canRemove={fields.length > minFields && !(row.key && keepKeys.has(row.key))}
            onChange={(r) => update(i, r)}
            onRemove={() => remove(i)}
            measures={measures}
            onMeasure={onMeasure}
            onPlaces={onPlaces}
            privacy={privacy}
            stored={row.key && storedVisibility?.has(row.key) ? storedVisibility.get(row.key) : undefined}
            rows={loggedRows}
          />
        ))}
      </ul>
      {fields.length < MAX_FIELDS && (
        <div>
          <Button variant="outline" size="sm" icon={<Icons.plus size={16} />} onClick={() => onFields([...fields, blankColumn()])}>
            Add a {noun.toLowerCase()}
          </Button>
        </div>
      )}
      {withTotals && (
        <div className={s.tight}>
          <span className={s.miniLabel}>Totals</span>
          {keys.length === 0 ? (
            <p className={s.note}>Add a number column to work out a total, like sets times reps.</p>
          ) : (
            <p className={s.note}>Worked out for each row from the number columns: {named.filter((f) => keys.includes(f.key)).map((f) => f.key).join(', ')}.</p>
          )}
          {rollups.length > 0 && (
            <ul className={s.list} aria-label="Totals">
              {rollups.map((r, i) => (
                <Total
                  key={r.id || i}
                  row={r}
                  index={i}
                  keys={keys}
                  keepKey={!!r.key && storedRollupKeys.has(r.key)}
                  onChange={(nr) => onRollups(rollups.map((x, j) => (j === i ? nr : x)))}
                  onRemove={() => onRollups(rollups.filter((_, j) => j !== i))}
                />
              ))}
            </ul>
          )}
          {keys.length > 0 && rollups.length < MAX_ROLLUPS && (
            <div>
              <Button variant="outline" size="sm" icon={<Icons.plus size={16} />} onClick={() => onRollups([...rollups, { id: generateRkey(), key: '', label: '', expr: '' }])}>
                Add a total
              </Button>
            </div>
          )}
        </div>
      )}
    </div>
  )
}
