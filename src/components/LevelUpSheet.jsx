import { useEffect } from 'react'
import { AnimatePresence, motion } from 'motion/react'
import Sheet from './Sheet.jsx'
import Row, { Group } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import { useLevelUp, closeLevelUp } from '../state/levelStore.js'

// "Level up" — fired by LevelWatcher when the derived level crosses a threshold
// the user hasn't seen yet. States the new level, the rank, and anything it
// unlocked.
//
// GRAIN: no spark burst, no spring-scaled ring, no gold. A level is a derived
// value, so the number reads as the one hero readout in the accent and the
// rewards are rows. The only motion left is the sheet's own slide plus an
// opacity fade on the scrim.
export default function LevelUpSheet() {
  const { pending } = useLevelUp()
  const open = !!pending
  const to = pending?.to ?? 1
  const title = pending?.title
  const schemes = pending?.schemes || []
  const newTitle = pending?.newTitle

  // Own the backdrop + scroll-lock/Escape: this sheet fires outside the uiStore
  // sheet registry that Layout's shared `.g-sheet-scrim` tracks.
  useEffect(() => {
    if (!open) return
    const onKey = (e) => e.key === 'Escape' && closeLevelUp()
    document.addEventListener('keydown', onKey)
    const prev = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    return () => {
      document.removeEventListener('keydown', onKey)
      document.body.style.overflow = prev
    }
  }, [open])

  return (
    <>
      <AnimatePresence>
        {open && (
          <motion.div
            className="g-sheet-scrim"
            onClick={closeLevelUp}
            aria-hidden="true"
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            transition={{ duration: 0.2 }}
          />
        )}
      </AnimatePresence>

      <Sheet
        open={open}
        onClose={closeLevelUp}
        title="Level up"
        footer={
          <Btn variant="primary" block onClick={closeLevelUp}>
            Continue
          </Btn>
        }
      >
        <div className="g-u4 g-u--top">
          <div className="g-row">
            <span className="g-k g-trunc">
              <b>You reached</b>
            </span>
            <span className="g-hero-num g-ac">{to}</span>
          </div>
        </div>
        {title && <p className="g-lede g-mt-3">You’re now <b>{title}</b>.</p>}

        {(schemes.length > 0 || newTitle) && (
          <Section label="Unlocked">
            <Group>
              {newTitle && <Row units={2} label={`New rank: ${newTitle}`} sub="Shown beside your name" />}
              {schemes.map((s) => (
                <Row key={s.id} units={2} label={`${s.label} theme`} sub="Pick it in Settings › Appearance" />
              ))}
            </Group>
          </Section>
        )}
      </Sheet>
    </>
  )
}
