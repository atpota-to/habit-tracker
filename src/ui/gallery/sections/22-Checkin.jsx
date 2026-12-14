// The check-in: progress, the hero on Home, the card and every input, the
// undo strip. D1, D1b, DD1, D2, D2b, D2c, DD2, and the undrawn cards (spec
// 10.3) built from the same anatomy.
import { useEffect, useState } from 'react'
import Progress from '../../Progress.jsx'
import CheckinHero, { CheckinCatchUp } from '../../CheckinHero.jsx'
import CheckinCard from '../../CheckinCard.jsx'
import RatingInput from '../../RatingInput.jsx'
import AmountInput from '../../AmountInput.jsx'
import RepeatForm from '../../RepeatForm.jsx'
import YesNoInput from '../../YesNoInput.jsx'
import CountInput from '../../CountInput.jsx'
import NoteInput from '../../NoteInput.jsx'
import ClockFace from '../../ClockFace.jsx'
import UndoStrip from '../../UndoStrip.jsx'
import CheckinQueue from '../../CheckinQueue.jsx'
import CheckinPanel from '../../CheckinPanel.jsx'
import FocusBar from '../../shell/FocusBar.jsx'
import MiniLine from '../../charts/MiniLine.jsx'
import { EVENING, Icon, MOOD, MORNING, RATING } from '../alexWeek.jsx'
import s from './22-Checkin.module.css'

export const title = 'Check-in'

const noop = (e) => e?.preventDefault?.()
const LEAVE = { label: 'Leave', ariaLabel: 'Leave the check-in. Answers so far are saved', kbd: 'Esc', onClick: noop }
const RUN_PICKS = [
  { value: 5, label: '5 km' },
  { value: 5.9, label: '5.9 km', sub: 'reaches 20' },
  { value: 10, label: '10 km' },
]

function Group({ title, note, children }) {
  return (
    <div className={s.group}>
      <h3 className={s.groupTitle}>{title}</h3>
      {note && <p className={s.note}>{note}</p>}
      {children}
    </div>
  )
}

function Spec({ caption, children }) {
  return (
    <div className={s.spec}>
      <span className={s.caption}>{caption}</span>
      {children}
    </div>
  )
}

/** A phone's check-in page: the focus bar, an optional undo strip, the card. */
function Phone({ current, color, undo, hint, children }) {
  return (
    <div className={s.phone} data-surface="dark">
      <FocusBar exit={LEAVE} progress={{ total: 6, current, color }} step={`${current} of 6`} />
      {undo}
      <div className={s.cardArea}>{children}</div>
      {hint && <p className={s.phoneHint}>{hint}</p>}
    </div>
  )
}

function MoodCard() {
  const [mood, setMood] = useState(null)
  return (
    <Phone current={3} color="plum">
      <CheckinCard
        headingLevel={4}
        color="plum"
        icon={<Icon.mood />}
        name="Mood"
        offProfile
        question="How was today, overall?"
        position="Question 3 of 6"
        hint="Tap an answer to log it and move on."
        peekColor="brick"
        context={
          <MiniLine
            values={MOOD}
            pending
            tone="solid"
            labels={['M', 'T', 'W', 'T', 'F', 'S', 'Today']}
            label="Your last six days: 3, 4, 2, 3, 4, 4. Yesterday was Good."
          />
        }
        onBack={noop}
        onNote={noop}
        onLater={noop}
      >
        {({ questionId, hintId }) => (
          <RatingInput options={RATING} value={mood} onChange={setMood} labelledBy={questionId} describedBy={hintId} />
        )}
      </CheckinCard>
    </Phone>
  )
}

function RunCard() {
  const [km, setKm] = useState(5.9)
  return (
    <Phone
      current={4}
      color="brick"
      undo={<UndoStrip text="Mood: Good" onUndo={noop} onNote={noop} />}
      hint="Drag the number, or tap it to type"
    >
      <CheckinCard
        headingLevel={4}
        color="brick"
        icon={<Icon.run />}
        name="Run"
        meta="This week: 14.1 of 20 km"
        question="How far did you run?"
        peekColor="kraft"
        onBack={noop}
        no={{ label: 'No run today', onClick: noop }}
        onLater={noop}
      >
        <AmountInput value={km} onChange={setKm} step={0.1} unit="km" label="Distance in km" picks={RUN_PICKS} onLog={noop} />
      </CheckinCard>
    </Phone>
  )
}

function StrengthCard() {
  return (
    <Phone current={5} color="kraft" undo={<UndoStrip text="Run: 5.9 km" onUndo={noop} onNote={noop} />} hint="Each lift is saved as its own row">
      <CheckinCard
        headingLevel={4}
        color="kraft"
        icon={<Icon.strength />}
        name="Strength"
        meta="2 of 3 this week"
        question="Did you train today?"
        peekColor="mustard"
        onBack={noop}
        no={{ label: 'No training today', onClick: noop }}
        onLater={noop}
      >
        <RepeatForm
          headingLevel={5}
          title="Same as Thursday?"
          rows={[
            { name: 'Squat', detail: '5 × 5 · 80 kg' },
            { name: 'Bench', detail: '5 × 5 · 55 kg' },
          ]}
          onRepeat={noop}
          onEdit={noop}
        />
      </CheckinCard>
    </Phone>
  )
}

function StretchCard() {
  const [v, setV] = useState(null)
  return (
    <Phone current={2} color="moss" undo={<UndoStrip text="Water: 8 of 8" onUndo={noop} onNote={noop} />}>
      <CheckinCard
        headingLevel={4}
        color="moss"
        icon={<Icon.stretch />}
        name="Stretch"
        meta="5-day streak"
        question="Did you stretch today?"
        hint="Tap to log it."
        peekColor="plum"
        onBack={noop}
        onNote={noop}
        onLater={noop}
      >
        {({ questionId }) => <YesNoInput value={v} onYes={() => setV('yes')} onNo={() => setV('no')} labelledBy={questionId} />}
      </CheckinCard>
    </Phone>
  )
}

function WaterCard() {
  const [n, setN] = useState(5)
  return (
    <Phone current={1} color="slate">
      <CheckinCard
        headingLevel={4}
        color="slate"
        icon={<Icon.water />}
        name="Water"
        meta="Goal 8 a day"
        question="How many glasses today?"
        peekColor="moss"
        onBack={noop}
        backDisabled
        onNote={noop}
        onLater={noop}
      >
        <CountInput
          value={n}
          onChange={setN}
          max={20}
          unit="glasses"
          target="of 8"
          label="Glasses of water today"
          picks={[
            { value: 6, label: '6' },
            { value: 8, label: '8', sub: 'reaches 8' },
            { value: 10, label: '10' },
          ]}
          onLog={noop}
        />
      </CheckinCard>
    </Phone>
  )
}

function GardenCard() {
  const [text, setText] = useState('Garlic up in bed three. Watered the beans.')
  return (
    <Phone current={6} color="mustard" undo={<UndoStrip text="Strength: same as Thursday" onUndo={noop} />}>
      <CheckinCard
        headingLevel={4}
        color="mustard"
        icon={<Icon.garden />}
        name="Garden log"
        meta="Last note Thursday"
        question="Anything in the garden today?"
        onBack={noop}
        no={{ label: 'Nothing today', onClick: noop }}
        onLater={noop}
      >
        {({ questionId }) => (
          <NoteInput value={text} onChange={setText} onLog={noop} logLabel="Log the note" labelledBy={questionId} placeholder="What happened in the garden?" rows={5} />
        )}
      </CheckinCard>
    </Phone>
  )
}

function ReadingCard() {
  const [running, setRunning] = useState(true)
  const [cat, setCat] = useState('fiction')
  const [t, setT] = useState(42)
  useEffect(() => {
    if (!running) return undefined
    const id = setInterval(() => setT((x) => x + 1), 1000)
    return () => clearInterval(id)
  }, [running])
  return (
    <Phone current={6} color="mustard">
      <CheckinCard
        headingLevel={4}
        color="mustard"
        icon={<Icon.reading />}
        name="Reading"
        meta="1h 06m today"
        question="Reading now?"
        hint="Start the clock and keep using the app."
        onBack={noop}
        onLater={noop}
      >
        <ClockFace
          running={running}
          elapsed={running ? t : 3960}
          line={running ? 'Since 21:02' : '1h 06m today'}
          timerLabel="Reading"
          categories={[
            { value: 'fiction', label: 'Fiction' },
            { value: 'non-fiction', label: 'Non-fiction' },
            { value: 'articles', label: 'Articles' },
          ]}
          category={cat}
          onCategory={setCat}
          onStart={() => {
            setT(0)
            setRunning(true)
          }}
          onStop={() => setRunning(false)}
        />
      </CheckinCard>
    </Phone>
  )
}

function DeskCheckin() {
  const [mood, setMood] = useState(null)
  return (
    <div className={s.desk} data-surface="dark">
      <div className={s.deskBar}>
        <FocusBar layout="desktop" exit={LEAVE} progress={{ total: 6, current: 3, color: 'plum' }} step="3 of 6" context="Evening check-in" />
      </div>
      <UndoStrip layout="desktop" text="Stretch: done" onUndo={noop} />
      <div className={s.deskRow}>
        <CheckinQueue
          className={s.deskSide}
          headingLevel={4}
          title="Tonight"
          items={[
            { id: 'water', name: 'Water', color: 'slate', state: 'done', reading: '8 of 8', onSelect: noop },
            { id: 'stretch', name: 'Stretch', color: 'moss', state: 'done', reading: 'Done', onSelect: noop },
            { id: 'mood', name: 'Mood', color: 'plum', state: 'current' },
            { id: 'run', name: 'Run', color: 'brick' },
            { id: 'strength', name: 'Strength', color: 'kraft' },
            { id: 'garden', name: 'Garden log', color: 'mustard' },
          ]}
        />
        <CheckinCard
          headingLevel={4}
          className={s.deskCard}
          layout="desktop"
          keys
          color="plum"
          icon={<Icon.mood />}
          name="Mood"
          offProfile
          question="How was today, overall?"
          position="Question 3 of 6"
          hint="Pick one to log it and move on."
          onBack={noop}
          onNote={noop}
          onLater={noop}
        >
          {({ questionId, hintId }) => (
            <RatingInput layout="desktop" options={RATING} value={mood} onChange={setMood} labelledBy={questionId} describedBy={hintId} />
          )}
        </CheckinCard>
        <aside className={s.deskSide} aria-label="About Mood" data-label="plum">
          <CheckinPanel headingLevel={4} title="Mood, this week" note="Average 3.3. Yesterday: Good.">
            <MiniLine
              values={MOOD}
              pending
              tone="dark"
              labels={['M', 'T', 'W', 'T', 'F', 'S', 'Today']}
              label="Monday 3, Tuesday 4, Wednesday 2, Thursday 3, Friday 4, Saturday 4. Today not yet."
            />
          </CheckinPanel>
          <CheckinPanel headingLevel={4} title="Your note yesterday" text="Long day, good dinner with Sam." />
        </aside>
      </div>
      <p className={s.deskKeys} data-kbd="">
        Keys: 1 to 5 answers, ← goes back, N adds a note, L saves it for later, Esc leaves. You can turn keys off in Settings.
      </p>
    </div>
  )
}

function OnPage() {
  const [km, setKm] = useState(5.9)
  const [mood, setMood] = useState(4)
  const [yn, setYn] = useState('yes')
  const [n, setN] = useState(3)
  const [note, setNote] = useState('')
  const [run, setRun] = useState(false)
  return (
    <div className={s.grid}>
      <Spec caption="AmountInput on a page (D4b): Log lives in the sheet's foot">
        <div className={s.light} data-label="brick">
          <h4 className={s.lightTitle}>Log a run</h4>
          <AmountInput value={km} onChange={setKm} step={0.1} unit="km" label="Distance in km" picks={RUN_PICKS} surface="page" showLog={false} />
          <span className={s.out}>Value: {km} km</span>
        </div>
      </Spec>
      <Spec caption="RatingInput on a page">
        <div className={s.light} data-label="plum">
          <h4 className={s.lightTitle} id="g-mood-q">
            Mood today
          </h4>
          <RatingInput options={RATING} value={mood} onChange={setMood} labelledBy="g-mood-q" surface="page" />
        </div>
      </Spec>
      <Spec caption="YesNoInput on a page">
        <div className={s.light} data-label="moss">
          <h4 className={s.lightTitle} id="g-yn-q">
            Stretch today
          </h4>
          <YesNoInput value={yn} onYes={() => setYn('yes')} onNo={() => setYn('no')} labelledBy="g-yn-q" surface="page" />
        </div>
      </Spec>
      <Spec caption="CountInput on a page">
        <div className={s.light} data-label="slate">
          <h4 className={s.lightTitle}>Coffee</h4>
          <CountInput value={n} onChange={setN} unit="cups" label="Cups of coffee today" surface="page" onLog={noop} />
        </div>
      </Spec>
      <Spec caption="NoteInput on a page">
        <div className={s.light} data-label="mustard">
          <NoteInput value={note} onChange={setNote} onLog={noop} label="Note" placeholder="How did it go?" surface="page" rows={3} maxLength={120} />
        </div>
      </Spec>
      <Spec caption="ClockFace on a page">
        <div className={s.light} data-label="mustard">
          <ClockFace running={run} elapsed={run ? 3972 : 0} line={run ? 'Since 19:24' : 'Nothing yet today'} timerLabel="Reading" surface="page" onStart={() => setRun(true)} onStop={() => setRun(false)} />
        </div>
      </Spec>
    </div>
  )
}

/** One long figure on a run card: the figure steps down to fit its slot. */
function LongFigureCard({ start, step, decimals, unit, label, n }) {
  const [v, setV] = useState(start)
  return (
    <Phone current={4} color="brick">
      <CheckinCard
        headingLevel={4}
        color="brick"
        icon={<Icon.run />}
        name={n}
        question="How far did you go?"
        peekColor="kraft"
        onBack={noop}
        onLater={noop}
      >
        <AmountInput value={v} onChange={setV} step={step} decimals={decimals} unit={unit} label={label} onLog={noop} />
      </CheckinCard>
    </Phone>
  )
}

/** The same long figures on a page. */
function LongFigureOnPage({ start, step, decimals, unit, label, title: heading }) {
  const [v, setV] = useState(start)
  return (
    <div className={s.light} data-label="brick">
      <h4 className={s.lightTitle}>{heading}</h4>
      <AmountInput value={v} onChange={setV} step={step} decimals={decimals} unit={unit} label={label} surface="page" showLog={false} />
    </div>
  )
}

const LONG_FIGURES = [
  { caption: '157.4 lb on a card', start: 157.4, step: 0.1, unit: 'lb', label: 'Weight in lb', n: 'Weight', title: 'Log your weight' },
  { caption: '10.00 km: a measured km keeps 2 places', start: 10, step: 0.1, decimals: 2, unit: 'km', label: 'Distance in km', n: 'Run', title: 'Log a run' },
  { caption: '100.00 km', start: 100, step: 0.1, decimals: 2, unit: 'km', label: 'Distance in km', n: 'Ride', title: 'Log a ride' },
]

export function Section() {
  return (
    <>
      <Group title="Progress" note="One segment per card: done in white, the current one in the label's bright colour. A light flow uses ink.">
        <div className={s.grid}>
          <Spec caption="Phone, on the check-in">
            <div className={s.dark} data-surface="dark">
              <Progress total={6} current={3} color="plum" showCount />
              <Progress total={6} current={4} color="brick" showCount />
              <Progress total={6} current={5} color="kraft" states={['done', 'done', 'todo', 'done']} showCount />
            </div>
          </Spec>
          <Spec caption="Desktop, on the check-in">
            <div className={s.dark} data-surface="dark">
              <Progress total={6} current={3} color="plum" layout="desktop" showCount />
              <Progress total={2} current={1} color="moss" layout="desktop" showCount />
            </div>
          </Spec>
          <Spec caption="A light flow (D8)">
            <div className={s.light}>
              <Progress total={4} current={2} surface="light" ariaLabel="New tracker" valueText="Step 2 of 4" showCount />
            </div>
          </Spec>
        </div>
      </Group>

      <Group title="CheckinHero" note="The one dark thing on Home. Every state the schedules need; the queue is in the order it will ask.">
        <div className={s.phones}>
          <Spec caption="Due (D1)">
            <div className={s.home}>
              <CheckinHero
                headingLevel={4}
                name="Evening check-in"
                remaining={6}
                line="About 2 minutes"
                streak="23-day streak"
                streakHref="#summary"
                queue={EVENING}
                startHref="#checkin"
                onStart={noop}
                onStreak={noop}
              />
            </div>
          </Spec>
          <Spec caption="Next morning (D1b): last night's card, then the morning">
            <div className={s.home}>
              <CheckinCatchUp headingLevel={4} color="mustard" text="Garden log is open until noon, and will be dated Sunday." onAnswer={noop} onLetGo={noop} />
              <CheckinHero headingLevel={4} name="Morning check-in" remaining={2} line="Under a minute" streak="24-day streak" queue={MORNING} onStart={noop} />
            </div>
          </Spec>
          <Spec caption="Nothing due: the next time">
            <div className={s.home}>
              <CheckinHero
                headingLevel={4}
                name="Evening check-in"
                state="upcoming"
                nextTime="20:30"
                line="6 trackers, about 2 minutes. You can start it early."
                streak="23-day streak"
                queue={EVENING}
                onStart={noop}
              />
            </div>
          </Spec>
          <Spec caption="A random moment has passed">
            <div className={s.home}>
              <CheckinHero
                headingLevel={4}
                name="Mood check-in"
                state="waiting"
                remaining={1}
                line="A moment came at 14:12. One answer, a few seconds."
                streak="9-day streak"
                queue={[{ id: 'mood', name: 'Mood', color: 'plum' }]}
                onStart={noop}
              />
            </div>
          </Spec>
          <Spec caption="A random or count check-in, part done">
            <div className={s.home}>
              <CheckinHero
                headingLevel={4}
                name="Mood check-in"
                state="partial"
                done={2}
                total={3}
                line="The next moment comes between 15:00 and 20:00, or answer now."
                streak="9-day streak"
                queue={[{ id: 'mood', name: 'Mood', color: 'plum' }]}
                onStart={noop}
              />
            </div>
          </Spec>
          <Spec caption="Catch-up as the hero">
            <div className={s.home}>
              <CheckinHero
                headingLevel={4}
                name="Evening check-in"
                state="catchup"
                remaining={1}
                line="Open until noon, and dated Sunday."
                streak="23-day streak"
                queue={[{ id: 'garden', name: 'Garden log', color: 'mustard' }]}
                onStart={noop}
              />
            </div>
          </Spec>
        </div>
        <Spec caption="Wide (DD1), with the Space hint">
          <div className={s.canvas}>
            <CheckinHero
              headingLevel={4}
              layout="desktop"
              name="Evening check-in"
              remaining={6}
              line="About 2 minutes. It asks at 20:30, or start now."
              streak="23-day streak"
              streakHref="#summary"
              onStreak={noop}
              queue={EVENING}
              startKey="Space"
              onStart={noop}
            />
            <CheckinHero
              headingLevel={4}
              layout="desktop"
              name="Mood check-in"
              state="partial"
              done={2}
              total={3}
              line="The next moment comes between 15:00 and 20:00, or answer now."
              streak="9-day streak"
              queue={[{ id: 'mood', name: 'Mood', color: 'plum' }]}
              startKey="Space"
              onStart={noop}
            />
            <CheckinHero
              headingLevel={4}
              layout="desktop"
              name="Mood check-in"
              state="waiting"
              remaining={1}
              line="A moment came at 14:28. Under a minute."
              streak="9-day streak"
              queue={[{ id: 'mood', name: 'Mood', color: 'plum' }]}
              startKey="Space"
              onStart={noop}
            />
            <CheckinHero
              headingLevel={4}
              layout="desktop"
              name="Evening check-in"
              state="upcoming"
              nextTime="20:30"
              line="6 trackers, about 2 minutes. You can start it early."
              streak="23-day streak"
              queue={EVENING}
              startKey="Space"
              onStart={noop}
            />
            <CheckinHero
              headingLevel={4}
              layout="desktop"
              name="Evening check-in"
              state="catchup"
              remaining={1}
              line="Open until noon, and dated Sunday."
              streak="23-day streak"
              queue={[{ id: 'garden', name: 'Garden log', color: 'mustard' }]}
              startKey="Space"
              onStart={noop}
            />
          </div>
        </Spec>
      </Group>

      <Group
        title="CheckinCard, phone"
        note="The card fills the page under the focus bar; the next card peeks behind. Rating (D2), amount (D2b), workout (D2c), and the undrawn yes/no, count, note and clock cards."
      >
        <div className={s.phones}>
          <Spec caption="Rating, with the week for context">
            <MoodCard />
          </Spec>
          <Spec caption="Amount, after the undo strip">
            <RunCard />
          </Spec>
          <Spec caption="Workout: the same as last time">
            <StrengthCard />
          </Spec>
          <Spec caption="Yes or no">
            <StretchCard />
          </Spec>
          <Spec caption="A count (the first card: Back is off)">
            <WaterCard />
          </Spec>
          <Spec caption="A note">
            <GardenCard />
          </Spec>
          <Spec caption="A clock, running">
            <ReadingCard />
          </Spec>
        </div>
      </Group>

      <Group title="CheckinCard, desktop (DD2)" note="Wider type, key hints on the foot, the undo strip as a pill.">
        <DeskCheckin />
      </Group>

      <Group title="Long figures" note="A figure that would run under a nudge steps down to fit its slot, on a card and on a page; a short one keeps the full size.">
        <div className={s.phones}>
          {LONG_FIGURES.map((f) => (
            <Spec key={f.caption} caption={f.caption}>
              <LongFigureCard {...f} />
            </Spec>
          ))}
        </div>
        <div className={s.grid}>
          {LONG_FIGURES.map((f) => (
            <Spec key={f.caption} caption={`${f.caption.split(':')[0]}, on a page`}>
              <LongFigureOnPage {...f} />
            </Spec>
          ))}
        </div>
      </Group>

      <Group title="The inputs on a page" note="The same inputs outside a card: a log sheet, a tracker's page.">
        <OnPage />
      </Group>

      <Group title="UndoStrip" note="Stays until the next answer. The words are a status region; the buttons are not read with them.">
        <div className={s.grid}>
          <Spec caption="Phone">
            <div className={s.dark} data-surface="dark">
              <UndoStrip text="Mood: Good" onUndo={noop} onNote={noop} />
              <UndoStrip text="Garden log: saved for later" onUndo={noop} />
            </div>
          </Spec>
          <Spec caption="Desktop">
            <div className={s.dark} data-surface="dark">
              <div>
                <UndoStrip layout="desktop" text="Stretch: done" onUndo={noop} />
              </div>
              <div>
                <UndoStrip layout="desktop" text="Run: 5.9 km" onUndo={noop} onNote={noop} />
              </div>
            </div>
          </Spec>
        </div>
      </Group>
    </>
  )
}
