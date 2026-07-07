import { useState } from 'react'
import { cricketState, markGlyph, CRICKET_KEYS, MARKS_TO_CLOSE } from '../utils/cricket.js'

// The Cricket fast-entry scoreboard. Rows are the targets 20→15 + Bull; the You /
// Opp columns show each side's committed marks (╱ ✕ ⊘). The ACTIVE thrower's
// column is tappable — each tap adds a mark to the in-progress turn (shown as a
// faint pending overlay); "Score turn" commits the turn as one round via
// onCommitTurn(side, fieldValues) and flips the thrower. Points + closing are
// derived live by the Cricket engine.
const LABEL = (key) => (key === 'bull' ? 'Bull' : key.replace(/^n/, ''))

export default function CricketGrid({ session, busy, onCommitTurn }) {
  const [thrower, setThrower] = useState('mine')
  const [pending, setPending] = useState({}) // { key: marksThisTurn }

  const st = cricketState(session)
  const side = thrower === 'mine' ? st.mine : st.opp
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
        className={`cricket-cell${active ? ' cricket-cell-active' : ''}${closed ? ' cricket-cell-closed' : ''}`}
        onClick={active ? () => bump(key) : undefined}
        disabled={!active || busy}
        aria-label={`${colSide === 'mine' ? 'You' : 'Opponent'} ${LABEL(key)}: ${committed} marks${pend ? ` (+${pend})` : ''}`}
      >
        <span className="cricket-mark tnum">{markGlyph(committed) || '·'}</span>
        {pend > 0 && <span className="cricket-pending tnum">+{pend}</span>}
      </button>
    )
  }

  return (
    <div className="stack" style={{ gap: 12 }}>
      {/* points header */}
      <div className="row" style={{ justifyContent: 'space-between', alignItems: 'baseline' }}>
        <div>
          <div className="tiny muted">You</div>
          <div className="tnum" style={{ fontSize: 22, fontWeight: 600 }}>{st.mine.points}</div>
        </div>
        <div className="tiny muted">{st.mine.closedCount}/{CRICKET_KEYS.length} closed · {st.opp.closedCount}/{CRICKET_KEYS.length}</div>
        <div style={{ textAlign: 'right' }}>
          <div className="tiny muted">Opp</div>
          <div className="tnum" style={{ fontSize: 22, fontWeight: 600 }}>{st.opp.points}</div>
        </div>
      </div>

      {/* the board */}
      <div className="cricket-board">
        {CRICKET_KEYS.map((key) => (
          <div className="cricket-row" key={key}>
            {cell('mine', key)}
            <div className="cricket-num tnum">{LABEL(key)}</div>
            {cell('opp', key)}
          </div>
        ))}
      </div>

      {/* thrower + commit */}
      <div className="stack" style={{ gap: 8 }}>
        <div className="row" style={{ gap: 8, alignItems: 'center' }}>
          <span className="tiny muted">Throwing</span>
          <div className="segmented grow">
            <button type="button" className={thrower === 'mine' ? 'selected' : ''} onClick={() => setThrower('mine')} disabled={busy}>You</button>
            <button type="button" className={thrower === 'opp' ? 'selected' : ''} onClick={() => setThrower('opp')} disabled={busy}>Opp</button>
          </div>
        </div>
        <div className="row" style={{ gap: 8 }}>
          {pendingCount > 0 && (
            <button type="button" className="btn btn-ghost" onClick={clearPending} disabled={busy}>
              Clear
            </button>
          )}
          <button type="button" className="btn btn-primary grow" onClick={commit} disabled={busy || !pendingCount}>
            Score turn ({thrower === 'mine' ? 'You' : 'Opp'}{pendingCount ? ` · ${pendingCount}` : ''})
          </button>
        </div>
        <p className="tiny muted" style={{ margin: 0 }}>
          Tap the {thrower === 'mine' ? 'left' : 'right'} column to add marks for this turn, then Score turn. Three marks close a number; extra hits score points until your opponent closes it too.
        </p>
      </div>
    </div>
  )
}
