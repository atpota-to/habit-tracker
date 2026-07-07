// Display formatting helpers (dates, relative time, numbers).

function localKey(d) {
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const day = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${day}`
}

export function relativeTime(iso) {
  if (!iso) return ''
  const t = new Date(iso).getTime()
  const s = Math.floor((Date.now() - t) / 1000)
  if (s < 45) return 'now'
  if (s < 3600) return `${Math.floor(s / 60)}m`
  if (s < 86400) return `${Math.floor(s / 3600)}h`
  const days = Math.floor(s / 86400)
  if (days < 7) return `${days}d`
  return new Date(iso).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
}

export function timeLabel(iso) {
  if (!iso) return ''
  return new Date(iso).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' })
}

// "Today" / "Yesterday" / "Mon, Jun 30" for a YYYY-MM-DD string.
export function dayLabel(dateStr) {
  const today = localKey(new Date())
  const y = new Date()
  y.setDate(y.getDate() - 1)
  const yesterday = localKey(y)
  if (dateStr === today) return 'Today'
  if (dateStr === yesterday) return 'Yesterday'
  const d = new Date(`${dateStr}T00:00:00`)
  return d.toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric' })
}

export function formatNum(n) {
  if (n == null || Number.isNaN(n)) return '0'
  return Number(n).toLocaleString(undefined, { maximumFractionDigits: 3 })
}

// Compact number for tight spots (chart axes, chips) where a full grouped number
// overflows: 12,000 → "12k", 1,500 → "1.5k", 2,300,000 → "2.3M". Values under
// 1,000 keep their exact formatting. One decimal, trailing ".0" dropped.
export function formatCompact(n) {
  if (n == null || Number.isNaN(n)) return '0'
  const num = Number(n)
  const abs = Math.abs(num)
  if (abs < 1000) return formatNum(num)
  const units = [
    { v: 1e9, s: 'B' },
    { v: 1e6, s: 'M' },
    { v: 1e3, s: 'k' },
  ]
  for (const u of units) {
    if (abs >= u.v) return `${(num / u.v).toFixed(1).replace(/\.0$/, '')}${u.s}`
  }
  return formatNum(num)
}

export function pluralize(n, one, many) {
  return `${n} ${n === 1 ? one : many || `${one}s`}`
}
