// A tracker's metrics on its page (D-26, P8.2): one tile per metric, built
// from the src/ui primitives with no artboard (Board and Tile as the board
// draws them, ProgressBar's tint tone for a target). Each tile is the
// metric's name, its figure in the viewer's units, its period and, with a
// target, the target's words; an at-least target draws a bar, decorative
// since the figure and the target are printed. Read only: no link, no
// action. Two across on a phone, a grid on desktop (Board). The inspector
// (`compact`) gives each metric a row instead, with no bar.
//
// Every word comes from utils/trackerPage.js#metricTiles (this file converts
// no figure). Someone else's tracker reads its entries over the network
// (hooks/useRemoteEntries), so `hold` says where that read is: 'loading'
// draws the tiles with a block where each figure goes, 'failed' and
// 'partial' say the figures didn't load with Try again, 'offline' that they
// load once back online. A read that didn't finish is never "Nothing"
// (architecture rule 9). With no metrics it draws nothing at all, not even
// a wrapper, so a tracker without them is untouched.
import { Board, Icons, List, ListRow, Loading, ProgressBar, Skeleton, Tile } from '../../ui'
import { useLateWords } from '../../ui/Skeleton.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { TryAgainButton } from '../shared/MissingRecord.jsx'
import s from './MetricTiles.module.css'

// A figure still loading: a block at the value line's height (Tile's 36px
// at md; the block's margins make up the rest).
const PENDING_HEIGHT = { xl: 36, lg: 32, md: 28, sm: 24 }

const HOLD_WORDS = {
  failed: 'These figures didn’t load.',
  partial: 'These figures didn’t load.',
  offline: 'These figures load once you’re back online.',
}

// A note's last word stays with the figure before it ("at least 25 km/h"
// never leaves "km/h" alone on a line at phone width).
const keepUnit = (text) => (text ? String(text).replace(/ (\S+)$/, '\u00a0$1') : text)

function Pending({ size = 'md' }) {
  return <Skeleton width={88} height={PENDING_HEIGHT[size] || PENDING_HEIGHT.md} className={s.pending} />
}

/**
 * Why figures worked out from someone else's entries aren't shown: the read
 * failed or stopped short (with Try again), or the device is offline.
 * Nothing for any other state. The page draws it itself where there are no
 * tiles to say it (a tracker with trends and no metrics).
 */
export function FiguresHold({ hold, busy, onRetry }) {
  return HOLD_WORDS[hold] ? <HoldLine hold={hold} busy={busy} onRetry={onRetry} /> : null
}

function HoldLine({ hold, busy, onRetry }) {
  const words = HOLD_WORDS[hold]
  // Mounted first, then filled, so the status is read when it replaces the tiles.
  const said = useLateWords(words)
  const Icon = hold === 'offline' ? Icons.offline : Icons.alert
  return (
    <div className={s.hold}>
      <Icon size={18} className={s.icon} />
      <div className={s.body}>
        <p role="status" className={s.text}>
          {said}
        </p>
        {hold !== 'offline' && (
          <span className={s.retry}>
            <TryAgainButton size="sm" variant="text" onRetry={onRetry} busy={busy} />
          </span>
        )}
      </div>
    </div>
  )
}

/**
 * @param {{ tiles: Array, tracker: object, compact?: boolean,
 *   hold?: null|'idle'|'loading'|'failed'|'partial'|'offline', busy?: boolean, onRetry?: () => void }} props
 */
export default function MetricTiles({ tiles, tracker, compact = false, hold = null, busy = false, onRetry }) {
  const list = tiles || []
  // No tile to draw (none, or every one names what the tracker no longer has): nothing, held or not.
  if (hold === 'idle' || !list.length) return null
  if (hold && HOLD_WORDS[hold]) return <HoldLine hold={hold} busy={busy} onRetry={onRetry} />
  const loading = hold === 'loading'
  const pending = loading || list.some((t) => t.pending)

  if (compact) {
    const rows = (
      <List label="Metrics">
        {list.map((t) => {
          const wait = loading || t.pending
          const figure = wait ? <Skeleton width={56} height={14} className={s.pendingRow} /> : t.reading
          const note = keepUnit(t.subNote) || undefined
          // A row with a note draws it under the name and the figure on the
          // right, so it is read in one run in a tile's order instead: the
          // name, the figure, then the note ("This week’s distance, 57.50
          // km, At least 60 km"), the drawn parts hidden from it.
          const said = note ? [t.label, wait ? '' : t.reading, t.subNote].filter(Boolean).join(', ') : null
          return (
            <ListRow
              key={t.key}
              size={note ? 'auto' : 'sm'}
              title={
                said ? (
                  <>
                    <span aria-hidden="true">{t.label}</span>
                    <span className="sr">{said}</span>
                  </>
                ) : (
                  t.label
                )
              }
              value={said ? <span aria-hidden="true">{figure}</span> : figure}
              subtitle={said ? <span aria-hidden="true">{note}</span> : note}
            />
          )
        })}
      </List>
    )
    return pending ? <Loading label="Loading the figures">{rows}</Loading> : rows
  }

  const color = colorIdOf(tracker)
  const board = (
    <Board label="Metrics">
      {list.map((t) => {
        // Only the figure waits: the period and the target are the record's.
        const wait = loading || t.pending
        return (
          <Tile
            key={t.key}
            as="li"
            color={color}
            size="auto"
            title={t.label}
            value={wait ? <Pending size={t.valueSize} /> : t.figure || undefined}
            unit={wait ? undefined : t.unit || undefined}
            valueSize={t.valueSize}
            note={keepUnit(t.note) || undefined}
          >
            {!wait && t.bar ? <ProgressBar tone="tint" value={t.bar.value} max={t.bar.max} /> : null}
          </Tile>
        )
      })}
    </Board>
  )
  return pending ? <Loading label="Loading the figures">{board}</Loading> : board
}
