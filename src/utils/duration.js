// Pure duration formatting for the Time substrate — whole seconds in, mono
// readings out. No imports; the same three helpers feed entry rows, goal
// labels, charts, and the ticking stopwatch chip, so second-counts never
// print as raw numbers anywhere in the UI.

// Compact human duration: '2h 15m' (minutes omitted when 0: '2h'), '45m',
// '30s'; 0 / null / NaN all read '0m'.
export function formatDuration(seconds) {
  const s = Math.floor(Number(seconds))
  if (!Number.isFinite(s) || s <= 0) return '0m'
  if (s >= 3600) {
    const h = Math.floor(s / 3600)
    const m = Math.floor((s % 3600) / 60)
    return m ? `${h}h ${m}m` : `${h}h`
  }
  if (s >= 60) return `${Math.floor(s / 60)}m`
  return `${s}s`
}

// Zero-padded ticking clock for a running stopwatch: 'H:MM:SS' from an hour
// up, 'MM:SS' under it.
export function formatClock(totalSeconds) {
  const s = Math.max(0, Math.floor(Number(totalSeconds) || 0))
  const h = Math.floor(s / 3600)
  const mm = String(Math.floor((s % 3600) / 60)).padStart(2, '0')
  const ss = String(s % 60).padStart(2, '0')
  return h ? `${h}:${mm}:${ss}` : `${mm}:${ss}`
}

// The spec's duration voice (docs/design/spec.md §7): minutes padded to two
// digits from an hour up, '1h 06m'; a whole hour reads '2h'; under an hour
// '45m'; under a minute '30s'; 0 / null / NaN read '0m'. `formatDuration`
// stays as it is ('1h 6m') because the share text already uses it.
export function formatDurationPadded(seconds) {
  const s = Math.floor(Number(seconds))
  if (!Number.isFinite(s) || s <= 0) return '0m'
  if (s >= 3600) {
    const h = Math.floor(s / 3600)
    const m = Math.floor((s % 3600) / 60)
    return m ? `${h}h ${String(m).padStart(2, '0')}m` : `${h}h`
  }
  if (s >= 60) return `${Math.floor(s / 60)}m`
  return `${s}s`
}

// Seconds → 'H:MM' (0:42, 1:32), rounded to the minute: a clock face that
// does not tick seconds (salvaged from the legacy timeline engine).
export function hoursMins(seconds) {
  const m = Math.max(0, Math.round((Number(seconds) || 0) / 60))
  return `${Math.floor(m / 60)}:${String(m % 60).padStart(2, '0')}`
}

// Seconds → '42 min', '2 h', '1 h 06', rounded to the minute: the legacy
// goal voice (salvaged from the timeline engine, data-map §7.1). No screen
// uses it; check-tracker-models still pins it. New copy uses
// `formatDurationPadded` ('1h 06m', spec §7).
export function hoursSpaced(seconds) {
  const m = Math.max(0, Math.round((Number(seconds) || 0) / 60))
  const h = Math.floor(m / 60)
  if (!h) return `${m} min`
  if (!(m % 60)) return `${h} h`
  return `${h} h ${String(m % 60).padStart(2, '0')}`
}

// Manual-entry fields → integer seconds ({ hours, minutes, seconds }, each
// optional; never negative).
export function hmsToSeconds({ hours, minutes, seconds } = {}) {
  const h = Math.floor(Number(hours)) || 0
  const m = Math.floor(Number(minutes)) || 0
  const s = Math.floor(Number(seconds)) || 0
  return Math.max(0, h * 3600 + m * 60 + s)
}

// Seconds → an unpadded clock: 'M:SS' under an hour, 'H:MM:SS' from an hour
// up ('52:10', '5:30', '1:02:05'); '' for none (0, null, NaN, negative).
// A workout's moving time and a pace print this way (formatClock, the
// ticking stopwatch, pads minutes: '05:30').
export function clockText(seconds) {
  const n = Math.round(Number(seconds))
  if (!Number.isFinite(n) || n <= 0) return ''
  const h = Math.floor(n / 3600)
  const mm = Math.floor((n % 3600) / 60)
  const ss = n % 60
  return h > 0 ? `${h}:${String(mm).padStart(2, '0')}:${String(ss).padStart(2, '0')}` : `${mm}:${String(ss).padStart(2, '0')}`
}

// Typed clock text → whole seconds, or null: whole or decimal minutes ('52',
// '52.5'), 'M:SS' or 'MM:SS' ('5:30', '05:30', '52:10'), 'H:MM:SS'
// ('1:02:05'). Seconds past a colon are under 60, and so are minutes after
// hours; nothing (or nothing above zero) is null. clockText's and
// formatClock's output read back.
export function parseClock(text) {
  const s = String(text ?? '').trim()
  if (!s) return null
  if (/^\d+(?:\.\d+)?$/.test(s)) {
    const min = Number(s)
    return min > 0 ? Math.round(min * 60) : null
  }
  const m = /^(?:(\d+):)?(\d{1,2}):(\d{1,2})$/.exec(s)
  if (!m) return null
  const h = Number(m[1] || 0)
  const mm = Number(m[2])
  const ss = Number(m[3])
  if (ss >= 60 || (m[1] != null && mm >= 60)) return null
  const total = h * 3600 + mm * 60 + ss
  return total > 0 ? total : null
}
