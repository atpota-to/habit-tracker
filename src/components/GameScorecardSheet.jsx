import { useState, useEffect } from 'react'
import { Trash2, Plus } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Btn from './grain/Btn.jsx'
import { TextField } from './grain/Field.jsx'
import Select from './grain/Select.jsx'
import Toggle from './grain/Toggle.jsx'
import Section from './grain/Section.jsx'
import EmptyState from './grain/EmptyState.jsx'
import Row, { Group } from './grain/Row.jsx'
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
const fieldLabel = (f) => `${f.label || f.key}${f.unit ? ` (${f.unit})` : ''}`

// One control per round field (shared by the You / Opponent columns).
function RoundFieldInputs({ fields, draft, setField, busy }) {
  return (
    <div className="g-stack">
      {fields.map((f) =>
        f.type === 'toggle' ? (
          <Group key={f.key}>
            <Toggle
              label={fieldLabel(f)}
              checked={!!draft[f.key]}
              onChange={(v) => setField(f.key, v)}
              onLabel="Yes"
              offLabel="No"
              disabled={busy}
            />
          </Group>
        ) : f.type === 'choice' ? (
          <Select
            key={f.key}
            label={fieldLabel(f)}
            value={draft[f.key] || ''}
            onChange={(v) => setField(f.key, v)}
            disabled={busy}
            options={[{ value: '', label: '—' }, ...(f.vocabulary || []).map((c) => ({ value: c, label: c }))]}
          />
        ) : f.type === 'text' ? (
          <TextField
            key={f.key}
            label={fieldLabel(f)}
            value={draft[f.key] || ''}
            onChange={(v) => setField(f.key, v)}
            maxLength={2000}
            disabled={busy}
          />
        ) : (
          <TextField
            key={f.key}
            label={fieldLabel(f)}
            type="number"
            inputMode="decimal"
            value={draft[f.key] || ''}
            onChange={(v) => setField(f.key, v)}
            disabled={busy}
          />
        ),
      )}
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
      <div className="g-inline">
        <Btn variant="quiet" onClick={onClose} disabled={busy}>
          Cancel
        </Btn>
        <Btn variant="primary" className="g-grow" onClick={start} disabled={busy}>
          Start match
        </Btn>
      </div>
    )
  } else if (tracker && started && !finished) {
    footer = (
      <div className="g-inline">
        <Btn variant="danger" iconOnly icon={<Trash2 size={18} />} onClick={abandon} disabled={busy} ariaLabel="Discard match" />
        {resultMode === 'manual' ? (
          <>
            <Btn className="g-grow" onClick={() => end('win')} disabled={busy}>
              Win
            </Btn>
            <Btn className="g-grow" onClick={() => end('loss')} disabled={busy}>
              Loss
            </Btn>
            <Btn className="g-grow" onClick={() => end('draw')} disabled={busy}>
              Draw
            </Btn>
          </>
        ) : (
          <Btn variant="primary" className="g-grow" onClick={() => end()} disabled={busy}>
            {resultMode === 'derived' && derived ? `End — ${derived}` : 'End match'}
          </Btn>
        )}
      </div>
    )
  } else if (tracker && finished) {
    footer = (
      <Btn variant="quiet" block onClick={onClose} disabled={busy}>
        Close
      </Btn>
    )
  }

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={v.name || 'Match'}
      headerActions={tracker ? <SheetScreenControls /> : null}
      footer={footer}
    >
      {tracker && (
        // g-mt-4: the sheet body has no top padding, so the "YOU" caps label of
        // the scoreboard sat flush on the head's hairline.
        <div className="g-stack g-mt-4">
          {!started && (
            <>
              {versus && (
                <TextField
                  label="Opponent"
                  placeholder="Who are you playing?"
                  value={opponent}
                  onChange={setOpponent}
                  maxLength={100}
                  disabled={busy}
                  hint="Optional"
                />
              )}
              <p className="g-lede">
                {roundFields.length === 0
                  ? 'This scorecard has no round fields yet — add them in the tracker’s settings before you play.'
                  : 'Start the match, then log each round as you go. You can end it anytime.'}
              </p>
            </>
          )}

          {started && cricket && (
            <>
              <CricketGrid session={session} busy={busy} onCommitTurn={commitCricketTurn} />
              {!finished && rounds.length > 0 && (
                <div>
                  <Btn variant="quiet" icon={<Trash2 size={14} />} onClick={undoLastTurn} disabled={busy}>
                    Undo last turn
                  </Btn>
                </div>
              )}
              {finished && session.value?.result && <p className="g-lede">Match ended — {session.value.result}.</p>}
            </>
          )}

          {started && !cricket && (
            <>
              {/* Running score — derived, so it reads in the accent. Drawn only
                  when the tracker actually scores something: with no scoring
                  field `fmt(null)` put a bare em-dash at 2rem in each column,
                  which read as two stray accent rules. `.g-cols-3` (136px floor)
                  keeps the two sides paired at 320px, where `.g-cols` stacked
                  them and left the opponent's total right-aligned under
                  nothing. */}
              {scoring?.key && (
                <div className="g-cols-3">
                  <div>
                    <div className="g-label">You</div>
                    <div className="g-hero-num g-ac">{fmt(myTotal)}</div>
                  </div>
                  {versus && (
                    <div style={{ textAlign: 'right' }}>
                      <div className="g-label">{session.value?.opponent || 'Opponent'}</div>
                      <div className="g-hero-num g-ac">{fmt(oppTotal)}</div>
                    </div>
                  )}
                </div>
              )}

              {rounds.length > 0 && (
                <Section label="Rounds">
                  <Group>
                    {rounds.map((r, i) => {
                      const mineVal = scoring?.key
                        ? gameSessionTotal({ value: { rounds: [r] } }, scoring, { side: 'mine', scale: scoreScale })
                        : null
                      const oppVal =
                        scoring?.key && versus
                          ? gameSessionTotal({ value: { rounds: [r] } }, scoring, { side: 'opp', scale: scoreScale })
                          : null
                      return (
                        <Row key={i} units={2} rowClassName="g-row--pe">
                          <span className="g-k g-trunc">
                            <b>{`Round ${i + 1}`}</b>
                          </span>
                          <span className="g-v">
                            {fmt(mineVal)}
                            {versus ? ` — ${fmt(oppVal)}` : ''}
                          </span>
                          {!finished && (
                            <Btn
                              variant="quiet"
                              iconOnly
                              icon={<Trash2 size={14} />}
                              onClick={() => removeRound(i)}
                              disabled={busy}
                              ariaLabel={`Remove round ${i + 1}`}
                            />
                          )}
                        </Row>
                      )
                    })}
                  </Group>
                </Section>
              )}

              {!finished && (
                <Section label="Add a round">
                  {/* A game with no round fields configured used to render two
                      bare "YOU"/"OPPONENT" caps labels over nothing and an Add
                      round button that could only ever toast an error. */}
                  {roundFields.length === 0 ? (
                    <EmptyState bare>
                      This scorecard has no round fields yet. Add them in the tracker’s settings and rounds can go
                      here.
                    </EmptyState>
                  ) : (
                    <div className="g-stack">
                      {versus ? (
                        <div className="g-cols">
                          <div>
                            <div className="g-label">You</div>
                            <RoundFieldInputs fields={roundFields} draft={myDraft} setField={setMy} busy={busy} />
                          </div>
                          <div>
                            <div className="g-label">{session.value?.opponent || 'Opponent'}</div>
                            <RoundFieldInputs fields={roundFields} draft={oppDraft} setField={setOpp} busy={busy} />
                          </div>
                        </div>
                      ) : (
                        <RoundFieldInputs fields={roundFields} draft={myDraft} setField={setMy} busy={busy} />
                      )}
                      <Btn block icon={<Plus size={16} />} onClick={addRound} disabled={busy}>
                        Add round
                      </Btn>
                    </div>
                  )}
                </Section>
              )}

              {finished && session.value?.result && <p className="g-lede">Match ended — {session.value.result}.</p>}
            </>
          )}
        </div>
      )}
    </Sheet>
  )
}
