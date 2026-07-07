import { useState, useEffect } from 'react'
import { Trash2, Plus } from 'lucide-react'
import Sheet from './Sheet.jsx'
import {
  useTrackers,
  startGameSession,
  addGameRound,
  deleteGameRound,
  endGameSession,
  deleteGameSession,
} from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { useScreen, exitFocus } from '../state/screenStore.js'
import { useWakeLock } from '../hooks/useWakeLock.js'
import SheetScreenControls from './SheetScreenControls.jsx'
import { substrateStyle } from '../constants/kinds.js'
import { gameSessionTotal, deriveGameResult } from '../utils/analytics.js'
import { deriveCricketResult } from '../utils/cricket.js'
import CricketGrid from './CricketGrid.jsx'
import { toStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'

// Assemble a #fieldValue[] bag from an editable draft, per the roundFields schema
// (mirrors FormComposerSheet.draftToFields).
function draftToFieldValues(fields, draft) {
  const out = []
  for (const f of fields) {
    const val = draft[f.key]
    if (f.type === 'toggle') out.push({ key: f.key, value: val ? 1 : 0 })
    else if (f.type === 'text') {
      if (String(val ?? '').trim()) out.push({ key: f.key, text: String(val).trim() })
    } else if (f.type === 'choice') {
      if (val) out.push({ key: f.key, choice: val })
    } else if (String(val ?? '').trim() !== '' && !Number.isNaN(Number(val))) {
      out.push({ key: f.key, value: toStored(Number(val), f.scale || 0) })
    }
  }
  return out
}

const blankDraft = (fields) => Object.fromEntries((fields || []).map((f) => [f.key, f.type === 'toggle' ? false : '']))

// One control per round field (shared by the You / Opponent columns).
function RoundFieldInputs({ fields, draft, setField, busy }) {
  return (
    <div className="stack" style={{ gap: 8 }}>
      {fields.map((f) => (
        <div className="field" key={f.key} style={{ margin: 0 }}>
          <label className="tiny">
            {f.label || f.key}
            {f.unit ? ` (${f.unit})` : ''}
          </label>
          {f.type === 'toggle' ? (
            <button
              type="button"
              className={`chip${draft[f.key] ? ' chip-active' : ''}`}
              onClick={() => setField(f.key, !draft[f.key])}
              aria-pressed={!!draft[f.key]}
              disabled={busy}
            >
              {draft[f.key] ? 'Yes' : 'No'}
            </button>
          ) : f.type === 'choice' ? (
            <select className="select" value={draft[f.key] || ''} onChange={(e) => setField(f.key, e.target.value)} disabled={busy}>
              <option value="">—</option>
              {(f.vocabulary || []).map((c) => (
                <option key={c} value={c}>
                  {c}
                </option>
              ))}
            </select>
          ) : f.type === 'text' ? (
            <input className="input" value={draft[f.key] || ''} onChange={(e) => setField(f.key, e.target.value)} maxLength={2000} disabled={busy} />
          ) : (
            <input
              className="input tnum"
              type="number"
              inputMode="decimal"
              value={draft[f.key] || ''}
              onChange={(e) => setField(f.key, e.target.value)}
              disabled={busy}
            />
          )}
        </div>
      ))}
    </div>
  )
}

export default function GameScorecardSheet({ open, uri, rkey, onClose }) {
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const v = tracker?.value || {}
  const roundFields = v.roundFields || []
  const scoring = v.scoring || null
  const versus = v.format !== 'solo'
  const cricket = v.entryMode === 'cricket'
  const resultMode = v.resultMode || (versus ? 'derived' : 'none')
  const scoreScale = (() => {
    // count aggregation is a plain round count (scale 0); else the field's scale.
    if (!scoring?.key || scoring.aggregation === 'count') return 0
    const f = roundFields.find((x) => x.key === scoring.key)
    return f?.scale || 0
  })()

  // Which session this sheet is driving. Seed from the route rkey; a fresh Start
  // creates a new session and we switch to its rkey to keep logging.
  const [activeRkey, setActiveRkey] = useState(rkey || null)
  const [opponent, setOpponent] = useState('')
  const [myDraft, setMyDraft] = useState(() => blankDraft(roundFields))
  const [oppDraft, setOppDraft] = useState(() => blankDraft(roundFields))
  const [busy, setBusy] = useState(false)

  // Keep the screen awake during a live match; leave focus mode on close.
  const { keepAwake, focus } = useScreen()
  useWakeLock(open && (keepAwake || focus))
  useEffect(() => {
    if (!open) exitFocus()
  }, [open])

  useEffect(() => {
    if (!open) return
    setActiveRkey(rkey || null)
    setOpponent('')
    setMyDraft(blankDraft(roundFields))
    setOppDraft(blankDraft(roundFields))
    setBusy(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, uri, rkey])

  const session = activeRkey && tracker ? (entriesByTracker[tracker.uri] || []).find((e) => e.rkey === activeRkey) : null
  const started = !!session
  const finished = !!session?.value?.endedAt || !!session?.value?.result
  const rounds = session?.value?.rounds || []

  const myTotal = scoring?.key && started ? gameSessionTotal(session, scoring, { side: 'mine', scale: scoreScale }) : null
  const oppTotal = scoring?.key && started && versus ? gameSessionTotal(session, scoring, { side: 'opp', scale: scoreScale }) : null
  const derived = started
    ? cricket
      ? deriveCricketResult(session)
      : versus && scoring?.key
        ? deriveGameResult(session, scoring, { scale: scoreScale })
        : null
    : null

  // Commit a Cricket turn: the thrower's marks ride fields (mine) or oppFields (opp).
  const commitCricketTurn = async (thrower, fieldValues) => {
    if (!session || busy) return { ok: false }
    if (!fieldValues.length) return { ok: false }
    setBusy(true)
    try {
      const round = thrower === 'opp' ? { oppFields: fieldValues } : { fields: fieldValues }
      return await addGameRound(tracker, session, round)
    } finally {
      setBusy(false)
    }
  }
  const undoLastTurn = async () => {
    if (!session || busy || !rounds.length) return
    setBusy(true)
    try {
      await deleteGameRound(tracker, session, rounds.length - 1)
    } finally {
      setBusy(false)
    }
  }

  const setMy = (k, val) => setMyDraft((d) => ({ ...d, [k]: val }))
  const setOpp = (k, val) => setOppDraft((d) => ({ ...d, [k]: val }))
  const fmt = (n) => (n == null ? '—' : formatNum(n))

  const start = async () => {
    if (!tracker || busy) return
    setBusy(true)
    try {
      const res = await startGameSession(tracker, { opponent: opponent.trim() || undefined })
      if (res?.ok) setActiveRkey(res.rkey)
    } finally {
      setBusy(false)
    }
  }

  const addRound = async () => {
    if (!session || busy) return
    const mine = draftToFieldValues(roundFields, myDraft)
    const opp = versus ? draftToFieldValues(roundFields, oppDraft) : []
    if (!mine.length && !opp.length) {
      pushToast('Enter a score for the round.', 'info')
      return
    }
    setBusy(true)
    try {
      const res = await addGameRound(tracker, session, { fields: mine, oppFields: opp })
      if (res?.ok) {
        setMyDraft(blankDraft(roundFields))
        setOppDraft(blankDraft(roundFields))
      }
    } finally {
      setBusy(false)
    }
  }

  const removeRound = async (index) => {
    if (!session || busy) return
    setBusy(true)
    try {
      await deleteGameRound(tracker, session, index)
    } finally {
      setBusy(false)
    }
  }

  const end = async (result) => {
    if (!session || busy) return
    setBusy(true)
    try {
      const res = await endGameSession(tracker, session, result ? { result } : {})
      if (res?.ok) {
        pushToast('Match saved', 'success', 2000)
        onClose()
      }
    } finally {
      setBusy(false)
    }
  }

  const abandon = async () => {
    if (!session) {
      onClose()
      return
    }
    setBusy(true)
    try {
      await deleteGameSession(tracker, session)
      pushToast('Match discarded', 'info', 2500)
      onClose()
    } finally {
      setBusy(false)
    }
  }

  // ---- footer ----
  let footer = null
  if (tracker && !started) {
    footer = (
      <>
        <button className="btn btn-lg btn-ghost" onClick={onClose} disabled={busy}>
          Cancel
        </button>
        <button className="btn btn-primary btn-lg grow" onClick={start} disabled={busy}>
          Start match
        </button>
      </>
    )
  } else if (tracker && started && !finished) {
    footer = (
      <>
        <button className="btn btn-lg btn-ghost danger-text" onClick={abandon} disabled={busy} aria-label="Discard match">
          <Trash2 size={18} />
        </button>
        {resultMode === 'manual' ? (
          <div className="row grow" style={{ gap: 6 }}>
            <button className="btn btn-lg grow" onClick={() => end('win')} disabled={busy}>Win</button>
            <button className="btn btn-lg grow" onClick={() => end('loss')} disabled={busy}>Loss</button>
            <button className="btn btn-lg grow" onClick={() => end('draw')} disabled={busy}>Draw</button>
          </div>
        ) : (
          <button className="btn btn-primary btn-lg grow" onClick={() => end()} disabled={busy}>
            {resultMode === 'derived' && derived ? `End — ${derived}` : 'End match'}
          </button>
        )}
      </>
    )
  } else if (tracker && finished) {
    footer = (
      <button className="btn btn-lg btn-ghost grow" onClick={onClose} disabled={busy}>
        Close
      </button>
    )
  }

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={started ? v.name || 'Match' : `New ${v.name || 'match'}`}
      headerActions={tracker ? <SheetScreenControls /> : null}
      footer={footer}
    >
      {tracker && (
        <div className="stack gap-16" style={substrateStyle('game')}>
          {!started && (
            <>
              {versus && (
                <div className="field">
                  <label>Opponent (optional)</label>
                  <input
                    className="input"
                    value={opponent}
                    onChange={(e) => setOpponent(e.target.value)}
                    placeholder="Who are you playing?"
                    maxLength={100}
                    disabled={busy}
                  />
                </div>
              )}
              <p className="muted small" style={{ margin: 0 }}>
                Start the match, then log each round as you go. You can end it anytime.
              </p>
            </>
          )}

          {started && cricket && (
            <>
              <CricketGrid session={session} busy={busy} onCommitTurn={commitCricketTurn} />
              {!finished && rounds.length > 0 && (
                <button className="btn btn-ghost" onClick={undoLastTurn} disabled={busy} style={{ alignSelf: 'flex-start' }}>
                  <Trash2 size={14} /> Undo last turn
                </button>
              )}
              {finished && session.value?.result && (
                <p className="muted small" style={{ margin: 0 }}>Match ended — {session.value.result}.</p>
              )}
            </>
          )}

          {started && !cricket && (
            <>
              {/* running score header */}
              <div className="row" style={{ gap: 12, alignItems: 'baseline', justifyContent: 'space-between' }}>
                <div>
                  <div className="tiny muted">You</div>
                  <div className="tnum" style={{ fontSize: 24, fontWeight: 600 }}>{fmt(myTotal)}</div>
                </div>
                {versus && (
                  <div style={{ textAlign: 'right' }}>
                    <div className="tiny muted">{session.value?.opponent || 'Opponent'}</div>
                    <div className="tnum" style={{ fontSize: 24, fontWeight: 600 }}>{fmt(oppTotal)}</div>
                  </div>
                )}
              </div>

              {/* logged rounds */}
              {rounds.length > 0 && (
                <div className="stack" style={{ gap: 4 }}>
                  {rounds.map((r, i) => {
                    const mineVal = scoring?.key ? gameSessionTotal({ value: { rounds: [r] } }, scoring, { side: 'mine', scale: scoreScale }) : null
                    const oppVal = scoring?.key && versus ? gameSessionTotal({ value: { rounds: [r] } }, scoring, { side: 'opp', scale: scoreScale }) : null
                    return (
                      <div className="row" key={i} style={{ gap: 8, alignItems: 'center' }}>
                        <span className="tiny muted" style={{ width: 48 }}>Round {i + 1}</span>
                        <span className="tnum grow">{fmt(mineVal)}{versus ? ` — ${fmt(oppVal)}` : ''}</span>
                        {!finished && (
                          <button className="btn btn-icon btn-ghost" onClick={() => removeRound(i)} disabled={busy} aria-label={`Remove round ${i + 1}`}>
                            <Trash2 size={14} />
                          </button>
                        )}
                      </div>
                    )
                  })}
                </div>
              )}

              {/* add-round form */}
              {!finished && (
                <div className="stack" style={{ gap: 12 }}>
                  <div className="row" style={{ gap: 16, alignItems: 'flex-start' }}>
                    <div className="grow">
                      {versus && <div className="tiny muted" style={{ marginBottom: 4 }}>You</div>}
                      <RoundFieldInputs fields={roundFields} draft={myDraft} setField={setMy} busy={busy} />
                    </div>
                    {versus && (
                      <div className="grow">
                        <div className="tiny muted" style={{ marginBottom: 4 }}>{session.value?.opponent || 'Opponent'}</div>
                        <RoundFieldInputs fields={roundFields} draft={oppDraft} setField={setOpp} busy={busy} />
                      </div>
                    )}
                  </div>
                  <button className="btn btn-note" onClick={addRound} disabled={busy}>
                    <Plus size={16} /> Add round
                  </button>
                </div>
              )}

              {finished && session.value?.result && (
                <p className="muted small" style={{ margin: 0 }}>Match ended — {session.value.result}.</p>
              )}
            </>
          )}
        </div>
      )}
    </Sheet>
  )
}
