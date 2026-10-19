// "From another app" (plan P6.9; not drawn, built from D7 to D9 and the
// settings rows): connect a number tracker to records in your own repo.
//
//   Where it counts from   the collections in your repo as radio cards, the
//                          apps we know by name, searchable, and "Type a
//                          collection name" (checked against the NSID shape)
//   What it counts         how many, how many new ones, or a total, and for
//                          the last two the field it reads ("Suggest fields"
//                          reads a page of records and offers their paths)
//   Conditions and dates   AND-ed conditions (field, test, value) and the
//                          date that puts each record on a day
//   Preview                the whole collection read and counted: days,
//                          today, the last seven days, what only arrives
//                          with an import, and a cap
//   Bring in past history  off by default; an import only ever adds
//
// New tracker's details step and one page use `ConnectionDraftFields` over
// the tracker draft (choosing a source also names it); a tracker's settings
// use `ConnectionFields` over useConnectionEditor's draft. Every read is NET
// (hooks/useConnectionForm.js); nothing here writes.
import { useEffect, useId, useRef, useState } from 'react'
import { Button, Checkbox, ChoiceCard, ChoiceGroup, Disclosure, Field, Icons, Loading, MiniBars, PickGroup, SearchField, Select, Skeleton, SkeletonRow, SkeletonText } from '../../../ui'
import { useConnectionForm } from '../../../hooks/useConnectionForm.js'
import { FILTER_OPS, looksLikeNsid } from '../../../utils/connection.js'
import {
  addCondition,
  chooseMetric,
  chooseSource,
  conditionError,
  dateChoices,
  fieldChoices,
  last7Label,
  metricOptions,
  needsField,
  previewWords,
  refineMeta,
  removeCondition,
  sourceChoices,
  sourceOf,
  typedError,
  updateCondition,
  withMetric,
  withSource,
} from '../../../utils/connectionForm.js'
import { dayName } from '../../../utils/dates.js'
import { labelOf } from '../../../utils/labels.js'
import f from './Form.module.css'
import s from './Connection.module.css'

const TYPED = '__typed'
const SHORT_LIST = 6
const DAY_LETTER = ['S', 'M', 'T', 'W', 'T', 'F', 'S']

/** A unit's placeholder for a tracker that counts records: "posts", "plays" ('' for a total or new ones). */
export function autoUnitHint(connection) {
  return (connection?.metric || 'count') === 'count' ? sourceOf(connection?.collection).many : ''
}

/** The honest line under "Where it counts from". */
export const CONNECTION_HONESTY = 'It reads your own public records and catches up each time you open the app, not in the background.'

const SOURCE_ICONS = {
  'app.bsky.feed.post': Icons.bubble,
  'app.bsky.feed.like': Icons.heart,
  'app.bsky.feed.repost': Icons.share,
  'app.bsky.graph.follow': Icons.people,
  'fm.teal.alpha.feed.play': Icons.play,
}

function SourceIcon({ collection }) {
  const Icon = SOURCE_ICONS[collection] || Icons.plug
  return <Icon size={18} />
}

/* --------------------------------------------------------------- source */

function SourcePicker({ form, connection, onSource, tried }) {
  const [query, setQuery] = useState('')
  const [showAll, setShowAll] = useState(false)
  const [typing, setTyping] = useState(false)
  const [blurred, setBlurred] = useState(false)
  const collection = String(connection?.collection || '').trim()
  const all = sourceChoices(form.repo.collections)
  const listed = all.some((c) => c.value === collection)
  const typedMode = typing || (!!collection && !listed)
  // Once one is chosen the list folds to it, with a way to choose again.
  const [open, setOpen] = useState(!collection)
  const rootRef = useRef(null)
  // A tap folds the list; arrow keys walk the radios without folding it.
  const via = useRef('key')
  const folded = !open && !!collection
  const shown = folded ? [] : sourceChoices(form.repo.collections, { query })
  const visible = query || showAll ? shown : shown.slice(0, SHORT_LIST)
  // The chosen one stays in view when the list is folded or too short to show it.
  if (!query && listed && !visible.some((c) => c.value === collection)) visible.unshift(all.find((c) => c.value === collection))
  const value = typedMode ? TYPED : listed ? collection : null
  const err = typedMode ? typedError(collection) || ((tried || blurred) && !collection ? 'Type the collection name' : '') : ''

  return (
    <div ref={rootRef} onPointerDown={() => (via.current = 'pointer')} onKeyDown={() => (via.current = 'key')}>
      <ChoiceGroup
        legend="Where it counts from"
        value={value}
        onChange={(v) => {
          if (v === TYPED) {
            setTyping(true)
            return
          }
          setTyping(false)
          if (via.current === 'pointer') {
            setOpen(false)
            setQuery('')
          }
          onSource(v)
        }}
      >
        <p className={f.note}>{CONNECTION_HONESTY}</p>
        {!folded && all.length > SHORT_LIST && (
          <SearchField size="sm" label="Search your records" placeholder="Search: posts, plays" value={query} onChange={(e) => setQuery(e.target.value)} onClear={() => setQuery('')} />
        )}
        {form.repo.status === 'loading' && (
          <Loading label="Reading what's in your account">
            <SkeletonRow />
            <SkeletonRow />
          </Loading>
        )}
        {form.repo.status === 'offline' && !all.length && (
          <p className={f.note}>You're offline, so what's in your account can't be listed. Type a collection name, or come back online.</p>
        )}
        {form.repo.status === 'ready' && !all.length && <p className={f.note}>Nothing from another app is in your account yet. If you use one, type its collection name.</p>}
        {query && !shown.length && (
          <p className={f.note} role="status">
            Nothing matches. Type its collection name instead.
          </p>
        )}
        {visible.map((c) => (
          <ChoiceCard key={c.value} value={c.value} title={c.title} description={c.description} icon={<SourceIcon collection={c.value} />} />
        ))}
        {!query && !showAll && shown.length > visible.length && (
          <Button
            variant="text"
            size="sm"
            className={s.more}
            onClick={() => {
              setShowAll(true)
              // The button goes once all are shown: focus moves to the first one it revealed.
              requestAnimationFrame(() => rootRef.current?.querySelectorAll('input[type="radio"]')[visible.length]?.focus())
            }}
          >
            {`Show all ${shown.length}`}
          </Button>
        )}
        {folded && (
          <Button
            variant="text"
            size="sm"
            className={s.more}
            onClick={() => {
              setOpen(true)
              // The button goes with the fold: focus stays on the chosen one.
              requestAnimationFrame(() => rootRef.current?.querySelector('input:checked')?.focus())
            }}
          >
            Choose another
          </Button>
        )}
        {(!folded || typedMode) && (
          <ChoiceCard value={TYPED} title="Type a collection name" description="For an app that isn't listed" icon={<Icons.edit size={18} />}>
            {value === TYPED ? (
              <Field
                label="Collection name"
                placeholder="app.bsky.feed.post"
                value={collection}
                autoComplete="off"
                autoCapitalize="none"
                autoCorrect="off"
                spellCheck={false}
                error={err || undefined}
                hint={err ? undefined : 'Its records are named like app.bsky.feed.post.'}
                onBlur={() => setBlurred(true)}
                onChange={(e) => onSource(e.target.value.trim())}
              />
            ) : null}
          </ChoiceCard>
        )}
      </ChoiceGroup>
    </div>
  )
}

/* -------------------------------------------------------------- suggest */

/** "Suggest fields", or what it found and the picks to use one. */
function Suggestions({ form, source, options, value, onPick, label, none }) {
  const id = useId()
  const sample = form.sample
  if (sample.status === 'ready') {
    if (!options.length) return <p className={f.note}>{none}</p>
    return (
      <div className={s.suggest}>
        <span id={id} className={f.miniLabel}>
          {label}
        </span>
        <PickGroup labelledBy={id} options={options} value={value} onChange={onPick} color="grey" columns={2} className={s.paths} />
      </div>
    )
  }
  return (
    <div className={s.suggestRow}>
      <Button
        variant="secondary"
        size="sm"
        icon={<Icons.search size={16} />}
        busy={sample.status === 'loading'}
        busyLabel={`Reading a few ${source.many}`}
        disabled={!form.online}
        onClick={form.suggest}
      >
        Suggest fields
      </Button>
      {!form.online && <span className={f.note}>Needs a connection</span>}
      {sample.status === 'error' && (
        <span className={f.note} role="status">
          {`Couldn't read your ${source.many}. Try again.`}
        </span>
      )}
    </div>
  )
}

/* --------------------------------------------------------------- metric */

function MetricPicker({ form, connection, source, onMetric, onChange, tried, listId }) {
  const metric = connection?.metric || 'count'
  const field = connection?.field || ''
  const options = metricOptions(source)
  return (
    <ChoiceGroup legend="What it counts" value={metric} onChange={onMetric}>
      {options.map((m) => (
        <ChoiceCard key={m.value} value={m.value} title={m.title} description={m.description}>
          {m.value === metric && needsField(m.value) ? (
            <div className={f.params}>
              <Field
                label="The field it reads"
                placeholder={m.value === 'sum' ? 'duration' : source.collection === 'fm.teal.alpha.feed.play' ? 'artistName' : 'langs'}
                value={field}
                list={listId}
                autoComplete="off"
                autoCapitalize="none"
                autoCorrect="off"
                spellCheck={false}
                error={tried && !field.trim() ? 'Choose the field it reads' : undefined}
                hint={tried && !field.trim() ? undefined : 'A dot path for a field inside, like embed.external.uri.'}
                onChange={(e) => onChange({ ...connection, field: e.target.value })}
              />
              <Suggestions
                form={form}
                source={source}
                options={fieldChoices(form.sample.fields, m.value)}
                value={field}
                onPick={(path) => onChange({ ...connection, field: path })}
                label={`Fields in your ${source.many}`}
                none={m.value === 'sum' ? `No number fields in these ${source.many}.` : `No fields to count in these ${source.many}.`}
              />
            </div>
          ) : null}
        </ChoiceCard>
      ))}
    </ChoiceGroup>
  )
}

/* ------------------------------------------------- conditions and dates */

function Condition({ cond, index, connection, onChange, onRemoved, tried, listId, focusOnMount = false, headingLevel = 4 }) {
  const op = cond.op || 'eq'
  const needsValue = FILTER_OPS.find((o) => o.op === op)?.needsValue ?? true
  const err = tried ? conditionError(cond) : ''
  const set = (patch) => onChange(updateCondition(connection, cond.id, patch))
  const n = index + 1
  const H = `h${Math.min(6, headingLevel)}`
  const pathRef = useRef(null)
  // A condition just added takes focus at its field (utils/mobileAutofocus.js
  // would blur it on a phone without data-tap-focus).
  useEffect(() => {
    if (focusOnMount) pathRef.current?.focus()
  }, [focusOnMount])
  return (
    <li className={f.item}>
      <div className={f.itemHead}>
        <H className={f.itemTitle}>{`Condition ${n}`}</H>
        <Button
          variant="text"
          size="sm"
          aria-label={`Remove condition ${n}`}
          onClick={() => {
            onChange(removeCondition(connection, cond.id))
            onRemoved?.()
          }}
        >
          Remove
        </Button>
      </div>
      <Field
        ref={pathRef}
        data-tap-focus={focusOnMount || undefined}
        label="Field"
        placeholder="embed.$type"
        value={cond.path}
        list={listId}
        autoComplete="off"
        autoCapitalize="none"
        autoCorrect="off"
        spellCheck={false}
        error={err === 'Name the field this checks' ? err : undefined}
        onChange={(e) => set({ path: e.target.value })}
      />
      <div className={s.condTest}>
        <span className={f.miniLabel} aria-hidden="true">
          Test
        </span>
        <Select label={`Condition ${n} test`} look="outline" value={op} options={FILTER_OPS.map((o) => ({ value: o.op, label: o.label }))} onChange={(v) => set({ op: v })} />
      </div>
      {needsValue && (
        <Field
          label="Value"
          placeholder="app.bsky.embed.external"
          value={cond.equals ?? ''}
          autoComplete="off"
          autoCapitalize="none"
          spellCheck={false}
          error={err === 'Give it a value to match' ? err : undefined}
          onChange={(e) => set({ equals: e.target.value })}
        />
      )}
    </li>
  )
}

function Refine({ form, connection, source, onChange, tried, listId, headingLevel }) {
  const filters = connection?.filters || []
  const date = connection?.dateField ?? ''
  const usual = source.dateField || 'createdAt'
  const [open, setOpen] = useState(() => filters.some((x) => String(x.path || '').trim()) || (!!date && date !== usual))
  const condTitleId = useId()
  const addRef = useRef(null)
  const [added, setAdded] = useState(null)
  // A Remove button goes with its row: focus moves to Add a condition.
  const refocusAdd = () => requestAnimationFrame(() => addRef.current?.focus())
  const H = `h${Math.min(6, headingLevel + 1)}`
  return (
    <Disclosure title="Conditions and dates" meta={refineMeta(connection, source)} headingLevel={headingLevel} open={open || (tried && filters.some((x) => conditionError(x)))} onToggle={setOpen}>
      <div className={s.refine}>
        <section aria-labelledby={condTitleId} className={f.tight}>
          <H id={condTitleId} className={s.partTitle}>
            {`Count a ${source.one} only when`}
          </H>
          {filters.length > 0 && (
            <ul className={f.list}>
              {filters.map((c, i) => (
                <Condition
                  key={c.id || i}
                  cond={c}
                  index={i}
                  connection={connection}
                  onChange={onChange}
                  onRemoved={refocusAdd}
                  tried={tried}
                  listId={listId}
                  focusOnMount={c.id === added}
                  headingLevel={headingLevel + 2}
                />
              ))}
            </ul>
          )}
          {filters.length > 1 && <p className={f.note}>Every condition has to match.</p>}
          {!filters.length && <p className={f.note}>{`No conditions: every ${source.one} counts.`}</p>}
          <Button
            ref={addRef}
            variant="secondary"
            size="sm"
            icon={<Icons.plus size={16} />}
            className={s.more}
            onClick={() => {
              const next = addCondition(connection)
              setAdded(next.filters[next.filters.length - 1].id)
              onChange(next)
            }}
          >
            Add a condition
          </Button>
        </section>
        <Field
          label="The date it counts on"
          placeholder={usual}
          value={date}
          list={listId}
          autoComplete="off"
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
          hint={`The field that puts each ${source.one} on a day. Most records carry createdAt.`}
          onChange={(e) => onChange({ ...connection, dateField: e.target.value })}
        />
        <Suggestions
          form={form}
          source={source}
          options={dateChoices(form.sample.fields)}
          value={date || usual}
          onPick={(path) => onChange({ ...connection, dateField: path })}
          label={`Dates in your ${source.many}`}
          none={`No dates in these ${source.many}.`}
        />
      </div>
    </Disclosure>
  )
}

/* -------------------------------------------------------------- preview */

function Preview({ form, connection, source, unit, color, connectedAt, headingLevel }) {
  const titleId = useId()
  const H = `h${Math.min(6, headingLevel)}`
  const p = form.preview
  if (p.status === 'idle') return null
  const words = previewWords(p.facts, { connection, unit, connectedAt })
  return (
    <section className={s.preview} aria-labelledby={titleId} aria-busy={p.status === 'loading' || undefined}>
      <H id={titleId} className={s.partTitle}>
        Preview
      </H>
      {p.status === 'offline' && <p className={s.line}>The preview needs a connection. It counts once you're back online.</p>}
      {p.status === 'error' && (
        <div className={s.previewFoot}>
          <p className={s.line}>{`Couldn't read your ${source.many}.`}</p>
          <Button variant="secondary" size="sm" onClick={form.retry}>
            Try again
          </Button>
        </div>
      )}
      {p.status === 'loading' && !p.facts && (
        <Loading label={`Reading your ${source.many}`}>
          <SkeletonText lines={2} widths={['70%', '45%']} />
          <span className={s.skeletonBars} aria-hidden="true">
            {[40, 70, 30, 90, 55, 20, 65].map((h, i) => (
              <Skeleton key={i} height={`${h}%`} radius={6} />
            ))}
          </span>
        </Loading>
      )}
      {p.facts && (
        <>
          <div className={s.previewHead} aria-live="polite">
            <p className={s.headline}>{words.headline}</p>
            {words.today && <p className={s.line}>{words.today}</p>}
          </div>
          {!words.empty && (
            <div className={s.week} data-label={color}>
              <span className={s.weekLabel} aria-hidden="true">
                Last 7 days
              </span>
              <MiniBars
                values={p.facts.last7}
                labels={p.facts.dates.map((d) => DAY_LETTER[new Date(`${d}T12:00:00`).getDay()])}
                todayIndex={6}
                height={48}
                tone="tint"
                label={last7Label(p.facts, { dayName })}
              />
            </div>
          )}
          {words.past && <p className={f.note}>{words.past}</p>}
          {words.capped && <p className={f.note}>{words.capped}</p>}
        </>
      )}
    </section>
  )
}

/* ---------------------------------------------------------------- whole */

/**
 * The connection form over a connection draft.
 *
 * @param {{ connection: object|null, onChange: (c: object) => void,
 *   onSource?: (collection: string) => void, onMetric?: (metric: string) => void,
 *   scale?: number, unit?: string, color?: string,
 *   importPast?: boolean, onImportPast?: (on: boolean) => void,
 *   connectedAt?: string|null, mode?: 'create'|'settings', tried?: boolean,
 *   headingLevel?: number }} props
 *   onSource / onMetric default to the connection-only rules (chooseSource,
 *   chooseMetric); New tracker passes its own so a source names the tracker.
 *   `connectedAt` is the stored connection's when editing one (its past ends there).
 */
export default function ConnectionFields({
  connection,
  onChange,
  onSource,
  onMetric,
  scale = 0,
  unit = '',
  color = 'grey',
  importPast = false,
  onImportPast,
  connectedAt = null,
  mode = 'create',
  tried = false,
  headingLevel = 2,
}) {
  const form = useConnectionForm({ connection, scale, connectedAt })
  const datalistId = useId()
  // Field suggestions ride a native <datalist> once a sample is read.
  const listId = form.sample.status === 'ready' ? datalistId : undefined
  const collection = String(connection?.collection || '').trim()
  const valid = looksLikeNsid(collection)
  const source = sourceOf(collection)
  const pickSource = onSource || ((c) => onChange(chooseSource(connection, c)))
  const pickMetric = onMetric || ((m) => onChange(chooseMetric(connection, m)))
  const past = form.preview.facts?.past || 0
  const importWords =
    mode === 'settings'
      ? past
        ? `Adds ${past === 1 ? 'the one day' : `the ${past} days`} before it was connected. It never removes anything.`
        : 'Adds the days before it was connected. It never removes anything.'
      : past
        ? `Adds ${past === 1 ? 'the one day' : `the ${past} days`} before today too. Without it, it counts from today on.`
        : 'Adds the days before today too. Without it, it counts from today on.'

  return (
    <div className={s.root}>
      <SourcePicker form={form} connection={connection} onSource={pickSource} tried={tried} />
      {valid && (
        <>
          {form.sample.status === 'ready' && (
            <datalist id={datalistId}>
              {form.sample.fields.map((x) => (
                <option key={x.path} value={x.path} />
              ))}
            </datalist>
          )}
          <MetricPicker form={form} connection={connection} source={source} onMetric={pickMetric} onChange={onChange} tried={tried} listId={listId} />
          <Refine form={form} connection={connection} source={source} onChange={onChange} tried={tried} listId={listId} headingLevel={headingLevel} />
          <Preview form={form} connection={connection} source={source} unit={unit} color={color} connectedAt={connectedAt} headingLevel={headingLevel} />
          {onImportPast && (
            <Checkbox
              label="Bring in past history"
              description={form.online ? importWords : 'Bringing in past history needs a connection. You can do it later from its settings.'}
              checked={!!importPast && form.online}
              disabled={!form.online}
              onChange={(e) => onImportPast(e.target.checked)}
            />
          )}
        </>
      )}
    </div>
  )
}

/**
 * The connection form over New tracker's draft (its details step and its
 * one page): choosing a source names the tracker and its unit until you type
 * your own (connectionForm.withSource), and "Bring in past history" is the
 * draft's `connectionBackfill`, fired once the record lands
 * (hooks/useTrackerDraft.js).
 */
export function ConnectionDraftFields({ form, tried = false, headingLevel = 2 }) {
  const { draft, setDraft } = form
  return (
    <ConnectionFields
      connection={draft.connection}
      onChange={(connection) => setDraft((d) => ({ ...d, connection }))}
      onSource={(collection) => setDraft((d) => withSource(d, collection))}
      onMetric={(metric) => setDraft((d) => withMetric(d, metric))}
      scale={Number(draft.config?.scale) || 0}
      unit={draft.config?.unit || ''}
      color={labelOf(draft.color) || 'grey'}
      importPast={!!draft.connectionBackfill}
      onImportPast={(on) => setDraft((d) => ({ ...d, connectionBackfill: on }))}
      tried={tried}
      headingLevel={headingLevel}
    />
  )
}
