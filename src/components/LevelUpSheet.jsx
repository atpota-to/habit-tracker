import { useEffect } from 'react'
import Sheet from './mt/Sheet.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import { useLevelUp, closeLevelUp } from '../state/levelStore.js'

// "Level up" — fired by LevelWatcher when the derived level crosses a
// threshold the user hasn't seen. The new level as the one big figure, the
// rank as a word, anything it unlocked as rows, and one verb to leave.
//
// No burst, no spring, no gold. It sits OUTSIDE the uiStore sheet registry the
// shell's shared backdrop tracks, so it keeps its own scrim (the Sheet's) and
// binds Escape itself; the Sheet owns the body scroll lock either way. It is
// rendered after the registry in Layout, so it stacks above any open sheet.
export default function LevelUpSheet() {
  const { pending } = useLevelUp()
  const open = !!pending
  const to = pending?.to ?? 1
  const title = pending?.title
  const schemes = pending?.schemes || []
  const newTitle = pending?.newTitle

  useEffect(() => {
    if (!open) return undefined
    const onKey = (e) => e.key === 'Escape' && closeLevelUp()
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [open])

  return (
    <Sheet
      open={open}
      onClose={closeLevelUp}
      title="Level up"
      foot={
        <>
          <span />
          <Btn onClick={closeLevelUp}>Continue</Btn>
        </>
      }
    >
      <div className="mt-you-level">
        <div className="mt-fig">{to}</div>
        <div>
          <div className="mt-m">You reached level {to}</div>
          {title ? <div className="mt-meta mt-dim">You’re now {title}</div> : null}
        </div>
      </div>

      {schemes.length > 0 || newTitle ? (
        <Section label="Unlocked">
          <Group>
            {newTitle ? <Row k="New rank" v={newTitle} t="beside your name" /> : null}
            {schemes.map((s) => (
              <Row key={s.id} k="Colour scheme" v={s.label} t="in Settings" />
            ))}
          </Group>
        </Section>
      ) : null}
    </Sheet>
  )
}
