// A form's columns and totals (a workout: exercise, sets, reps, weight, and
// a "volume" total), and a game's score columns. Each column is a sunken
// card of fields; a column that already holds data keeps its type and
// precision (fixed once you log, spec §7). A total is arithmetic over the
// number columns, checked by the one rollup parser as it is typed.
import { useId, useMemo } from 'react'
import { Button, Checkbox, Field, FieldLabel, Icons, Segmented, Select, Stepper } from '../../../ui'
import { FIELD_TYPES, isValidExpr, numericFieldKeys, serializeFields, slug } from '../../../utils/dataset.js'
import { precisionOptions } from '../../../utils/trackerForm.js'
import { generateRkey } from '../../../utils/tid.js'
import { clampText } from '../../../utils/trackerDraft.js'
import WordsEditor from './WordsEditor.jsx'
import s from './Form.module.css'

// A column's or a total's name, held to the lexicon's #field.label and
// #rollup.label: 40 graphemes and 80 bytes (40 CJK characters are 120).
const NAME_MAX = 40
const nameOf = (v) => clampText(v, NAME_MAX, 80)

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

function Column({ row, index, onChange, onRemove, canRemove, locked, keepKey, noun }) {
  const headId = useId()
  const hasPrecision = row.type === 'number' || row.type === 'duration'
  const nameExample = noun === 'Score' ? 'Points' : NAME_EXAMPLES[index]
  const set = (p) => onChange({ ...row, ...p })
  const name = row.label?.trim() || `${noun} ${index + 1}`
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
          maxLength={NAME_MAX}
          autoComplete="off"
          placeholder={nameExample}
          onChange={(e) => {
            const label = nameOf(e.target.value)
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
            {/* One lock line for the column: its type, and its precision where it has one. */}
            <p className={s.lock}>
              <Icons.lock size={14} />
              <span>{`${hasPrecision ? 'Type and precision are fixed' : 'Fixed'} once you ${noun === 'Score' ? 'play' : 'log'}`}</span>
            </p>
          </div>
        ) : (
          <Select label="Type" lead="Type" look="outline" value={row.type || 'number'} options={TYPE_OPTIONS} onChange={(type) => set({ type })} />
        )}
        {(row.type === 'number' || row.type === 'duration') && (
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
            <div className={s.pairWide}>
              <PrecisionField value={row.scale || 0} onChange={(scale) => set({ scale })} locked={locked} surface="sunken" note={locked ? null : undefined} />
            </div>
          </div>
        )}
        {row.type === 'rating' && (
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
      </div>
    </li>
  )
}

/**
 * "How precise" for a number (a Segmented radio, 5 | 5.2 | 5.25), with its
 * lock. `note` null drops "fixed once you log" where a lock line beside it
 * says so already (a stored column's).
 */
export function PrecisionField({ value = 0, onChange, locked = false, surface = 'page', note = 'fixed once you log' }) {
  const id = useId()
  const items = precisionOptions(value).map((o) => ({ ...o, disabled: locked && o.value !== value }))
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
          maxLength={NAME_MAX}
          placeholder="Volume"
          autoComplete="off"
          onChange={(e) => {
            // A stored total keeps its key (a goal or a chart may name it).
            const label = nameOf(e.target.value)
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
 *   noun?: string, withTotals?: boolean, minFields?: number, keepKeys?: Set<string> }} props
 *   storedKeys / storedRollupKeys: the columns and totals already stored, which
 *   keep their keys when renamed; keepKeys: columns that can't be removed (a
 *   game's scored column once matches exist; the caller says why)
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
