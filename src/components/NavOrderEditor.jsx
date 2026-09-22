import { useState } from 'react'
import Row, { Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Reorder, { ReorderWord } from './mt/Reorder.jsx'
import { TABS, displayOrder, canonicalOrder, toCanonical, DEFAULT_NAV_ORDER } from '../utils/navConfig.js'
import { getHand } from '../utils/hand.js'
import { useTrackers, savePreferences } from '../state/trackerStore.js'

// The bottom tab bar's order (Settings → Tab order).
//
// MULTITRACK: the rows read clean, a number and the tab's word each. The one
// word `Reorder` at the section head turns the run into handles (press a row
// and drag it up or down, or focus it and press an arrow key) and reads
// `Done` until you leave. The list is shown in the same order as the live bar
// (WYSIWYG), so what you move is what you get; on save we un-mirror back to
// the canonical right-hand frame (utils/navConfig.js) and persist through the
// offline-first store.
export default function NavOrderEditor() {
  const { preferences } = useTrackers()
  const prefs = preferences?.value
  const hand = prefs?.hand || getHand()
  // Only keys the bar can draw: the engine's index must be the row's place.
  const items = displayOrder(prefs?.navOrder, hand).filter((key) => TABS[key])
  const [reordering, setReordering] = useState(false)

  const move = (from, to) => {
    if (from === to || from < 0 || to < 0 || from >= items.length || to >= items.length) return
    const next = items.slice()
    next.splice(to, 0, next.splice(from, 1)[0])
    savePreferences({ navOrder: toCanonical(next, hand) })
  }

  const isDefault = canonicalOrder(prefs?.navOrder).join(',') === DEFAULT_NAV_ORDER.join(',')

  return (
    <Section
      label="Tab order"
      action={<ReorderWord on={reordering} onToggle={() => setReordering((v) => !v)} count={items.length} />}
    >
      <Reorder active={reordering} count={items.length} onMove={move} label="Tab order" as="ul" className="mt-group">
        {(rowProps) =>
          items.map((key, i) => {
            const tab = TABS[key]
            // The dock's own word leads; the longer name follows when they
            // differ, so the row names the tab the user can actually see.
            const word = tab.short || tab.label
            return (
              <li key={key}>
                <Row {...rowProps(i, word)}>
                  <span className="mt-row-k">{i + 1}</span>
                  <span className="mt-ellipsis">{word}</span>
                </Row>
              </li>
            )
          })
        }
      </Reorder>
      {!isDefault ? (
        <div className="mt-mt-3">
          <Btn variant="text" onClick={() => savePreferences({ navOrder: DEFAULT_NAV_ORDER })}>
            Reset the order
          </Btn>
        </div>
      ) : null}
    </Section>
  )
}
