import { useEffect } from 'react'
import Sheet from './mt/Sheet.jsx'
import Row, { Group } from './mt/Row.jsx'
import Empty from './mt/Empty.jsx'

/**
 * A short sheet of rows that asks WHICH TRACK (docs/multitrack.md §H).
 *
 * Two callers, one shape: the transport's Record button when more than one
 * time track could take the clock and none has yet, and the Log's "Add a past
 * entry" word, which needs a track before it can open its mechanic.
 *
 * It is mounted by the SCREEN, not by the shell's sheet registry, so it owns
 * its own scrim and its own Escape — the shared backdrop in `Layout` is only
 * up for a uiStore sheet.
 *
 * @param {Array<{uri, name, color, sub?}>} options
 * @param {(uri: string) => void} onPick
 */
export default function RecordChooserSheet({ open, title, copy, options = [], onPick, onClose }) {
  useEffect(() => {
    if (!open) return undefined
    const onKey = (e) => {
      if (e.key === 'Escape') onClose()
    }
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [open, onClose])

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={title}
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Cancel
        </button>
      }
    >
      {copy ? <p className="mt-copy mt-dim mt-mb-3">{copy}</p> : null}
      {options.length === 0 ? (
        <Empty title="Nothing to pick" copy="There is no track here that takes this kind of entry yet." />
      ) : (
        <Group as="ul">
          {options.map((o) => (
            <li key={o.uri}>
              <Row
                k={o.sub || ''}
                v={o.name}
                t="›"
                swatch={o.color}
                onClick={() => onPick(o.uri)}
                ariaLabel={o.name}
              />
            </li>
          ))}
        </Group>
      )}
    </Sheet>
  )
}
