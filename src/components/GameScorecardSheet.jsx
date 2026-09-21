import { useEffect, useState } from 'react'
import { useLocation } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import Empty from './mt/Empty.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Field, { TextInput, NumberInput } from './mt/Field.jsx'
import CricketGrid from './CricketGrid.jsx'
import SheetScreenControls from './SheetScreenControls.jsx'
import {
  useTrackers,
  startGameSession,
  addGameRound,
  deleteGameRound,
  endGameSession,
  deleteGameSession,
  restoreEntry,
} from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { useScreen, exitFocus } from '../state/screenStore.js'
import { useWakeLock } from '../hooks/useWakeLock.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useRecordUri } from '../hooks/useRecordUri.js'
import { recordPathForUri } from '../utils/sheetRoutes.js'
import { gameSessionTotal, deriveGameResult } from '../utils/analytics.js'
import { deriveCricketResult } from '../utils/cricket.js'
import { formatNum } from '../utils/format.js'
import { blankDraft, draftToFields, fieldKeyLine } from '../utils/soloBodyView.js'

/**
 * The scorecard — MULTITRACK §H ("Scorecard: the players as rows, the rounds
 * as rows, the result as Words"): the page at `/profile/:actor/:nsid/:rkey/log`
 * for a game track (RecordLog.jsx picks it by the record's collection).
 *
 * Before the throw: the opponent's name and one honest line. During: the two
 * players as a pair of rows carrying the running totals, the rounds as rows
 * you can drop one by one, and a round to add underneath. At the end the
 * result is `Words` — Win · Loss · Draw — when the track records it by hand,
 * or the derived one printed in the button when the track works it out itself.
 *
 * The match to RESUME rides the opener's hint (`openScorecard(uri, rkey)` →
 * `{ type: 'scorecard', uri, rkey }`); without one the page starts a fresh
 * match. Cricket has its own board (`CricketGrid`). The screen stays awake
 * while a match is live; Focus gets the chrome out of the way.
 */

const RESULTS = [
  { id: 'win', label: 'Win' },
  { id: 'loss', label: 'Loss' },
  { id: 'draw', label: 'Draw' },
]

const RESULT_WORD = { win: 'won', loss: 'lost', draw: 'drew' }

/** One control per round field, for one side. */
function RoundFields({ fields, draft, setField, busy, side }) {
  return (
    <>
      {fields.map((f) => {
        const k = fieldKeyLine(f)
        if (f.type === 'toggle') {
          return (
            <Field key={f.key} k={k} as="div">
              <Words
                value={draft[f.key] ? 'yes' : 'no'}
                onChange={(id) => setField(f.key, id === 'yes')}
                options={[
                  { id: 'no', label: 'No' },
                  { id: 'yes', label: 'Yes' },
                ]}
                ariaLabel={`${side} — ${k}`}
              />
            </Field>
          )
        }
        if (f.type === 'choice') {
          return (
            <Field key={f.key} k={k} as="div">
              <Words
                value={draft[f.key] || 'none'}
                onChange={(id) => setField(f.key, id === 'none' ? '' : id)}
                options={[{ id: 'none', label: 'Not set' }, ...(f.vocabulary || []).map((c) => ({ id: c, label: c }))]}
                ariaLabel={`${side} — ${k}`}
              />
            </Field>
          )
        }
        if (f.type === 'text') {
          return (
            <Field key={f.key} k={k}>
              <TextInput
                value={draft[f.key] || ''}
                onChange={(val) => setField(f.key, val)}
                maxLength={2000}
                disabled={busy}
              />
            </Field>
          )
        }
        return (
          <Field key={f.key} k={k}>
            <NumberInput value={draft[f.key] || ''} onChange={(val) => setField(f.key, val)} disabled={busy} />
          </Field>
        )
      })}
    </>
  )
}

export default function GameScorecardSheet() {
  const uri = useRecordUri()
  const hint = useLocation().state?.hint
  const rkey = hint?.type === 'scorecard' && hint.rkey ? hint.rkey : null
  const close = useClosePage(uri ? recordPathForUri(uri) : '/')
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const v = tracker?.value || {}
  const roundFields = v.roundFields || []
  const scoring = v.scoring || null
  const versus = v.format !== 'solo'
  const cricket = v.entryMode === 'cricket'
  const resultMode = v.resultMode || (versus ? 'derived' : 'none')
  const scoreScale = (() => {
    if (!scoring?.key || scoring.aggregation === 'count') return 0
    return roundFields.find((x) => x.key === scoring.key)?.scale || 0
  })()

  // Which session this page drives. Seeded from the hint's rkey; a fresh
  // Start creates one and we switch to its rkey so logging carries on.
  const [activeRkey, setActiveRkey] = useState(rkey || null)
  const [opponent, setOpponent] = useState('')
  const [myDraft, setMyDraft] = useState(() => blankDraft(roundFields))
  const [oppDraft, setOppDraft] = useState(() => blankDraft(roundFields))
  const [pickedResult, setPickedResult] = useState(null)
  const [busy, setBusy] = useState(false)

  // Keep awake / focus (state/screenStore.js) belong to the match: the lock
  // is held while either is on, and focus mode is left behind with the page.
  const { keepAwake, focus } = useScreen()
  useWakeLock(keepAwake || focus)
  useEffect(() => () => exitFocus(), [])

  // A match resumed through a fresh hint on the same address starts over
  // from that hint; a page mounts fresh otherwise.
  useEffect(() => {
    setActiveRkey(rkey || null)
    setOpponent('')
    setMyDraft(blankDraft(roundFields))
    setOppDraft(blankDraft(roundFields))
    setPickedResult(null)
    setBusy(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [uri, rkey])

  const session = activeRkey && tracker ? (entriesByTracker[tracker.uri] || []).find((e) => e.rkey === activeRkey) : null
  const started = !!session
  const finished = !!session?.value?.endedAt || !!session?.value?.result
  const rounds = session?.value?.rounds || []

  const myTotal = scoring?.key && started ? gameSessionTotal(session, scoring, { side: 'mine', scale: scoreScale }) : null
  const oppTotal =
    scoring?.key && started && versus ? gameSessionTotal(session, scoring, { side: 'opp', scale: scoreScale }) : null
  const derived = started
    ? cricket
      ? deriveCricketResult(session)
      : versus && scoring?.key
        ? deriveGameResult(session, scoring, { scale: scoreScale })
        : null
    : null

  const fmt = (n) => (n == null ? '' : formatNum(n))
  const setMy = (k, val) => setMyDraft((d) => ({ ...d, [k]: val }))
  const setOpp = (k, val) => setOppDraft((d) => ({ ...d, [k]: val }))

  const commitCricketTurn = async (thrower, fieldValues) => {
    if (!session || busy || !fieldValues.length) return { ok: false }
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
    const mine = draftToFields(roundFields, myDraft)
    const opp = versus ? draftToFields(roundFields, oppDraft) : []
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
        close()
      }
    } finally {
      setBusy(false)
    }
  }

  const abandon = async () => {
    if (!session) {
      close()
      return
    }
    const doomed = session
    setBusy(true)
    try {
      await deleteGameSession(tracker, doomed)
      pushToast('Match discarded', 'info', 6000, {
        label: 'Undo',
        onAction: () => restoreEntry(tracker, doomed),
      })
      close()
    } finally {
      setBusy(false)
    }
  }

  /* ---- the foot ------------------------------------------------------------ */

  let foot = null
  if (tracker && !started) {
    foot = (
      <>
        <span />
        <Btn onClick={start} disabled={busy}>
          Start the match
        </Btn>
      </>
    )
  } else if (tracker && started && !finished) {
    foot = (
      <>
        <Btn variant="text" size="s" className="mt-neg" onClick={abandon} disabled={busy}>
          Discard the match
        </Btn>
        <Btn
          onClick={() => end(resultMode === 'manual' ? pickedResult : undefined)}
          disabled={busy || (resultMode === 'manual' && !pickedResult)}
        >
          {resultMode === 'manual'
            ? pickedResult
              ? `End — ${RESULT_WORD[pickedResult]}`
              : 'Pick a result'
            : resultMode === 'derived' && derived
              ? `End — ${RESULT_WORD[derived] || derived}`
              : 'End the match'}
        </Btn>
      </>
    )
  } else if (tracker && finished) {
    foot = (
      <>
        <span />
        <Btn onClick={close} disabled={busy}>
          Close the scorecard
        </Btn>
      </>
    )
  }

  return (
    <PageFrame
      title={v.name || 'Match'}
      back="Solo"
      onClose={close}
      right={tracker ? <SheetScreenControls /> : null}
      foot={foot}
      tabs={false}
    >
      {!tracker ? (
        <Empty
          title="No scorecard here"
          copy="This page scores a match on one of your own game tracks, and this address isn’t one of them."
          action={<Btn onClick={close}>Back</Btn>}
        />
      ) : (
        <>
          {!started ? (
            <Section label="Before the throw">
              {versus ? (
                <Field k="Opponent">
                  <TextInput
                    value={opponent}
                    onChange={setOpponent}
                    placeholder="Who are you playing?"
                    maxLength={100}
                    disabled={busy}
                  />
                </Field>
              ) : null}
              <p className="mt-sb-lede">
                {roundFields.length === 0
                  ? 'This scorecard has no round columns yet. Name them in Settings before you play.'
                  : 'Start the match, then log each round as you go. You can end it at any point.'}
              </p>
            </Section>
          ) : null}

          {started && cricket ? (
            <>
              <CricketGrid session={session} busy={busy} onCommitTurn={commitCricketTurn} />
              {!finished && rounds.length > 0 ? (
                <div className="mt-sb-more">
                  <Btn variant="text" size="s" onClick={undoLastTurn} disabled={busy}>
                    Undo the last turn
                  </Btn>
                </div>
              ) : null}
              {finished && session.value?.result ? (
                <p className="mt-sb-lede">This match is over — you {RESULT_WORD[session.value.result] || session.value.result}.</p>
              ) : null}
            </>
          ) : null}

          {started && !cricket ? (
            <>
              {scoring?.key ? (
                <Section label="Players">
                  <Group>
                    <Row k="You" v={fmt(myTotal) || '0'} t={`${rounds.length} ${rounds.length === 1 ? 'round' : 'rounds'}`} />
                    {versus ? <Row k={session.value?.opponent || 'Opponent'} v={fmt(oppTotal) || '0'} /> : null}
                  </Group>
                </Section>
              ) : null}

              {rounds.length > 0 ? (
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
                        <Row
                          // eslint-disable-next-line react/no-array-index-key
                          key={i}
                          k={`Round ${i + 1}`}
                          v={`${fmt(mineVal) || '—'}${versus ? ` — ${fmt(oppVal) || '—'}` : ''}`}
                          t={
                            finished ? undefined : (
                              <Btn
                                variant="text"
                                size="s"
                                onClick={() => removeRound(i)}
                                disabled={busy}
                                ariaLabel={`Remove round ${i + 1}`}
                              >
                                Remove
                              </Btn>
                            )
                          }
                        />
                      )
                    })}
                  </Group>
                </Section>
              ) : null}

              {!finished ? (
                <Section label="Add a round">
                  {roundFields.length === 0 ? (
                    <Empty
                      title="No round columns yet"
                      copy="Name them in this track's settings and rounds can go here."
                    />
                  ) : (
                    <>
                      {versus ? <div className="mt-caps--s mt-sb-side">You</div> : null}
                      <RoundFields fields={roundFields} draft={myDraft} setField={setMy} busy={busy} side="You" />
                      {versus ? (
                        <>
                          <div className="mt-caps--s mt-sb-side">{session.value?.opponent || 'Opponent'}</div>
                          <RoundFields
                            fields={roundFields}
                            draft={oppDraft}
                            setField={setOpp}
                            busy={busy}
                            side={session.value?.opponent || 'Opponent'}
                          />
                        </>
                      ) : null}
                      <div className="mt-sb-more">
                        <Btn variant="line" onClick={addRound} disabled={busy}>
                          Add the round
                        </Btn>
                      </div>
                    </>
                  )}
                </Section>
              ) : null}

              {!finished && resultMode === 'manual' ? (
                <Section label="Result" note="how this one ended">
                  <Words value={pickedResult || ''} onChange={setPickedResult} options={RESULTS} ariaLabel="Result" />
                </Section>
              ) : null}

              {finished && session.value?.result ? (
                <p className="mt-sb-lede">This match is over — you {RESULT_WORD[session.value.result] || session.value.result}.</p>
              ) : null}
            </>
          ) : null}
        </>
      )}
    </PageFrame>
  )
}
