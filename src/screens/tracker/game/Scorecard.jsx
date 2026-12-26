// A match's scorecard (P6.6; data-map §2.11, §6.6): the totals, the rounds so
// far (a real table, each round changeable: Edit, Delete with Undo), and the
// way to score the next one, in the tracker's own round fields: a form for
// you and, against someone, for them; or, for darts cricket, the grid of 20
// down to 15 and the bull, a turn at a time (hooks/useCricketTurn).
//
// The same card serves the match in play on the page and a finished match
// corrected from History (MatchSheet). Ending the match is the foot's
// (GameFoot), or the sheet's result for a finished one.
import { useId, useRef, useState } from 'react'
import { Button, Checkbox, Field, Icons, Menu, ResponsiveSheet, Segmented, Select } from '../../../ui'
import { useScrollEdges } from '../../../ui/scrollEdges.js'
import { useCricketTurn } from '../../../hooks/useCricketTurn.js'
import {
  blankRound,
  cricketGrid,
  isCricket,
  isVersus,
  matchTotals,
  oppName,
  pendingWords,
  roundErrors,
  roundFieldsOf,
  roundFromDraft,
  roundRows,
  roundToDraft,
} from '../../../utils/gameScorecard.js'
import { cricketDecided } from '../../../utils/cricket.js'
import { viewerLocale } from '../../../utils/format.js'
import { colorIdOf } from '../../../utils/trackerGlyph.js'
import g from './Game.module.css'

/* ---------------------------------------------------------------- totals */

export function Totals({ tracker, session, compact = false }) {
  const tot = matchTotals(tracker, session)
  const versus = isVersus(tracker)
  const cricket = isCricket(tracker)
  const grid = cricket ? cricketGrid(session) : null
  const sides = [{ who: 'You', text: tot.mineText || '0', closed: grid?.mine.closed }]
  if (versus) sides.push({ who: oppName(session), text: tot.oppText || '0', closed: grid?.opp.closed })
  return (
    <div className={[g.totals, compact && g.totalsCompact].filter(Boolean).join(' ')} data-label={colorIdOf(tracker)}>
      {sides.map((x) => (
        <p key={x.who} className={g.total}>
          <span className={g.totalWho}>{x.who}</span>
          <span className={g.totalNum}>{x.text}</span>
          {cricket && <span className={g.totalNote}>{`${x.closed} of 7 closed`}</span>}
        </p>
      ))}
    </div>
  )
}

/* ------------------------------------------------------------ the rounds */

export function RoundsTable({ tracker, session, onEdit, onDelete, editable = true }) {
  // On a narrow screen each side fades while more columns are hidden there.
  const edges = useScrollEdges('x')
  const rows = roundRows(tracker, session)
  const versus = isVersus(tracker)
  const opp = oppName(session)
  const cricket = isCricket(tracker)
  if (!rows.length) return null
  return (
    <div ref={edges} className={g.tableWrap}>
      <table className={g.table}>
        <caption className="sr">{cricket ? 'Turns so far' : 'Rounds so far'}</caption>
        <thead>
          <tr>
            <th scope="col">{cricket ? 'Turn' : 'Round'}</th>
            <th scope="col">You</th>
            {versus && <th scope="col">{opp}</th>}
            {editable && (
              <th scope="col">
                <span className="sr">Change</span>
              </th>
            )}
          </tr>
        </thead>
        <tbody>
          {rows.map((r, i) => (
            <tr key={r.n}>
              <th scope="row" className={g.roundN}>
                {r.n}
              </th>
              <td>{r.mine || <span className="sr">Nothing</span>}</td>
              {versus && <td>{r.opp || <span className="sr">Nothing</span>}</td>}
              {editable && (
                <td className={g.menuCell}>
                  <Menu
                    label={`Change ${cricket ? 'turn' : 'round'} ${r.n}`}
                    items={[...(cricket ? [] : [{ label: 'Edit', onSelect: () => onEdit?.(i, r.round) }]), { label: 'Delete', onSelect: () => onDelete?.(i) }]}
                  />
                </td>
              )}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

/* -------------------------------------------------------- the round form */

function Input({ f, value, onChange, error, hideLabel }) {
  if (f.type === 'toggle') return <Checkbox label={f.label} checked={!!value} onChange={(e) => onChange(e.target.checked)} />
  if (f.type === 'choice') {
    const opts = (f.vocabulary || []).map((w) => ({ value: w, label: w }))
    return <Select label={f.label} lead={hideLabel ? undefined : f.label} look="outline" value={value || ''} options={[{ value: '', label: 'Pick one' }, ...opts]} onChange={onChange} />
  }
  return (
    <Field
      label={f.label}
      hideLabel={hideLabel}
      type={f.type === 'text' ? 'text' : 'number'}
      unit={f.type === 'text' ? undefined : f.unit || undefined}
      value={value ?? ''}
      error={error || undefined}
      autoComplete="off"
      maxLength={f.type === 'text' ? 300 : 16}
      onChange={(e) => onChange(e.target.value)}
    />
  )
}

/**
 * The form for one round: a fieldset per side ("You", and the opponent).
 * `onSubmit(round)` resolves `{ ok }`; on ok the form clears (a new round)
 * and focus goes back to its first field.
 */
export function RoundForm({ tracker, session, initial = null, onSubmit, submitLabel, busy = false, formId, hideSubmit = false }) {
  const fields = roundFieldsOf(tracker)
  const versus = isVersus(tracker)
  const locale = viewerLocale()
  const opp = oppName(session)
  const [draft, setDraft] = useState(() => initial || blankRound(fields))
  const [tried, setTried] = useState(false)
  const [empty, setEmpty] = useState(false)
  const ref = useRef(null)
  const errors = roundErrors(fields, draft, { versus, locale })
  const single = fields.length === 1
  const set = (side, key) => (v) => {
    setEmpty(false)
    setDraft((d) => ({ ...d, [side]: { ...d[side], [key]: v } }))
  }

  const submit = async (e) => {
    e.preventDefault()
    setTried(true)
    if (busy || errors.mine.length || errors.opp.length) return
    const round = roundFromDraft(fields, draft, { versus, locale })
    if (!round) {
      setEmpty(true)
      return
    }
    const res = await onSubmit?.(round)
    if (res?.ok !== false && !initial) {
      setDraft(blankRound(fields))
      setTried(false)
      requestAnimationFrame(() => ref.current?.querySelector('input, select')?.focus())
    }
  }

  if (!fields.length) return <p className={g.note}>This game has no score columns yet. Add one in its settings.</p>

  return (
    <form id={formId} ref={ref} className={g.form} onSubmit={submit} noValidate data-round-form="">
      <div className={versus ? g.sides : g.side}>
        {(versus ? ['mine', 'opp'] : ['mine']).map((side) => (
          <fieldset key={side} className={g.sideSet}>
            <legend className={versus ? g.sideLegend : 'sr'}>{side === 'mine' ? 'You' : opp}</legend>
            <div className={single ? g.inputsOne : g.inputs}>
              {fields.map((f) => (
                <Input key={f.key} f={f} value={draft[side]?.[f.key]} onChange={set(side, f.key)} hideLabel={single && versus} error={tried && errors[side].includes(f.key) ? 'A number, like 12 or 7.5' : ''} />
              ))}
            </div>
          </fieldset>
        ))}
      </div>
      {empty && (
        <p className={g.formError} role="alert">
          <Icons.alert size={16} />
          Type a score first.
        </p>
      )}
      {!hideSubmit && (
        <div>
          <Button type="submit" variant="secondary" size="md" busy={busy} busyLabel="Saving" icon={initial ? undefined : <Icons.plus size={16} />}>
            {submitLabel}
          </Button>
        </div>
      )}
    </form>
  )
}

/** A round changed in a sheet: its form, with Save in the sheet's foot. */
export function RoundSheet({ open, onClose, tracker, session, index, round, onSave, busy }) {
  const formId = useId()
  const fields = roundFieldsOf(tracker)
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={`Round ${index + 1}`}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button type="submit" form={formId} variant="label" color={colorIdOf(tracker)} full busy={busy} busyLabel="Saving">
            Save the round
          </Button>
        </>
      }
    >
      {open && (
        <RoundForm
          tracker={tracker}
          session={session}
          initial={roundToDraft(fields, round)}
          formId={formId}
          hideSubmit
          busy={busy}
          onSubmit={async (r) => {
            const res = await onSave(r)
            if (res?.ok !== false) onClose()
            return res
          }}
        />
      )}
    </ResponsiveSheet>
  )
}

/* ---------------------------------------------------------------- cricket */

function MarkGlyph({ marks }) {
  const c = Math.min(3, Math.max(0, marks))
  if (!c) return null
  return (
    <svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true" focusable="false" className={g.mark}>
      <line x1="6" y1="18" x2="18" y2="6" />
      {c >= 2 && <line x1="6" y1="6" x2="18" y2="18" />}
      {c >= 3 && <circle cx="12" cy="12" r="9.5" />}
    </svg>
  )
}

export function CricketBoard({ tracker, session, match }) {
  const turn = useCricketTurn(session, { busy: match.busy })
  const edges = useScrollEdges('x')
  const opp = oppName(session)
  const grid = cricketGrid(session, turn.pending, turn.thrower)
  const who = turn.thrower === 'mine' ? 'you' : opp
  const words = pendingWords(turn.pending)
  const decided = cricketDecided(session)
  const commit = () =>
    turn.commit((thrower, fieldValues) => match.addRound(session, thrower === 'mine' ? { fields: fieldValues } : { fields: [], oppFields: fieldValues }))
  return (
    <div className={g.cricket} data-label={colorIdOf(tracker)} data-cricket-board="">
      <Segmented
        kind="radio"
        label="Who is throwing"
        items={[
          { value: 'mine', label: 'You throw' },
          { value: 'opp', label: `${opp} throws` },
        ]}
        value={turn.thrower}
        onChange={turn.setThrower}
      />
      <div ref={edges} className={g.tableWrap}>
        <table className={g.grid} data-thrower={turn.thrower}>
          <caption className="sr">Marks on 20 down to 15 and the bull. Press a number to add a mark this turn.</caption>
          <thead>
            <tr>
              <th scope="col" data-side="mine">
                You
              </th>
              <th scope="col">
                <span className="sr">Target</span>
              </th>
              <th scope="col" data-side="opp">
                {opp}
              </th>
            </tr>
          </thead>
          <tbody>
            {grid.rows.map((r) => (
              <tr key={r.key}>
                <td data-side="mine" data-closed={r.mine.closed || undefined}>
                  <MarkGlyph marks={r.mine.marks} />
                  <span className="sr">{r.mine.words}</span>
                </td>
                <th scope="row">
                  <button
                    type="button"
                    className={g.target}
                    data-dead={(r.mine.closed && r.opp.closed) || undefined}
                    aria-disabled={match.busy || undefined}
                    onClick={() => turn.bump(r.key)}
                    aria-label={`${r.label}: a mark for ${who}${r.pending ? `, ${r.pending} this turn` : ''}${r.mine.closed && r.opp.closed ? ', closed by both' : ''}`}
                  >
                    <span>{r.label}</span>
                    {r.pending > 0 && <span className={g.pending} aria-hidden="true">{`+${r.pending}`}</span>}
                  </button>
                </th>
                <td data-side="opp" data-closed={r.opp.closed || undefined}>
                  <MarkGlyph marks={r.opp.marks} />
                  <span className="sr">{r.opp.words}</span>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <p className={g.turnLine} role="status">
        {words ? `This turn: ${words}` : decided ? 'Everything is closed with the lead. End the match when you are ready.' : `Press the numbers ${who === 'you' ? 'you' : opp} hit, then score the turn.`}
      </p>
      <div className={g.turnRow}>
        <Button variant="secondary" size="md" aria-disabled={!turn.pendingCount || match.busy || undefined} busy={match.busy} busyLabel="Saving" onClick={() => turn.pendingCount && commit()}>
          Score the turn
        </Button>
        {turn.pendingCount > 0 && (
          <Button variant="text" size="sm" onClick={turn.clear}>
            Clear
          </Button>
        )}
      </div>
    </div>
  )
}

/* ------------------------------------------------------------- the card */

/**
 * @param {{ tracker, session, match: ReturnType<typeof import('../../../hooks/useGameMatch.js').useGameMatch>,
 *   editable?: boolean }} props
 */
export default function Scorecard({ tracker, session, match, editable = true }) {
  const [editing, setEditing] = useState(null) // { index, round }
  const cardRef = useRef(null)
  const cricket = isCricket(tracker)
  const n = (session?.value?.rounds || []).length + 1
  // Delete takes its row (and the menu focus would go back to) away: focus
  // the round that took its place, else the one before, else the next
  // round's first field (or the cricket grid).
  const deleteRound = async (index) => {
    const res = await match.deleteRound(session, index)
    if (res?.ok === false) return
    requestAnimationFrame(() => {
      const card = cardRef.current
      if (!card?.isConnected) return
      const menus = card.querySelectorAll('tbody button[aria-haspopup="menu"]')
      const next =
        menus[index] ||
        menus[index - 1] ||
        card.querySelector('[data-round-form] input, [data-round-form] select, [data-cricket-board] [role="radio"][tabindex="0"]')
      next?.focus()
    })
  }
  return (
    <div className={g.card} ref={cardRef}>
      <Totals tracker={tracker} session={session} />
      {/* Cricket is played on its grid, so the grid comes first and the turns follow; a points game reads its rounds, then adds the next. */}
      {editable && cricket && <CricketBoard tracker={tracker} session={session} match={match} />}
      <RoundsTable
        tracker={tracker}
        session={session}
        editable={editable}
        onEdit={(index, round) => setEditing({ index, round })}
        onDelete={deleteRound}
      />
      {editable && !cricket && (
        <RoundForm tracker={tracker} session={session} busy={match.busy} submitLabel={`Add round ${n}`} onSubmit={(round) => match.addRound(session, round)} />
      )}
      <RoundSheet
        open={!!editing}
        onClose={() => setEditing(null)}
        tracker={tracker}
        session={session}
        index={editing?.index ?? 0}
        round={editing?.round}
        busy={match.busy}
        onSave={(round) => match.editRound(session, editing.index, round)}
      />
    </div>
  )
}
