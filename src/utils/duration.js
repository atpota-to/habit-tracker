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

// Manual-entry fields → integer seconds ({ hours, minutes, seconds }, each
// optional; never negative).
export function hmsToSeconds({ hours, minutes, seconds } = {}) {
  const h = Math.floor(Number(hours)) || 0
  const m = Math.floor(Number(minutes)) || 0
  const s = Math.floor(Number(seconds)) || 0
  return Math.max(0, h * 3600 + m * 60 + s)
}
