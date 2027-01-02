// The shell: the mark, the phone's tab bar, the desktop sidebar and the focus
// bar for flows. D1, DD1, DD3, DD5, D2, DD2, D8, DD4.
import { useState } from 'react'
import TabBar from '../../shell/TabBar.jsx'
import Sidebar from '../../shell/Sidebar.jsx'
import FocusBar from '../../shell/FocusBar.jsx'
import BrandMark from '../../BrandMark.jsx'
import StepList from '../../StepList.jsx'
import PageColumns, { MainColumn, PageBody, Rail } from '../../PageColumns.jsx'
import Card from '../../Card.jsx'
import PageHeader from '../../PageHeader.jsx'
import { SkeletonText } from '../../Skeleton.jsx'
import ScrollFoot from '../../ScrollFoot.jsx'
import Button from '../../Button.jsx'
import { useScrollEdges } from '../../scrollEdges.js'
import { splashHtml } from '../../splash.js'
import s from './24-Shell.module.css'

export const title = 'Shell'

const ITEMS = [
  { id: 'home', label: 'Home', href: '#home' },
  { id: 'trackers', label: 'Trackers', href: '#trackers' },
  { id: 'friends', label: 'Friends', href: '#friends' },
  { id: 'you', label: 'You', href: '#you' },
]
const ACCOUNT = { name: 'Alex Rivera', handle: '@alexrivera.bsky.social', href: '#you' }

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

const PLUS = { label: 'Log or start something', onClick: () => {} }

function Tabs({ start, items = ITEMS, label, action }) {
  const [current, setCurrent] = useState(start)
  return (
    <div className={s.phoneFoot}>
      <div className={s.phoneBody}>The page scrolls above the bar.</div>
      <TabBar
        items={items}
        current={current}
        label={label}
        action={action}
        onNavigate={(id, e) => {
          e.preventDefault()
          setCurrent(id)
        }}
      />
    </div>
  )
}

function Desk({ start, checkin, sync, title, text, navLabel }) {
  const [current, setCurrent] = useState(start)
  return (
    <div className={s.desk}>
      <Sidebar
        className={s.sideFrame}
        navLabel={navLabel}
        stage="Beta"
        items={ITEMS}
        current={current}
        onNavigate={(id, e) => {
          e.preventDefault()
          setCurrent(id)
        }}
        search={{ label: 'Search', onClick: noop, kbd: ['⌘', 'K'], keys: 'Meta+K' }}
        newTracker={{ label: 'New tracker', href: '#new', kbd: 'N', onClick: (e) => e.preventDefault() }}
        checkin={checkin}
        support={{ label: 'Support the app', onClick: noop, dialog: true }}
        account={ACCOUNT}
        sync={sync}
      />
      <div className={s.deskMain}>
        <h4 className={s.deskTitle}>{title}</h4>
        <p className={s.deskText}>{text}</p>
      </div>
    </div>
  )
}

const noop = (e) => e?.preventDefault?.()

const KINDS = ['Yes or no', 'A count', 'An amount', 'A rating', 'Time spent', 'Notes', 'A form', 'A workout', 'A project', 'A game', 'Books', 'Films', 'Coffee']

// A phone screen in a frame that scrolls itself: the flow's foot sticks to
// its bottom, fades while the list runs on under it, and the arrow rises.
function FootDemo({ hint }) {
  return (
    <div className={s.scrollFrame} tabIndex={0} role="group" aria-label={hint ? 'A flow with the arrow' : 'A flow'}>
      <ul role="list" className={s.kinds}>
        {KINDS.map((k) => (
          <li key={k} className={s.kind}>
            {k}
          </li>
        ))}
      </ul>
      <ScrollFoot className={s.demoFoot} hint={hint}>
        <Button full onClick={noop}>
          Next
        </Button>
      </ScrollFoot>
    </div>
  )
}

function EdgesDemo({ axis }) {
  const edges = useScrollEdges(axis)
  if (axis === 'x') {
    return (
      <ul ref={edges} role="list" className={s.edgeRow} aria-label="Cards that scroll sideways">
        {KINDS.map((k) => (
          <li key={k} className={s.edgeCard}>
            {k}
          </li>
        ))}
      </ul>
    )
  }
  return (
    // The frame is outside the box: a mask cuts what is drawn outside it.
    <div className={s.edgeFrame}>
      <div ref={edges} className={s.edgeBox} tabIndex={0} role="group" aria-label="A panel that scrolls">
        {KINDS.map((k) => (
          <p key={k} className={s.edgeLine}>
            {k}
          </p>
        ))}
      </div>
    </div>
  )
}

// The splash in a frame of the gallery's own: in the app it is one node that
// fills the screen (app/splash.js); here each is its own, by its own ids.
// Play again remounts the node, which starts its motion over.
function SplashDemo({ id, words = '' }) {
  const [run, setRun] = useState(0)
  return (
    <div className={s.splashDemo}>
      <div key={run} className={s.splashFrame} dangerouslySetInnerHTML={{ __html: splashHtml({ name: 'Ethogram', words, id, wordsId: `${id}-words` }) }} />
      <Button variant="secondary" size="sm" onClick={() => setRun((n) => n + 1)}>
        Play again
      </Button>
    </div>
  )
}

export function Section() {
  return (
    <>
      <Group title="BrandMark" note="The app's mark (D-42): the tilted sheet on its two sheets of paper, on the ink tile. A picture, the same in both themes; in dark the tile takes the ring every solid does. Never alone: the app's name sits beside it.">
        <div className={s.marks}>
          <Spec caption="34px: the sidebar, the sign-in, the landing">
            <BrandMark />
          </Spec>
          <Spec caption="30px: first run's top row">
            <BrandMark size={30} />
          </Spec>
          <Spec caption="96px">
            <BrandMark size={96} />
          </Spec>
        </div>
      </Group>

      <Group title="Splash" note="The plain loading screen (spec §10.5): the mark drawn so its parts can move, the app's name, and a line for the update's words. The sheets fan out from the foot, the E's days are ticked in reading order, then a wave runs through them for as long as the wait lasts. Nothing moves under reduced motion. Decorative: the page under it says what is happening.">
        <div className={s.marks}>
          <Spec caption="Loading">
            <SplashDemo id="gallery-splash" />
          </Spec>
          <Spec caption="A new build installing">
            <SplashDemo id="gallery-splash-updating" words="Updating the app" />
          </Spec>
        </div>
      </Group>

      <Group title="TabBar" note="Phone only: four destinations, the current one on a pill with aria-current. A count rides on the icon and in the link's name. Between the second and the third, the plus, which opens a sheet and is never a place (D-76); quiet while the app loads.">
        <div className={s.phones}>
          <Spec caption="Home (D1)">
            <Tabs start="home" label="Main, Home example" action={PLUS} />
          </Spec>
          <Spec caption="Trackers, with 3 new on Friends">
            <Tabs start="trackers" label="Main, badge example" items={ITEMS.map((it) => (it.id === 'friends' ? { ...it, badge: 3 } : it))} action={PLUS} />
          </Spec>
          <Spec caption="While the app loads">
            <Tabs start="you" label="Main, loading example" action={{ label: PLUS.label }} />
          </Spec>
          <Spec caption="With no action">
            <Tabs start="friends" label="Main, four places example" />
          </Spec>
        </div>
      </Group>

      <Group title="Sidebar" note="Desktop only: 232px, sticky inside. On pages other than Home it carries the next check-in as its one dark thing; the sync status sits under the account.">
        <Spec caption="Home (DD1): no check-in button, the hero is on the page">
          <Desk start="home" navLabel="Main, Home example" title="Good evening" text="Sunday 18 October" />
        </Spec>
        <Spec caption="Trackers (DD3): the next check-in, offline with changes waiting">
          <Desk
            start="trackers"
            navLabel="Main, Trackers example"
            title="Trackers"
            text="The board and the list live here."
            checkin={{ name: 'Evening check-in', text: '6 to go', startLabel: 'Start', href: '#checkin', onClick: noop }}
            sync={
              <span className={s.sync}>
                <span className={s.syncDot} aria-hidden="true" />
                Offline · 3 changes to sync
              </span>
            }
          />
        </Spec>
      </Group>

      <Group title="Page layout" note="Spec 4.2: PageBody pads and centres the main area; PageColumns puts a growing main column beside a 300 to 340px rail, which wraps below it when the window is narrow.">
        <div className={`${s.canvasPage} ${s.layoutPage}`}>
          <PageBody className={s.layoutBody}>
            <PageHeader headingLevel={3} flush title="Good evening" kicker="Sunday 18 October" />
            <PageColumns>
              <MainColumn>
                <Card title="This week" headingLevel={4} pad="lg" action={{ label: 'All trackers', href: '#trackers' }}>
                  <SkeletonText lines={3} />
                </Card>
              </MainColumn>
              <Rail label="Friends and challenges">
                <Card title="Friends today" headingLevel={4} pad="list" action={{ label: 'See all', href: '#friends' }}>
                  <SkeletonText lines={2} />
                </Card>
                <Card tone="tint" color="brick" title="Autumn kilometres" headingLevel={4}>
                  <SkeletonText lines={1} />
                </Card>
              </Rail>
            </PageColumns>
          </PageBody>
        </div>
      </Group>

      <Group
        title="Scroll edges"
        note="Content never stops at a hard cut. A bar the page runs on under (ScrollFoot) fades from its top edge in its own background; with hint, an arrow rises above it while a lot is hidden and the page hasn't moved, bobs twice, and goes at the first scroll. A box that scrolls itself (useScrollEdges) fades at whichever edge hides more. Neither shows while keyboard focus is on the page."
      >
        <div className={s.phones}>
          <Spec caption="A flow's foot with the arrow (New tracker, first run)">
            <FootDemo hint />
          </Spec>
          <Spec caption="A sticky Save: the fade alone">
            <FootDemo />
          </Spec>
        </div>
        <div className={s.phones}>
          <Spec caption="A panel that scrolls (a sheet's body, the inspector)">
            <EdgesDemo axis="y" />
          </Spec>
          <Spec caption="A row that scrolls sideways (groups, the ledger, a scorecard)">
            <EdgesDemo axis="x" />
          </Spec>
        </div>
      </Group>

      <Group title="FocusBar" note="Flows have no sidebar or tabs: the way out, progress or the title, and the step count.">
        <div className={s.phones}>
          <Spec caption="Check-in, phone (D2)">
            <div className={`${s.checkinPage} ${s.phoneWide}`} data-surface="dark">
              <FocusBar
                exit={{ label: 'Leave', ariaLabel: 'Leave the check-in. Answers so far are saved', onClick: noop }}
                progress={{ total: 6, current: 3, color: 'plum' }}
                step="3 of 6"
              />
            </div>
          </Spec>
          <Spec caption="New tracker, phone (D8)">
            <div className={`${s.lightPage} ${s.phoneWide}`}>
              <FocusBar
                surface="light"
                exit={{ label: 'Cancel', onClick: noop }}
                progress={{ total: 4, current: 2, ariaLabel: 'New tracker', valueText: 'Step 2 of 4' }}
                step="2 of 4"
              />
            </div>
          </Spec>
        </div>
        <Spec caption="Check-in, desktop (DD2)">
          <div className={s.checkinPage} data-surface="dark">
            <FocusBar
              layout="desktop"
              exit={{ label: 'Leave', ariaLabel: 'Leave the check-in. Answers so far are saved', kbd: 'Esc', onClick: noop }}
              progress={{ total: 6, current: 3, color: 'plum' }}
              step="3 of 6"
              context="Evening check-in"
            />
          </div>
        </Spec>
        <Spec caption="New tracker, desktop (DD4), with the StepList beside the form">
          <div className={s.canvasPage}>
            <FocusBar surface="light" layout="desktop" exit={{ label: 'Cancel', kbd: 'Esc', onClick: noop }} title="New tracker" step="2 of 4" />
            <div className={s.steps}>
              <StepList
                steps={[
                  { id: 'kind', title: 'What kind', value: 'An amount', state: 'done', href: '#kind', onSelect: noop },
                  { id: 'details', title: 'Details', state: 'current' },
                  { id: 'goal', title: 'Goal', value: 'Optional' },
                  { id: 'when', title: 'When and who', value: 'Check-in and sharing' },
                ]}
              />
            </div>
          </div>
        </Spec>
      </Group>
    </>
  )
}
