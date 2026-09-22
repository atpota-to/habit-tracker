import { useEffect, useRef, useState } from 'react'

import PageFrame from './PageFrame.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Reorder, { ReorderWord } from './mt/Reorder.jsx'
import Btn from './mt/Btn.jsx'
import Sw from './mt/Sw.jsx'
import Empty from './mt/Empty.jsx'

import { useTrackers, saveQuickLog } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import { moveChildTo, moveTopTo, normalizeQuickLog, resolveLayout, stripUri } from '../utils/quicklog.js'

// ─────────────────────────────────────────────────────────────────────────────
// MARK · ORDER — the order Mark lists your tracks in: the page at
// /quick-log/edit, opened by the Edit word in Mark's top bar.
//
// WORDS, NOT WIDGETS (docs/multitrack.md rule 4, §C.4): the rows read clean.
// One word, Reorder, at the head of the Order section turns every list on the
// page into handles (press a row and drag it up or down, or focus it and use
// the arrow keys) and reads Done until you leave; a hidden track is a word
// away from coming back.
//
// It writes `preferences.quickLog` exactly as before — the same
// `{ items, removed }` shape `utils/quicklog.js` normalizes and the same
// `saveQuickLog` call, which rides the offline-first outbox.
// ─────────────────────────────────────────────────────────────────────────────

/** The stored arrangement, materialized over the live tracks. */
function arrangement(preferences, active, byUri) {
  const config = normalizeQuickLog(preferences?.value?.quickLog)
  return { items: resolveLayout(config, active), removed: config.removed.filter((u) => byUri[u]) }
}

/**
 * The arrangement with any track that is no longer active dropped, so the rows
 * on screen and the indices the reorder engine reports are one list.
 */
function prune(items, byUri) {
  return items
    .filter((it) => it.type === 'folder' || byUri[it.uri])
    .map((it) => {
      if (it.type !== 'folder') return it
      const kids = it.items || []
      const live = kids.filter((c) => byUri[c.uri])
      return live.length === kids.length ? it : { ...it, items: live }
    })
}

export default function QuickLogEditor() {
  const { trackers, preferences, status } = useTrackers()
  const close = useClosePage('/quick-log')
  const active = trackers.filter((t) => !t.value?.archivedAt)
  const byUri = Object.fromEntries(active.map((t) => [t.uri, t]))

  // Materialize the stored arrangement on mount, so a track that has never
  // been arranged (it shows as a trailing row) can be moved and hidden like
  // the rest.
  const [items, setItems] = useState(() => arrangement(preferences, active, byUri).items)
  const [removed, setRemoved] = useState(() => arrangement(preferences, active, byUri).removed)
  const itemsRef = useRef(items)
  itemsRef.current = items
  // One reorder mode for the whole page: the Order section's word opens it,
  // and every list here (the top level and each folder) takes the handles.
  const [reordering, setReordering] = useState(false)
  // A page opened cold can mount before the store has loaded; take the
  // arrangement again when it lands, but never over a change already made.
  const touched = useRef(false)
  useEffect(() => {
    if (touched.current) return
    const next = arrangement(preferences, active, byUri)
    setItems(next.items)
    setRemoved(next.removed)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [status, preferences, trackers])

  const shown = prune(items, byUri)

  const move = (from, to) => {
    touched.current = true
    setItems(moveTopTo(prune(itemsRef.current, byUri), from, to))
  }
  const moveIn = (folderId, from, to) => {
    touched.current = true
    setItems(moveChildTo(prune(itemsRef.current, byUri), folderId, from, to))
  }
  const hide = (uri) => {
    touched.current = true
    setItems(stripUri(itemsRef.current, uri))
    setRemoved((r) => (r.includes(uri) ? r : [...r, uri]))
  }
  const show = (uri) => {
    touched.current = true
    setRemoved((r) => r.filter((u) => u !== uri))
    setItems((its) => [...its, { type: 'tracker', uri, size: 'full' }])
  }

  const save = () => {
    saveQuickLog({ items, removed })
    pushToast('Mark order saved', 'info', 2500)
    close()
  }

  const trackRow = (item, i, rowProps) => {
    const t = byUri[item.uri]
    if (!t) return null
    const name = t.value?.name || 'this track'
    return (
      <Row key={item.uri} {...rowProps(i, name)} className="mt-home-editrow">
        <span className="mt-row-k">
          <Sw label={t} />
          <span className="mt-ellipsis"> {t.value?.name || 'Untitled'}</span>
        </span>
        <span className="mt-row-v">
          {reordering ? null : (
            <button
              type="button"
              className="mt-btn mt-btn--text mt-btn--s"
              onClick={() => hide(item.uri)}
              aria-label={`Hide ${name} from Mark`}
            >
              Hide
            </button>
          )}
        </span>
      </Row>
    )
  }

  const folders = shown.filter((it) => it.type === 'folder' && (it.items || []).length > 0)

  return (
    <PageFrame
      title="Mark · order"
      back="Mark"
      onClose={close}
      tabs={false}
      foot={
        <>
          <Btn variant="text" onClick={close}>
            Discard the changes
          </Btn>
          <Btn onClick={save}>Save the order</Btn>
        </>
      }
    >
      <Section
        label="Order"
        action={<ReorderWord on={reordering} onToggle={() => setReordering((v) => !v)} count={shown.length} />}
      >
        {shown.length === 0 ? (
          <Empty title="Nothing arranged" copy="Every track you make lands here." />
        ) : (
          <Reorder active={reordering} count={shown.length} onMove={move} label="Order" className="mt-group">
            {(rowProps) =>
              shown.map((it, i) => {
                if (it.type !== 'folder') return trackRow(it, i, rowProps)
                const kids = it.items || []
                return (
                  <Row key={it.id} {...rowProps(i, it.name || 'this folder')} className="mt-home-editrow">
                    <span className="mt-row-k">
                      <span className="mt-ellipsis">{it.name || 'Folder'}</span>
                      <span className="mt-dim">{` · ${kids.length} track${kids.length === 1 ? '' : 's'}`}</span>
                    </span>
                    <span className="mt-row-v" />
                  </Row>
                )
              })
            }
          </Reorder>
        )}
      </Section>

      {folders.length > 0 ? (
        <Section label="Inside the folders">
          {folders.map((f) => (
            <div key={f.id}>
              <div className="mt-sec-head">{f.name || 'Folder'}</div>
              <Reorder
                active={reordering}
                count={f.items.length}
                onMove={(from, to) => moveIn(f.id, from, to)}
                label={`${f.name || 'Folder'} · order`}
                className="mt-group"
              >
                {(rowProps) => f.items.map((c, i) => trackRow(c, i, rowProps))}
              </Reorder>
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
    </PageFrame>
  )
}
