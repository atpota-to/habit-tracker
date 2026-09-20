import { useState } from 'react'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import { cricketState, markGlyph, CRICKET_KEYS, MARKS_TO_CLOSE } from '../utils/cricket.js'

/**
 * The Cricket board — MULTITRACK §H ("Scorecard: the players as rows, the
 * rounds as rows, the result as Words").
 *
 * A PLAIN TABLE in ink and rules: one line per target (20 → 15, Bull), your
 * marks at the left, the opponent's at the right, the target's name between
 * them. The thrower's own cell is the control: each tap adds a mark to the
 * turn in progress ("+2" beside the committed glyph), and "Score the turn"
 * commits it as one round through `onCommitTurn(side, fieldValues)` and hands
 * the darts over.
 *
 * Points and closing are derived live by the Cricket engine — figures, never
 * colour: there is no accent here and a closed number is marked by its glyph
 * and the word "closed", not by a hue (§0 rule 3).
 */

const LABEL = (key) => (key === 'bull' ? 'Bull' : key.replace(/^n/, ''))

const SIDES = [
  { id: 'mine', label: 'You' },
  { id: 'opp', label: 'Opponent' },
]

export default function CricketGrid({ session, busy, onCommitTurn }) {
  const [thrower, setThrower] = useState('mine')
  const [pending, setPending] = useState({}) // { key: marks this turn }

  const st = cricketState(session)
  const pendingCount = Object.values(pending).reduce((a, b) => a + b, 0)

  const bump = (key) => {
    if (busy) return
    setPending((p) => ({ ...p, [key]: (p[key] || 0) + 1 }))
  }

  const commit = async () => {
    if (busy || !pendingCount) return
    const fvs = Object.entries(pending)
      .filter(([, n]) => n > 0)
      .map(([key, value]) => ({ key, value }))
    const res = await onCommitTurn(thrower, fvs)
    if (res?.ok !== false) {
      setPending({})
      setThrower((t) => (t === 'mine' ? 'opp' : 'mine')) // the darts change hands
    }
  }

  const cell = (side, key) => {
    const s = side === 'mine' ? st.mine : st.opp
    const committed = s.marks[key] || 0
    const pend = side === thrower ? pending[key] || 0 : 0
    const closed = committed >= MARKS_TO_CLOSE
    const active = side === thrower
    const who = side === 'mine' ? 'You' : 'Opponent'
    return (
      <button
        type="button"
        className="mt-sb-cricketcell"
        onClick={active ? () => bump(key) : undefined}
        disabled={!active || busy}
        aria-label={`${who}, ${LABEL(key)}: ${committed} ${committed === 1 ? 'mark' : 'marks'}${closed ? ', closed' : ''}${pend ? `, ${pend} this turn` : ''}`}
      >
        <span className="mt-num">{markGlyph(committed) || '·'}</span>
        {pend > 0 ? <span className="mt-num">+{pend}</span> : null}
      </button>
    )
  }

  return (
    <>
      <Section label="Points">
        <Group>
          <Row k="You" v={String(st.mine.points)} t={`${st.mine.closedCount} of ${CRICKET_KEYS.length} closed`} />
          <Row k="Opponent" v={String(st.opp.points)} t={`${st.opp.closedCount} of ${CRICKET_KEYS.length} closed`} />
        </Group>
      </Section>

      <Section label="Board">
        <div className="mt-sb-cricket">
          <div className="mt-sb-crickethead">
            <span>You</span>
            <span className="mt-center">Target</span>
            <span className="mt-right">Opponent</span>
          </div>
          {CRICKET_KEYS.map((key) => (
            <div key={key} className="mt-sb-cricketrow">
              {cell('mine', key)}
              <span className="mt-sb-crickettarget">{LABEL(key)}</span>
              {cell('opp', key)}
            </div>
          ))}
        </div>
      </Section>

      <Section label="Throwing" note={pendingCount ? `${pendingCount} this turn` : undefined}>
        <Words value={thrower} onChange={setThrower} options={SIDES} ariaLabel="Who is throwing" />
        <div className="mt-sb-cricketacts">
          {pendingCount > 0 ? (
            <Btn variant="text" size="s" onClick={() => setPending({})} disabled={busy}>
              Clear the turn
            </Btn>
          ) : (
            <span />
          )}
          <Btn onClick={commit} disabled={busy || !pendingCount}>
            Score the turn
          </Btn>
        </div>
        <p className="mt-sb-best">
          Tap the {thrower === 'mine' ? 'left' : 'right'} cell to add marks, then score the turn. Three marks close a
          number; extra hits score points until the other player closes it too.
        </p>
      </Section>
    </>
  )
}
