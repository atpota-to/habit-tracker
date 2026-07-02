// Client-side data export. Your records already live in your own PDS — these
// helpers just serialize what the store holds into a local download.

import { fromStored } from './scale.js'

export function downloadFile(filename, mime, content) {
  const blob = new Blob([content], { type: mime })
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = filename
  document.body.appendChild(a)
  a.click()
  a.remove()
  URL.revokeObjectURL(url)
}

const slug = (s) =>
  String(s || 'tracker')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 60) || 'tracker'

function csvCell(v) {
  const s = v == null ? '' : String(v)
  return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s
}

// One row per entry: real (unscaled) values for numeric kinds, text for logbooks.
export function exportTrackerCsv(tracker, entries) {
  const scale = tracker.value?.scale || 0
  const logbook = tracker.kind === 'logbook'
  const head = logbook ? ['date', 'time', 'title', 'text'] : ['date', 'value', 'unit', 'note', 'auto', 'backfill']
  const rows = (entries || []).map((e) => {
    const v = e.value || {}
    if (logbook) {
      // Local wall-clock time, matching the date column (a local civil date)
      // and every timestamp shown in the app.
      const t = v.createdAt ? new Date(v.createdAt).toTimeString().slice(0, 8) : ''
      return [v.date, t, v.title || '', v.note || '']
    }
    return [v.date, fromStored(v.value || 0, scale), tracker.value?.unit || '', v.note || '', v.auto ? 'true' : '', v.backfill ? 'true' : '']
  })
  const csv = [head, ...rows].map((r) => r.map(csvCell).join(',')).join('\n')
  downloadFile(`${slug(tracker.value?.name)}.csv`, 'text/csv;charset=utf-8', csv)
}

// The raw records (tracker + entries) exactly as they live in the PDS.
export function exportTrackerJson(tracker, entries) {
  const doc = {
    exportedAt: new Date().toISOString(),
    tracker: { uri: tracker.uri, value: tracker.value },
    entries: (entries || []).map((e) => ({ rkey: e.rkey, value: e.value })),
  }
  downloadFile(`${slug(tracker.value?.name)}.json`, 'application/json', JSON.stringify(doc, null, 2))
}

// Everything the store holds, for a whole-account local backup.
export function exportAllJson(state) {
  const doc = {
    exportedAt: new Date().toISOString(),
    trackers: state.trackers,
    entriesByTracker: state.entriesByTracker,
    folders: state.folders,
    challenges: state.challenges,
    participations: state.participations,
    follows: state.follows,
    likes: state.likes,
    dashboards: state.dashboards,
    widgets: state.widgets,
    preferences: state.preferences,
  }
  downloadFile('tracker-data.json', 'application/json', JSON.stringify(doc, null, 2))
}
