import Row, { Group } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import { TABS, displayOrder, canonicalOrder, toCanonical, DEFAULT_NAV_ORDER } from '../utils/navConfig.js'
import { getHand } from '../utils/hand.js'
import { useTrackers, savePreferences } from '../state/trackerStore.js'
import { haptic } from '../utils/haptics.js'

// The bottom tab bar's order (Settings → Tab order).
//
// MULTITRACK: a drag is not the only way to move a row, and under rule 4 the
// grip is not a widget — the order is edited with two WORDS per row, "Move up"
// and "Move down", which work with a thumb, a mouse and a keyboard alike. The
// list is shown in the same order as the live bar (WYSIWYG), so what you move
// is what you get; on save we un-mirror back to the canonical right-hand frame
// (utils/navConfig.js) and persist through the offline-first store.
export default function NavOrderEditor() {
  const { preferences } = useTrackers()
  const prefs = preferences?.value
  const hand = prefs?.hand || getHand()
  const items = displayOrder(prefs?.navOrder, hand)

  const move = (index, delta) => {
    const to = index + delta
    if (to < 0 || to >= items.length) return
    haptic('heavy')
    const next = items.slice()
    const [key] = next.splice(index, 1)
    next.splice(to, 0, key)
    savePreferences({ navOrder: toCanonical(next, hand) })
  }

  const isDefault = canonicalOrder(prefs?.navOrder).join(',') === DEFAULT_NAV_ORDER.join(',')

  return (
    <>
      <Group as="ul">
        {items.map((key, i) => {
          const tab = TABS[key]
          if (!tab) return null
          // The dock's own word leads; the longer name follows when they
          // differ, so the row names the tab the user can actually see.
          const word = tab.short || tab.label
          return (
            <li key={key}>
              <Row>
                <span className="mt-row-k">{i + 1}</span>
                <span className="mt-ellipsis">{word}</span>
                <span className="mt-flex mt-gap-3">
                  <button
                    type="button"
                    className="mt-word"
                    onClick={() => move(i, -1)}
                    disabled={i === 0}
                    aria-label={`Move ${word} up`}
                  >
                    Move up
                  </button>
                  <button
                    type="button"
                    className="mt-word"
                    onClick={() => move(i, 1)}
                    disabled={i === items.length - 1}
                    aria-label={`Move ${word} down`}
                  >
                    Move down
                  </button>
                </span>
              </Row>
            </li>
          )
        })}
      </Group>
      {!isDefault ? (
        <div className="mt-mt-3">
          <Btn variant="text" onClick={() => savePreferences({ navOrder: DEFAULT_NAV_ORDER })}>
            Reset the order
          </Btn>
        </div>
      ) : null}
    </>
  )
}
