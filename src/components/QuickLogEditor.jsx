import { useEffect, useRef, useState } from 'react'

import Sheet from './mt/Sheet.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Sw from './mt/Sw.jsx'
import Empty from './mt/Empty.jsx'

import { useTrackers, saveQuickLog } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { haptic } from '../utils/haptics.js'
import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import { moveChild, moveTop, normalizeQuickLog, resolveLayout, stripUri } from '../utils/quicklog.js'

// ─────────────────────────────────────────────────────────────────────────────
// MARK · ORDER — the order the Mark sheet lists your tracks in.
//
// WORDS, NOT WIDGETS (docs/multitrack.md rule 4): reordering is "Move up" and
// "Move down" on the row itself, not a grip a finger has to find and hold, and
// a hidden track is a word away from coming back. Both are real buttons, so
// the whole list works from a keyboard.
//
// It writes `preferences.quickLog` exactly as before — the same
// `{ items, removed }` shape `utils/quicklog.js` normalizes and the same
// `saveQuickLog` call, which rides the offline-first outbox.
// ─────────────────────────────────────────────────────────────────────────────

function MoveWords({ onUp, onDown, upDisabled, downDisabled, what }) {
  return (
    <span className="mt-home-moves">
      <button
        type="button"
        className="mt-btn mt-btn--text mt-btn--s"
        onClick={onUp}
        disabled={upDisabled}
        aria-label={`Move ${what} up`}
      >
        Move up
      </button>
      <button
        type="button"
        className="mt-btn mt-btn--text mt-btn--s"
        onClick={onDown}
        disabled={downDisabled}
        aria-label={`Move ${what} down`}
      >
        Move down
      </button>
    </span>
  )
}

export default function QuickLogEditor({ open, onClose }) {
  const { trackers, preferences } = useTrackers()
  const active = trackers.filter((t) => !t.value?.archivedAt)
  const byUri = Object.fromEntries(active.map((t) => [t.uri, t]))

  const [items, setItems] = useState([])
  const [removed, setRemoved] = useState([])
  const itemsRef = useRef(items)
  itemsRef.current = items

  // Materialize the stored arrangement on open, so a track that has never been
  // arranged (it shows as a trailing row) can be moved and hidden like the rest.
  useEffect(() => {
    if (!open) return
    const config = normalizeQuickLog(preferences?.value?.quickLog)
    setItems(resolveLayout(config, active))
    setRemoved(config.removed.filter((u) => byUri[u]))
  }, [open]) // eslint-disable-line react-hooks/exhaustive-deps

  const move = (index, dir) => {
    haptic('light')
    setItems(moveTop(itemsRef.current, index, dir))
  }
  const moveIn = (folderId, index, dir) => {
    haptic('light')
    setItems(moveChild(itemsRef.current, folderId, index, dir))
  }
  const hide = (uri) => {
    setItems(stripUri(itemsRef.current, uri))
    setRemoved((r) => (r.includes(uri) ? r : [...r, uri]))
  }
  const show = (uri) => {
    setRemoved((r) => r.filter((u) => u !== uri))
    setItems((its) => [...its, { type: 'tracker', uri, size: 'full' }])
  }

  const save = () => {
    saveQuickLog({ items, removed })
    pushToast('Mark order saved', 'info', 2500)
    onClose()
  }

  const trackRow = (item, i, list, folderId) => {
    const t = byUri[item.uri]
    if (!t) return null
    return (
      <Row key={item.uri} className="mt-home-editrow">
        <span className="mt-row-k">
          <Sw label={t} />
          <span className="mt-ellipsis"> {t.value?.name || 'Untitled'}</span>
        </span>
        <span className="mt-row-v">
          <MoveWords
            what={t.value?.name || 'this track'}
            onUp={() => (folderId ? moveIn(folderId, i, -1) : move(i, -1))}
            onDown={() => (folderId ? moveIn(folderId, i, 1) : move(i, 1))}
            upDisabled={i === 0}
            downDisabled={i === list.length - 1}
          />
          <button
            type="button"
            className="mt-btn mt-btn--text mt-btn--s"
            onClick={() => hide(item.uri)}
            aria-label={`Hide ${t.value?.name || 'this track'} from Mark`}
          >
            Hide
          </button>
        </span>
      </Row>
    )
  }

  return (
    <Sheet
      open={open}
      onClose={onClose}
      scrim={false}
      title="Mark · order"
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Cancel
        </button>
      }
      foot={
        <>
          <Btn variant="text" onClick={onClose}>
            Discard the changes
          </Btn>
          <Btn onClick={save}>Save the order</Btn>
        </>
      }
    >
      <p className="mt-copy mt-dim mt-mb-3">
        The order here is the order the Mark sheet lists your tracks in. A hidden track keeps recording — it just
        stops asking.
      </p>

      <Section label="Order">
        {items.length === 0 ? (
          <Empty title="Nothing arranged" copy="Every track you make lands here." />
        ) : (
          <Group>
            {items.map((it, i) => {
              if (it.type !== 'folder') return trackRow(it, i, items, null)
              const kids = it.items || []
              return (
                <Row key={it.id} className="mt-home-editrow">
                  <span className="mt-row-k">
                    <span className="mt-ellipsis">{it.name || 'Folder'}</span>
                    <span className="mt-dim">{` · ${kids.length} track${kids.length === 1 ? '' : 's'}`}</span>
                  </span>
                  <span className="mt-row-v">
                    <MoveWords
                      what={it.name || 'this folder'}
                      onUp={() => move(i, -1)}
                      onDown={() => move(i, 1)}
                      upDisabled={i === 0}
                      downDisabled={i === items.length - 1}
                    />
                  </span>
                </Row>
              )
            })}
          </Group>
        )}
      </Section>

      {items.some((it) => it.type === 'folder' && (it.items || []).length > 0) ? (
        <Section label="Inside the folders">
          {items
            .filter((it) => it.type === 'folder' && (it.items || []).length > 0)
            .map((f) => (
              <div key={f.id}>
                <div className="mt-sec-head">{f.name || 'Folder'}</div>
                <Group>{(f.items || []).map((c, i) => trackRow(c, i, f.items || [], f.id))}</Group>
              </div>
            ))}
        </Section>
      ) : null}

      {removed.length > 0 ? (
        <Section label="Hidden" note="they still record; they just stop asking">
          <Group>
            {removed.map((uri) => {
              const t = byUri[uri]
              if (!t) return null
              return (
                <Row
                  key={uri}
                  k={SUBSTRATE_META[substrateOf(t)]?.label || ''}
                  v={t.value?.name || 'Untitled'}
                  swatch={t.value?.color}
                  t="Show"
                  onClick={() => show(uri)}
                  ariaLabel={`Show ${t.value?.name || 'this track'} in Mark`}
                />
              )
            })}
          </Group>
        </Section>
      ) : null}
    </Sheet>
  )
}
