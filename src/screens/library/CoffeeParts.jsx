// A Coffee tracker's page under its head (D-82, P56), read straight from
// Arabica's records in your repo (state/libraryStore.js, joined by
// utils/coffee.js): your brews, newest first, in the history's place; the
// beans you have, with the finished bags folded; and the gear they were made
// with. The head, the trends and the month are an ordinary count's, from the
// entries the connection keeps. Each row opens the sheet on its record.
import { memo, useMemo } from 'react'
import { Disclosure, DotLine, Empty, Icons, List, ListRow, Section, StarRating } from '../../ui'
import { openLibrarySheet } from '../../app/overlays.js'
import { useReader } from '../../hooks/useReader.js'
import { LIBRARY_WORDS } from '../../utils/library.js'
import { beanRows, brewRows, coffeeBook, gearRows } from '../../utils/coffee.js'
import { isReadOnly } from '../../utils/limits.js'
import { Rows } from './LibraryList.jsx'
import c from './Library.module.css'

// A row is drawn again only when what it says changes.
const CoffeeRow = memo(function CoffeeRow({ uri, title, first, second, stars, trackerUri, last }) {
  return (
    <ListRow
      ref={last}
      size="lg"
      title={title}
      subtitle={
        <span className={c.lines}>
          {[first, second].filter(Boolean).map((l) => (
            <span key={l} className={c.line}>
              <DotLine text={l} />
            </span>
          ))}
        </span>
      }
      value={stars ? <StarRating readOnly size="sm" value={stars} /> : undefined}
      onClick={() => openLibrarySheet(trackerUri, { uri })}
    />
  )
})

function Brews({ book, tracker, headingLevel, now }) {
  const reader = useReader()
  const rows = useMemo(() => brewRows(book, now), [book, now, reader]) // eslint-disable-line react-hooks/exhaustive-deps
  return (
    <Section title={LIBRARY_WORDS.coffee.records} meta={rows.length ? rows.length.toLocaleString() : undefined} headingLevel={headingLevel}>
      {rows.length ? (
        <Rows label="Your brews" rows={rows} render={(r, last) => <CoffeeRow key={r.uri} uri={r.uri} title={r.title} first={r.line} second={r.when} stars={r.stars} trackerUri={tracker.uri} last={last} />} />
      ) : (
        <Empty headingLevel={headingLevel + 1} icon={<Icons.cup />} title={LIBRARY_WORDS.coffee.empty}>
          Log one with its beans, and the next starts from it.
        </Empty>
      )}
    </Section>
  )
}

function Beans({ book, tracker, headingLevel, now }) {
  const reader = useReader()
  const { open, finished } = useMemo(() => beanRows(book, now), [book, now, reader]) // eslint-disable-line react-hooks/exhaustive-deps
  const row = (r, last) => <CoffeeRow key={r.uri} uri={r.uri} title={r.title} first={r.about} second={r.line} stars={r.stars} trackerUri={tracker.uri} last={last} />
  const add = !isReadOnly(tracker)
  if (!open.length && !finished.length && !add) return null
  return (
    <Section
      title="Beans"
      headingLevel={headingLevel}
      action={add ? { label: 'Add a bag', onClick: () => openLibrarySheet(tracker.uri, { add: 'bean' }) } : undefined}
    >
      {open.length > 0 && <Rows label="Bags you have open" rows={open} render={row} />}
      {!open.length && <p className={c.note}>{finished.length ? 'No bag open. Add the next one when you start it.' : 'Add the bag you’re brewing, with its roaster and roast date.'}</p>}
      {finished.length > 0 && (
        <Disclosure className={c.folded} title="Finished bags" meta={finished.length.toLocaleString()} headingLevel={headingLevel + 1}>
          <Rows label="Finished bags" rows={finished} render={row} />
        </Disclosure>
      )}
    </Section>
  )
}

function Gear({ book, tracker, headingLevel }) {
  const rows = useMemo(() => gearRows(book), [book])
  if (!rows.length) return null
  return (
    <Section title="Gear" headingLevel={headingLevel}>
      <List label="Your brewers and grinders">
        {rows.map((r) => (
          <ListRow key={r.uri} size="md" title={r.title} subtitle={r.line} onClick={() => openLibrarySheet(tracker.uri, { uri: r.uri })} />
        ))}
      </List>
    </Section>
  )
}

/** The part of a Coffee tracker's page `part` names (LibraryParts.jsx). */
export default function CoffeeParts({ tracker, entry, headingLevel, now, part }) {
  const book = useMemo(() => coffeeBook(entry.records), [entry.records])
  const props = { book, tracker, headingLevel, now }
  return (
    <>
      {(part === 'records' || part === 'all') && <Brews {...props} />}
      {(part === 'shelf' || part === 'all') && <Beans {...props} />}
      {part === 'gear' && <Gear {...props} />}
    </>
  )
}
