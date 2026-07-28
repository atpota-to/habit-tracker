import { useState } from 'react'
import { cricketState, markGlyph, CRICKET_KEYS, MARKS_TO_CLOSE } from '../utils/cricket.js'
import Segmented from './Segmented.jsx'
import Btn from './grain/Btn.jsx'
import Row, { Group } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import { cx } from '../utils/grain.js'

// The Cricket fast-entry scoreboard, in Grain: the BOARD IS A RUN OF ROWS. One
// 2-unit row per target (20→15, Bull), the two sides' committed marks read as
// the row's own cells. The ACTIVE thrower's cell is the control — each tap adds
// a mark to the in-progress turn (shown as a live accent "+n"); "Score turn"
// commits the turn as one round via onCommitTurn(side, fieldValues) and flips
// the thrower. Points + closing are derived live by the Cricket engine, so they
// read in the accent.
const LABEL = (key) => (key === 'bull' ? 'Bull' : key.replace(/^n/, ''))

const THROWER_OPTIONS = [
  { value: 'mine', label: 'You' },
  { value: 'opp', label: 'Opp' },
]

// geometry only — the three cells of a board row (side · target · side)
const BOARD_ROW = {
  display: 'grid',
  gridTemplateColumns: '1fr 5ch 1fr',
  gap: 'var(--sp-3)',
  alignItems: 'center',
  width: '100%',
}

export default function CricketGrid({ session, busy, onCommitTurn }) {
  const [thrower, setThrower] = useState('mine')
  const [pending, setPending] = useState({}) // { key: marksThisTurn }

  const st = cricketState(session)
  const pendingCount = Object.values(pending).reduce((a, b) => a + b, 0)

  const bump = (key) => {
    if (busy) return
    setPending((p) => ({ ...p, [key]: (p[key] || 0) + 1 }))
  }
  const clearPending = () => setPending({})

  const commit = async () => {
    if (busy || !pendingCount) return
    const fvs = Object.entries(pending)
      .filter(([, v]) => v > 0)
      .map(([key, value]) => ({ key, value }))
    const res = await onCommitTurn(thrower, fvs)
    if (res?.ok !== false) {
      setPending({})
      setThrower((t) => (t === 'mine' ? 'opp' : 'mine')) // auto-alternate
    }
  }

  const cell = (colSide, key) => {
    const s = colSide === 'mine' ? st.mine : st.opp
    const committed = s.marks[key] || 0
    const pend = colSide === thrower ? pending[key] || 0 : 0
    const closed = committed >= MARKS_TO_CLOSE
    const active = colSide === thrower
    return (
      <button
        type="button"
        className="g-btn g-btn--sm"
        style={{ width: '100%' }}
        onClick={active ? () => bump(key) : undefined}
        disabled={!active || busy}
        aria-label={`${colSide === 'mine' ? 'You' : 'Opponent'} ${LABEL(key)}: ${committed} marks${pend ? ` (+${pend})` : ''}`}
      >
        {/* a closed number is DERIVED state; a pending mark is LIVE — both accent */}
        <span className={cx('g-num', closed && 'g-ac')}>{markGlyph(committed) || '·'}</span>
        {pend > 0 && <span className="g-num g-ac">+{pend}</span>}
      </button>
    )
  }

  return (
    <div className="g-stack">
      <Group>
        <Row units={1} label="You" value={st.mine.points} tone="accent" />
        <Row units={1} label="Opp" value={st.opp.points} tone="accent" />
        <Row
          units={1}
          label="Closed"
          value={`${st.mine.closedCount}/${CRICKET_KEYS.length} · ${st.opp.closedCount}/${CRICKET_KEYS.length}`}
          tone="quiet"
        />
      </Group>

      <Section label="Board">
        <Group>
          {CRICKET_KEYS.map((key) => (
            <div className="g-u2" key={key}>
              <div className="g-row g-row--pe" style={BOARD_ROW}>
                {cell('mine', key)}
                <span className="g-k" style={{ textAlign: 'center' }}>
                  <b>{LABEL(key)}</b>
                </span>
                {cell('opp', key)}
              </div>
            </div>
          ))}
        </Group>
      </Section>

      <Section label="Throwing">
        <Segmented
          value={thrower}
          onChange={setThrower}
          options={THROWER_OPTIONS}
          block
          ariaLabel="Who is throwing"
        />
        <div className="g-inline g-mt-3">
          {pendingCount > 0 && (
            <Btn variant="quiet" onClick={clearPending} disabled={busy}>
              Clear
            </Btn>
          )}
          <Btn variant="primary" className="g-grow" onClick={commit} disabled={busy || !pendingCount}>
            Score turn ({thrower === 'mine' ? 'You' : 'Opp'}
            {pendingCount ? ` · ${pendingCount}` : ''})
          </Btn>
        </div>
        <p className="g-lede g-mt-3">
          Tap the {thrower === 'mine' ? 'left' : 'right'} cell to add marks for this turn, then Score turn. Three marks
          close a number; extra hits score points until your opponent closes it too.
        </p>
      </Section>
    </div>
  )
}
