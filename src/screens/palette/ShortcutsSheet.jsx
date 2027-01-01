// The keyboard shortcuts, listed (D-49, P24; spec §8 "Keys"): every key the
// app answers to, in the groups of where it works. Opened with ? anywhere in
// the signed-in app, from Search and commands, and from Settings' Keyboard
// shortcuts (app/overlays.js#openShortcuts).
//
// The list is utils/shortcuts.js#shortcutGroups, the same data the bindings
// and the palette's hints come from. While single-key shortcuts are off on
// this device (D-17, WCAG 2.1.4) the sheet says so and dims the keys that
// are off, with the switch to turn them on: only ⌘K or Ctrl K, the arrows
// and Esc work then.
//
// A key drawn as Kbd is aria-hidden (ui/Kbd), so each row says its keys in
// words for a reader ("G then H").
import { useState } from 'react'
import { Button, Kbd, ResponsiveSheet } from '../../ui'
import { setKeyboardShortcuts, useCheckinDevice } from '../../state/checkinDevice.js'
import { SHORTCUT_WORDS, isApplePlatform, keysSpoken, shortcutGroups } from '../../utils/shortcuts.js'
import s from './ShortcutsSheet.module.css'

function Keys({ row }) {
  return (
    <span className={s.keys}>
      {row.keys.map((k, i) => (
        // By place: G then G is the same key twice.
        <span key={i} className={s.key}>
          {i > 0 && (row.then || row.range) && <span aria-hidden="true" className={s.then}>{row.range ? SHORTCUT_WORDS.to : SHORTCUT_WORDS.then}</span>}
          <Kbd always>{k}</Kbd>
        </span>
      ))}
      <span className="sr">{keysSpoken(row)}</span>
    </span>
  )
}

export default function ShortcutsSheet({ open, onClose }) {
  const { keyboardShortcuts } = useCheckinDevice()
  const [apple] = useState(() => isApplePlatform())
  const groups = shortcutGroups({ apple })
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={SHORTCUT_WORDS.title}
      className={s.sheet}
      footer={
        <Button full onClick={onClose}>
          Done
        </Button>
      }
    >
      <div className={s.body}>
        {!keyboardShortcuts && (
          <div className={s.off}>
            <p className={s.offWords}>{SHORTCUT_WORDS.off}</p>
            <Button variant="secondary" size="sm" onClick={() => setKeyboardShortcuts(true)}>
              {SHORTCUT_WORDS.turnOn}
            </Button>
          </div>
        )}
        <div className={s.groups}>
          {groups.map((g) => (
            <section key={g.id} className={s.group} aria-labelledby={`keys-${g.id}`}>
              <h3 id={`keys-${g.id}`} className={s.heading}>
                {g.label}
              </h3>
              <dl className={s.rows}>
                {g.rows.map((row) => (
                  <div key={`${row.keys.join('+')}-${row.label}`} className={s.row} data-off={row.single && !keyboardShortcuts ? '' : undefined}>
                    <dt className={s.label}>{row.label}</dt>
                    <dd className={s.value}>
                      <Keys row={row} />
                    </dd>
                  </div>
                ))}
              </dl>
            </section>
          ))}
        </div>
      </div>
    </ResponsiveSheet>
  )
}
