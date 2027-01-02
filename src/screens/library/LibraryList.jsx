// What the shelf, the diary and the brews share on a tracker's page (D-31,
// D-82): a list that shows its first rows and the rest behind Show all, drawn
// as they come into reach (hooks/useSteps.js), and what a section says while
// the other app's records are read, didn't load, or wait for a connection. A
// read that failed is never read as none (rule 9).
import { useState } from 'react'
import { Button, Empty, Icons, List, Loading, Section, SkeletonRow } from '../../ui'
import { loadLibrary } from '../../state/libraryStore.js'
import { LIBRARIES, LIBRARY_WORDS } from '../../utils/library.js'
import { formatNum } from '../../utils/format.js'
import { useSteps } from '../../hooks/useSteps.js'
import c from './Library.module.css'

/** How many rows a section shows before Show all. */
const FIRST_ROWS = 6

/** A list's first rows, then all of them. `render(row, last)` draws one; `last` goes to the last row drawn and to no other. */
export function Rows({ label, rows, render, first = FIRST_ROWS }) {
  const [all, setAll] = useState(false)
  const [drawn, last] = useSteps(all ? rows.length : Math.min(rows.length, first))
  return (
    <div className={c.rows}>
      <List label={label}>{rows.slice(0, drawn).map((row, i) => render(row, i === drawn - 1 ? last : undefined))}</List>
      {!all && rows.length > first && (
        <Button variant="text" size="sm" className={c.more} onClick={() => setAll(true)}>
          {`Show all ${formatNum(rows.length)}`}
        </Button>
      )}
    </div>
  )
}

/** The library's section while its records aren't here: waiting, failed with Try again, or offline. */
export function ReadState({ id, entry, headingLevel }) {
  const w = LIBRARY_WORDS[id]
  const { app } = LIBRARIES[id]
  // Try again keeps the card, busy, while it reads.
  const [busy, setBusy] = useState(false)
  const retry = () => {
    setBusy(true)
    loadLibrary(id, { force: true }).finally(() => setBusy(false))
  }
  return (
    <Section title={w.records} headingLevel={headingLevel}>
      {entry.status === 'offline' ? (
        <Empty live headingLevel={headingLevel + 1} icon={<Icons.offline />} title="You’re offline">
          {w.offline}
        </Empty>
      ) : busy || entry.status === 'error' ? (
        <Empty
          live
          headingLevel={headingLevel + 1}
          icon={<Icons.alert />}
          title={w.failed}
          action={
            <Button variant="secondary" size="sm" busy={busy} busyLabel="Loading again" onClick={retry}>
              Try again
            </Button>
          }
        >
          {`${app} keeps ${id === 'coffee' ? 'them' : 'it'} in your account, and it didn’t answer.`}
        </Empty>
      ) : (
        <Loading label={w.loading}>
          <SkeletonRow />
          <SkeletonRow />
          <SkeletonRow />
        </Loading>
      )}
    </Section>
  )
}
