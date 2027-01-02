// "From another app" (plan P6.9; not drawn, built from D7 to D9 and the
// settings rows): connect a number tracker to records in your own repo.
//
//   Where it counts from   From other people: the records that name you
//                          (D-69: new followers, mentions, and on a press
//                          whatever else a public index knows of). From your
//                          own account: the collections in your repo, the
//                          apps we know by name, searchable, and "Type a
//                          collection name" (checked against the NSID shape,
//                          and never this app's own records). Radio cards,
//                          all one choice; fixed in a tracker's settings once
//                          it has counted days
//   What it counts         how many, how many new ones, or a total, and for
//                          the last two the field it reads ("Suggest fields"
//                          reads a page of records and offers their paths);
//                          records naming you, by record or by person, and
//                          nothing to choose where there is one way
//   (a unit and precision) a tracker's settings pass them in (`shapeFields`)
//                          when the save also sets how it is counted
//   Which publications     for articles (D-79): every publication, or the
//                          ones picked from a list of yours and of any others
//                          you've written in; one of the conditions below,
//                          told apart. Never in a challenge's form, whose
//                          people have publications of their own
//   Conditions and dates   AND-ed conditions (field, test, value) and the
//                          date that puts each record on a day (blank: the
//                          source's usual one); not for records naming you
//   Preview                the whole collection read and counted: days,
//                          today, the last seven days, what only arrives
//                          with an import, and a cap
//   Bring in past history  off by default
//
// New tracker's details step and one page use `ConnectionDraftFields` over
// the tracker draft (choosing a source also names it); a tracker's settings
// use `ConnectionFields` over useConnectionEditor's draft. Every read is NET
// (hooks/useConnectionForm.js); nothing here writes. The root carries
// `data-connection-form`, so a blocked Create can move focus into it.
import { useEffect, useId, useRef, useState } from 'react'
import { AlertIcon, Button, Checkbox, CheckboxList, ChoiceCard, ChoiceGroup, Disclosure, DotLine, Field, FieldLabel, Icons, Loading, MiniBars, PickGroup, RowIcon, SearchField, Select, Skeleton, SkeletonRow, SkeletonText } from '../../../ui'
import { useConnectionForm } from '../../../hooks/useConnectionForm.js'
import { useAppSuggestions } from '../../../hooks/useAppSuggestions.js'
import { usePublications } from '../../../hooks/usePublications.js'
import { SUGGESTIONS_TITLE, draftMatchesSuggestion, draftWithSuggestion, moreSuggestionsWords, shownSuggestions } from '../../../utils/appSuggestions.js'
import { pickKind } from '../../../utils/trackerForm.js'
import TrackerGlyph from '../../shared/TrackerGlyph.jsx'
import { FILTER_OPS, looksLikeNsid, usualDateField, wordsOfCount } from '../../../utils/connection.js'
import { LINK_SOURCES, isLinked, sourceFromKey, sourceKey } from '../../../utils/linkSources.js'
import { PUBLICATION_COPY as P, choiceLine, isPicked, otherConditions, pickedPublications, publicationSource, withPublication } from '../../../utils/publications.js'
import {
  addCondition,
  chooseMetric,
  chooseSource,
  conditionError,
  dateChoices,
  fieldChoices,
  last7Label,
  linkChoices,
  metricOptions,
  moreValuesWords,
  needsField,
  pickPublications,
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
import { dayName, shortDate } from '../../../utils/dates.js'
import { colorIdOf } from '../../../utils/trackerGlyph.js'
import f from './Form.module.css'
import s from './Connection.module.css'

const TYPED = '__typed'
const SHORT_LIST = 6
const DAY_LETTER = ['S', 'M', 'T', 'W', 'T', 'F', 'S']

/** A unit's placeholder for a tracker that counts records: "posts", "plays", "followers" ('' for a total or new ones). */
export function autoUnitHint(connection) {
  if (isLinked(connection)) return wordsOfCount(connection).many
  return (connection?.metric || 'count') === 'count' ? sourceOf(connection?.collection).many : ''
}

/** The honest line over your own records. */
export const CONNECTION_HONESTY = 'It reads your own public records and catches up each time you open the app, not in the background.'
/** And over the ones other people made, which aren't in your account: who is asked for them, and hears whose they are. */
const LINK_HONESTY = 'Each time you open the app it asks Microcosm, a public index, which records name you.'

const SOURCE_ICONS = {
  'app.bsky.feed.post': Icons.bubble,
  'app.bsky.feed.like': Icons.heart,
  'app.bsky.feed.repost': Icons.share,
  'app.bsky.graph.follow': Icons.people,
  'fm.teal.feed.play': Icons.play,
  'fm.teal.alpha.feed.play': Icons.play,
}

// teal.fm's plays, in the collection it writes now and in the older one.
const isPlays = (collection) => collection === 'fm.teal.feed.play' || collection === 'fm.teal.alpha.feed.play'

const LINK_ICONS = {
  'app.bsky.graph.follow': Icons.people,
  'app.bsky.feed.post': Icons.bubble,
}

function SourceIcon({ source }) {
  const Icon = (source.linked ? source.known && LINK_ICONS[source.collection] : SOURCE_ICONS[source.collection]) || Icons.plug
  return <Icon size={18} />
}

/* --------------------------------------------------------------- source */

/** Fixed once it has counted (a tracker's settings): what it counts from, and why it stays. */
function FixedSource({ source }) {
  return (
    <div className={f.tight}>
      <div className={f.readRow}>
        <span className={f.readTitle}>Where it counts from</span>
        <span className={f.readValue}>{source.name}</span>
      </div>
      <p className={f.lock}>
        <Icons.lock size={14} />
        <span>Fixed once it has counted. To count something else, make a new tracker from another app.</span>
      </p>
    </div>
  )
}

function SourcePicker({ form, connection, onSource, tried }) {
  const [query, setQuery] = useState('')
  const [showAll, setShowAll] = useState(false)
  const [typing, setTyping] = useState(false)
  const [blurred, setBlurred] = useState(false)
  const baseId = useId()
  const errId = `${baseId}-err`
  // Records that name you (D-69) are their own part of the same choice: what is
  // chosen there is never looked for among the account's collections.
  const linked = isLinked(connection)
  const chosen = sourceKey(connection)
  const collection = linked ? '' : chosen
  // The chosen one is a card whether or not the repo lists it (yet), so it
  // doesn't turn into "Type a collection name" while the list loads.
  const known = typing || !collection ? form.repo.collections : [...(form.repo.collections || []), collection]
  const all = sourceChoices(known)
  const listed = all.some((c) => c.value === collection)
  const typedMode = typing || (!!collection && !listed)
  // Once one is chosen the list folds to it, with a way to choose again.
  const [open, setOpen] = useState(!chosen)
  const rootRef = useRef(null)
  // A tap folds the list; arrow keys walk the radios without folding it.
  const via = useRef('key')
  const folded = !open && !!chosen
  const shown = folded ? [] : sourceChoices(known, { query })
  const naming = linkChoices(form.links.list, { query: folded ? '' : query }).filter((c) => !folded || c.value === chosen)
  // One chosen earlier that isn't among those we name, and that nobody has asked for again.
  if (linked && (folded || !query) && !naming.some((c) => c.value === chosen)) {
    const own = sourceOf(connection)
    naming.push({ value: chosen, title: own.name, description: own.about, known: false })
  }
  const visible = query || showAll ? shown : shown.slice(0, SHORT_LIST)
  // The chosen one stays in view when the list is folded or too short to show it.
  if (!query && listed && !visible.some((c) => c.value === collection)) visible.unshift(all.find((c) => c.value === collection))
  const value = typedMode ? TYPED : linked ? chosen : listed ? collection : null
  const err = typedMode ? typedError(collection) || ((tried || blurred) && !collection ? 'Type the collection name' : '') : ''
  // Nothing chosen and Next pressed: the group says so, and each card points at it.
  const missing = tried && !chosen && !typedMode
  const cardProps = (id, described) => ({
    id,
    'aria-invalid': missing || undefined,
    'aria-describedby': missing ? [errId, described ? `${id}-d` : ''].filter(Boolean).join(' ') : undefined,
  })

  // The button that asked goes once the answer is in: focus moves to what it brought.
  const namingRef = useRef(null)
  const asked = useRef(false)
  useEffect(() => {
    const was = asked.current
    asked.current = form.links.status === 'loading'
    if (!was || form.links.status !== 'ready' || document.activeElement !== document.body) return
    const cards = namingRef.current?.querySelectorAll('input[type="radio"]') || []
    ;(cards[LINK_SOURCES.length] || cards[0])?.focus()
  }, [form.links.status])

  const card = (c, source) => (
    <ChoiceCard
      key={c.value}
      value={c.value}
      title={c.title}
      description={c.description}
      icon={<SourceIcon source={source} />}
      className={s.card}
      {...cardProps(`${baseId}-${c.value}`, !!c.description)}
    />
  )
  const another = (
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
  )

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
        {missing && (
          <p id={errId} className={f.error}>
            <AlertIcon />
            <span>Pick where it counts from</span>
          </p>
        )}
        {!folded && all.length > SHORT_LIST && (
          <SearchField size="sm" label="Search what it can count" placeholder="Search: posts, followers" value={query} onChange={(e) => setQuery(e.target.value)} onClear={() => setQuery('')} />
        )}
        {(folded ? linked : naming.length > 0) && (
          <div role="group" aria-labelledby={folded ? undefined : `${baseId}-naming`} className={s.sources} ref={namingRef}>
            {!folded && (
              <p id={`${baseId}-naming`} className={s.sourcesTitle}>
                From other people
              </p>
            )}
            <p className={f.note}>{[LINK_HONESTY, linked ? sourceOf(connection).gone : ''].filter(Boolean).join(' ')}</p>
            {naming.map((c) => card(c, sourceOf(sourceFromKey(c.value))))}
            {!folded && !query && <OtherLinks form={form} />}
            {folded && another}
          </div>
        )}
        {!(folded && linked) && (
          <div role="group" aria-labelledby={folded ? undefined : `${baseId}-own`} className={s.sources}>
            {!folded && (
              <p id={`${baseId}-own`} className={s.sourcesTitle}>
                From your own account
              </p>
            )}
            <p className={f.note}>{CONNECTION_HONESTY}</p>
            {form.repo.status === 'loading' && (
              <Loading label="Reading what's in your account">
                <SkeletonRow />
                <SkeletonRow />
              </Loading>
            )}
            {form.repo.status === 'offline' && !all.length && (
              <p className={f.note}>You're offline, so what's in your account can't be listed. Type a collection name, or come back online.</p>
            )}
            {form.repo.status === 'error' && !all.length && (
              <div className={s.suggestRow}>
                <p className={f.error} role="status">
                  <AlertIcon />
                  <span>Couldn't list what's in your account. Type a collection name, or try again.</span>
                </p>
                <Button variant="secondary" size="sm" onClick={form.retryRepo}>
                  Try again
                </Button>
              </div>
            )}
            {form.repo.status === 'ready' && !all.length && <p className={f.note}>Nothing from another app is in your account yet. If you use one, type its collection name.</p>}
            {query && !shown.length && (
              <p className={f.note} role="status">
                Nothing matches. Type its collection name instead.
              </p>
            )}
            {visible.map((c) => card(c, sourceOf(c.value)))}
            {!query && !showAll && shown.length > visible.length && (
              <Button
                variant="text"
                size="sm"
                className={s.more}
                onClick={(e) => {
                  setShowAll(true)
                  // The button goes once all are shown: focus moves to the first one it revealed.
                  const own = e.currentTarget.parentElement
                  requestAnimationFrame(() => own?.querySelectorAll('input[type="radio"]')[visible.length]?.focus())
                }}
              >
                {`Show all ${shown.length}`}
              </Button>
            )}
            {folded && another}
            {(!folded || typedMode) && (
              <ChoiceCard
                value={TYPED}
                title="Type a collection name"
                description="For an app that isn't listed"
                icon={<Icons.edit size={18} />}
                className={s.card}
                {...cardProps(`${baseId}-typed`, true)}
              >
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
                    onChange={(e) => onSource(e.target.value.replace(/#.*$/, '').trim())}
                  />
                ) : null}
              </ChoiceCard>
            )}
          </div>
        )}
      </ChoiceGroup>
    </div>
  )
}

/** "See what else names you": whatever the index knows of beyond the ones we can name, asked for only here. */
function OtherLinks({ form }) {
  const { status, list } = form.links
  if (status === 'ready') {
    return list.length ? null : (
      <p className={f.note} role="status">
        Nothing else names you.
      </p>
    )
  }
  return (
    <div className={s.suggestRow}>
      <Button variant="text" size="sm" busy={status === 'loading'} busyLabel="Asking what else names you" disabled={!form.online} onClick={form.findLinks}>
        See what else names you
      </Button>
      {status === 'error' && (
        <span className={f.error} role="status">
          <AlertIcon />
          <span>Couldn't ask what else names you. Try again.</span>
        </span>
      )}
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
        <span className={f.error} role="status">
          <AlertIcon />
          <span>{`Couldn't read your ${source.many}. Try again.`}</span>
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
  if (!options.length) return null
  return (
    <ChoiceGroup legend="What it counts" value={metric} onChange={onMetric}>
      {options.map((m) => (
        <ChoiceCard key={m.value} value={m.value} title={m.title} description={m.description} className={s.card}>
          {m.value === metric && needsField(m.value) && !source.linked ? (
            <div className={f.params}>
              <Field
                label="The field it reads"
                placeholder={m.value === 'sum' ? 'duration' : isPlays(source.collection) ? 'artists.artistName' : 'langs'}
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

/* --------------------------------------------------------- publications */

/** Every publication, or the ones picked (D-79). What was picked comes back when the choice does. */
function PublicationPicker({ connection, source, onChange, tried }) {
  const publications = usePublications(connection)
  const picked = pickedPublications(connection)
  const missing = tried && !!picked && !picked.length
  const last = useRef([])
  if (picked) last.current = picked
  return (
    <ChoiceGroup legend={P.legend} value={picked ? 'some' : 'every'} onChange={(v) => onChange(pickPublications(connection, v === 'some' ? last.current : null))}>
      <ChoiceCard value="every" title={P.every} description={P.everyNote} className={s.card} />
      {/* With no list to pick from, a blocked Create has this to move focus to. */}
      <ChoiceCard value="some" title={P.some} className={s.card} aria-invalid={(missing && !publications.choices.length) || undefined}>
        {picked ? <PublicationList publications={publications} picked={picked} source={source} missing={missing} onPick={(next) => onChange(pickPublications(connection, next))} /> : null}
      </ChoiceCard>
    </ChoiceGroup>
  )
}

function PublicationList({ publications, picked, source, missing, onPick }) {
  const { status, choices, capped, retry } = publications
  const baseId = useId()
  if (status === 'offline') return <p className={f.note}>{P.offline}</p>
  if (status === 'error') {
    return (
      <div className={s.suggestRow}>
        <p className={f.error} role="status">
          <AlertIcon />
          <span>{P.failed}</span>
        </p>
        <Button variant="outline" size="sm" onClick={retry}>
          Try again
        </Button>
      </div>
    )
  }
  if (status !== 'ready') {
    return (
      <Loading label="Reading your publications">
        <SkeletonRow />
        <SkeletonRow />
      </Loading>
    )
  }
  if (!choices.length) return <p className={f.note}>{P.none}</p>
  return (
    <div className={f.params}>
      <CheckboxList legend={P.list} hideLegend className={s.publications}>
        {choices.map((c, i) => {
          const line = choiceLine(c, source, { capped })
          const id = `${baseId}-${i}`
          return (
            <Checkbox
              key={c.key}
              row
              id={id}
              label={c.name}
              description={line ? <DotLine text={line} /> : undefined}
              checked={isPicked(c, picked)}
              onChange={(e) => onPick(withPublication(picked, c, e.target.checked))}
              {...(missing ? { 'aria-invalid': true, 'aria-describedby': [`${baseId}-err`, line ? `${id}-d` : ''].filter(Boolean).join(' ') } : {})}
            />
          )
        })}
      </CheckboxList>
      {missing && (
        <p id={`${baseId}-err`} className={f.error}>
          <AlertIcon />
          <span>{P.pick}</span>
        </p>
      )}
    </div>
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
  const headId = useId()
  const testId = useId()
  // A condition just added takes focus at its field (utils/mobileAutofocus.js
  // would blur it on a phone without data-tap-focus).
  useEffect(() => {
    if (focusOnMount) pathRef.current?.focus()
  }, [focusOnMount])
  // The row is a group named by its heading, so its Field, Test and Value
  // are heard as Condition 1's, and Condition 2's are told apart.
  return (
    <li>
      <div className={f.item} role="group" aria-labelledby={headId}>
        <div className={f.itemHead}>
          <H id={headId} className={f.itemTitle}>{`Condition ${n}`}</H>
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
          <FieldLabel htmlFor={testId}>Test</FieldLabel>
          <Select id={testId} label="Test" look="field" value={op} options={FILTER_OPS.map((o) => ({ value: o.op, label: o.label }))} onChange={(v) => set({ op: v })} />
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
            hint={moreValuesWords(cond) || undefined}
            onChange={(e) => set({ equals: e.target.value })}
          />
        )}
      </div>
    </li>
  )
}

function Refine({ form, connection, filters, source, onChange, tried, listId, headingLevel }) {
  const date = connection?.dateField ?? ''
  const usual = source.dateField || usualDateField(source.collection)
  const [open, setOpen] = useState(() => filters.some((x) => String(x.path || '').trim()) || (!!date && date !== usual))
  const condTitleId = useId()
  const addRef = useRef(null)
  const [added, setAdded] = useState(null)
  // A Remove button goes with its row: focus moves to Add a condition.
  const refocusAdd = () => requestAnimationFrame(() => addRef.current?.focus())
  const H = `h${Math.min(6, headingLevel + 1)}`
  return (
    <Disclosure
      title="Conditions and dates"
      meta={refineMeta({ ...connection, filters }, source)}
      headingLevel={headingLevel}
      open={open || (tried && filters.some((x) => conditionError(x)))}
      onToggle={setOpen}
      className={s.disclosure}
    >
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
          {!filters.length && <p className={f.note}>{`No conditions: every ${source.one}${pickedPublications(connection) ? ' in the publications you picked' : ''} counts.`}</p>}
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
          hint={`The field that puts each ${source.one} on a day. Left blank, it's ${usual}.`}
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

function Preview({ form, connection, source, unit, color, connectedAt, backfilledAt, changed, counted, shared, headingLevel }) {
  const titleId = useId()
  const H = `h${Math.min(6, headingLevel)}`
  const p = form.preview
  if (p.status === 'idle') return null
  const words = previewWords(p.facts, { connection, unit, connectedAt, backfilledAt, changed, counted })
  return (
    <section className={s.preview} aria-labelledby={titleId} aria-busy={p.status === 'loading' || undefined}>
      <H id={titleId} className={s.partTitle}>
        Preview
      </H>
      {p.status === 'offline' && <p className={s.line}>The preview needs a connection. It counts once you're back online.</p>}
      {p.status === 'error' && (
        <div className={s.previewFoot}>
          <p className={f.error} role="status">
            <AlertIcon />
            <span>{`Couldn't read your ${source.many}.`}</span>
          </p>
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
                label={last7Label(p.facts, { dayName, connection, unit })}
              />
            </div>
          )}
          {words.past && !shared && <p className={`${f.note} ${s.flush}`}>{words.past}</p>}
          {words.capped && <p className={`${f.note} ${s.flush}`}>{words.capped}</p>}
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
 *   onSource?: (key: string) => void, onMetric?: (metric: string) => void,
 *   scale?: number, unit?: string, color?: string,
 *   importPast?: boolean, onImportPast?: (on: boolean) => void,
 *   shared?: boolean (a challenge's, D-57: the past is nobody's to bring in),
 *   connectedAt?: string|null, backfilledAt?: string|null, changed?: boolean,
 *   locked?: boolean, shapeFields?: import('react').ReactNode, counted?: boolean,
 *   mode?: 'create'|'settings', tried?: boolean, headingLevel?: number }} props
 *   onSource / onMetric default to the connection-only rules (chooseSource,
 *   chooseMetric); New tracker passes its own so a source names the tracker.
 *   `connectedAt` is the stored connection's when editing one (its past ends
 *   there), `backfilledAt` when its past was brought in, and `changed` that
 *   the draft counts differently from it. `locked`: where it counts from is
 *   fixed (it has counted days). `shapeFields` sit under what it counts (a
 *   tracker's settings: the unit and precision a first connection sets).
 *   `counted`: connecting a tracker again whose days were counted before (an
 *   import counts them again; without one they keep their count).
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
  shared = false,
  connectedAt = null,
  backfilledAt = null,
  changed = false,
  locked = false,
  shapeFields = null,
  counted = false,
  mode = 'create',
  tried = false,
  headingLevel = 2,
  onPreview,
}) {
  const form = useConnectionForm({ connection, scale, connectedAt })
  // New tracker's "How it will look" draws the preview's figures (trackerForm.autoPreviewTile).
  const previewRef = useRef(onPreview)
  previewRef.current = onPreview
  const facts = form.preview.status === 'ready' ? form.preview.facts : null
  useEffect(() => {
    previewRef.current?.(facts)
  }, [facts])
  useEffect(() => () => previewRef.current?.(null), [])
  const datalistId = useId()
  // Field suggestions ride a native <datalist> once a sample is read.
  const listId = form.sample.status === 'ready' ? datalistId : undefined
  const collection = String(connection?.collection || '').trim()
  const valid = looksLikeNsid(collection) && !typedError(collection)
  const source = sourceOf(connection)
  const pickSource = onSource || ((c) => onChange(chooseSource(connection, c)))
  const pickMetric = onMetric || ((m) => onChange(chooseMetric(connection, m)))
  const split = !shared && !!publicationSource(connection)
  const past = form.preview.facts?.past || 0
  const days = past === 1 ? 'the one day' : past ? `the ${past} days` : 'the days'
  const since = shortDate(connectedAt)
  // Brought in already and counting the same way: there is nothing to bring in again.
  const again = mode === 'settings' && !!backfilledAt
  const showImport = !!onImportPast && !(again && !changed)
  const importLabel = again ? 'Bring in past history again' : 'Bring in past history'
  const importWords =
    mode === 'settings'
      ? again
        ? `Counts ${days} before ${since || 'it was connected'} again, the new way.`
        : `Adds ${days} before it was connected${since ? ` on ${since}` : ''}.`
      : counted
        ? `Counts ${days} before today too. Without it, the days it counted keep their count.`
        : `Adds ${days} before today too. Without it, it counts from today on.`

  return (
    <div className={s.root} data-connection-form="">
      {locked ? <FixedSource source={source} /> : <SourcePicker form={form} connection={connection} onSource={pickSource} tried={tried} />}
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
          {shapeFields}
          {split && <PublicationPicker connection={connection} source={source} onChange={onChange} tried={tried} />}
          {!source.linked && (
            <Refine
              form={form}
              connection={connection}
              filters={split ? otherConditions(connection) : connection?.filters || []}
              source={source}
              onChange={onChange}
              tried={tried}
              listId={listId}
              headingLevel={headingLevel}
            />
          )}
          <Preview
            form={form}
            connection={connection}
            source={source}
            unit={unit}
            color={color}
            connectedAt={connectedAt}
            backfilledAt={backfilledAt}
            changed={changed}
            counted={counted}
            shared={shared}
            headingLevel={headingLevel}
          />
          {showImport && (
            <Checkbox
              label={importLabel}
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
    <>
      <SuggestedSources draft={draft} setDraft={setDraft} />
      <ConnectionFields
        connection={draft.connection}
        onChange={(connection) => setDraft((d) => ({ ...d, connection }))}
        onSource={(key) => setDraft((d) => withSource(d, key))}
        onMetric={(metric) => setDraft((d) => withMetric(d, metric))}
        scale={Number(draft.config?.scale) || 0}
        unit={draft.config?.unit || ''}
        color={colorIdOf(draft.color)}
        importPast={!!draft.connectionBackfill}
        onImportPast={form.shared ? undefined : (on) => setDraft((d) => ({ ...d, connectionBackfill: on }))}
        shared={!!form.shared}
        tried={tried}
        headingLevel={headingLevel}
        onPreview={form.onPreview}
      />
    </>
  )
}

/**
 * "From your other apps" over New tracker's draft (D-45): what the account's
 * other apps hold that is recent, each a card with its figure (the same
 * suggestions first run offers, hooks/useAppSuggestions.js). Pressing one
 * fills the form below with its source and conditions, and the name, the
 * unit and the emoji where none was given (appSuggestions.draftWithSuggestion);
 * Books, Films and Coffee turn the draft to their own kind (trackerForm.pickKind),
 * whose page and sheet they need. Nothing when nothing is suggested, or when
 * a tracker already counts it. No line of its own: the one over your own
 * records (CONNECTION_HONESTY) says where the counts come from.
 */
function SuggestedSources({ draft, setDraft }) {
  const { suggestions } = useAppSuggestions(true)
  const [all, setAll] = useState(false)
  const last = useRef(null)
  if (!suggestions.length) return null
  const current = suggestions.find((x) => draftMatchesSuggestion(draft, x)) || null
  const { shown, hidden } = shownSuggestions(suggestions, { all, picked: current ? [current.id] : [] })
  const pick = (id) => {
    const next = suggestions.find((x) => x.id === id)
    if (!next) return
    const before = last.current
    last.current = next
    setDraft((d) => {
      if (next.library) return pickKind(d, next.library)
      const made = draftWithSuggestion(d, next, before)
      // Its emoji is the suggestion's while its name is (D-77).
      return made ? { ...made, markName: made.name === next.preset.name ? made.name : d.markName } : d
    })
  }
  return (
    <div className={s.suggested}>
      <ChoiceGroup legend={SUGGESTIONS_TITLE} value={current?.id || ''} onChange={pick}>
        {shown.map((x) => (
          <ChoiceCard
            key={x.id}
            value={x.id}
            layout="wide"
            align="center"
            title={x.label}
            description={x.description}
            icon={<RowIcon color={x.preset.color} icon={<TrackerGlyph emoji={x.preset.icon} />} />}
          />
        ))}
      </ChoiceGroup>
      {hidden > 0 && (
        <Button variant="text" size="sm" className={s.moreSuggested} onClick={() => setAll(true)}>
          {moreSuggestionsWords(hidden)}
        </Button>
      )}
    </div>
  )
}
