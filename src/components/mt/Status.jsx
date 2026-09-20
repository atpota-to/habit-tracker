import { cx } from './cx.js'

/**
 * Status — the offline / syncing words in the top bar's right slot.
 *
 *   <Status online={online} pending={pending} syncing={syncing} />
 *
 * RENDERS NOTHING WHEN SYNCED. A working app says nothing about its
 * plumbing; the strip only appears when there is something the user would
 * otherwise wonder about, and it says it in words with a count — "offline ·
 * 3", "syncing · 3" — never a spinner, a cloud icon or a coloured dot
 * (docs/multitrack.md §J bans icons doing a word's job).
 *
 * The copy is the one the store already speaks (§L), so an offline queue
 * reads the same here as it does in Settings.
 *
 * @param {boolean} online
 * @param {number} [pending]   ops waiting in the outbox
 * @param {boolean} [syncing]  a flush is in flight
 */
export default function Status({ online = true, pending = 0, syncing = false, className, ...rest }) {
  const n = Number(pending) || 0
  let text = null
  if (!online) text = n > 0 ? `offline · ${n}` : 'offline'
  else if (syncing) text = n > 0 ? `syncing · ${n}` : 'syncing'
  else if (n > 0) text = `queued · ${n}`
  if (!text) return null

  return (
    <span
      className={cx('mt-status', !online && 'mt-status--warn', className)}
      role="status"
      aria-live="polite"
      {...rest}
    >
      {text}
    </span>
  )
}
