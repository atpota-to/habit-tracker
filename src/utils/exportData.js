// Client-side data export. Your records already live in your own PDS — these
// helpers just serialize what the store holds into a local download.

import { fromStored } from './scale.js'
import { substrateOf } from '../constants/kinds.js'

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

// Local wall-clock time (HH:MM:SS) from an ISO timestamp, matching the date
// column (a local civil date) and every timestamp shown in the app.
const localTime = (iso) => (iso ? new Date(iso).toTimeString().slice(0, 8) : '')

// One CSV per tracker, columns shaped by substrate: Number is one row/day of
// real (unscaled) values; Time is one row per session (whole seconds, scale 0
// by definition — no unscaling); List is a text timeline; Dataset spreads its
// fields into dynamic columns (each unscaled by its own field scale); Project
// lists its milestones (there are no entries — the milestones ARE the data).
export function exportTrackerCsv(tracker, entries) {
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  let head
  let rows

  if (substrate === 'time') {
    head = ['date', 'startedAt', 'endedAt', 'durationSeconds', 'category', 'note']
    rows = (entries || []).map((e) => {
      const ev = e.value || {}
      return [ev.date, ev.startedAt || ev.createdAt || '', ev.endedAt || '', ev.value ?? '', ev.choice || '', ev.note || '']
    })
  } else if (substrate === 'list') {
    head = ['date', 'time', 'title', 'text', 'choice']
    rows = (entries || []).map((e) => {
      const ev = e.value || {}
      return [ev.date, localTime(ev.createdAt), ev.title || '', ev.note || '', ev.choice || '']
    })
  } else if (substrate === 'dataset') {
    const fields = v.fields || []
    const keys = fields.map((f) => f.key)
    const scaleByKey = Object.fromEntries(fields.map((f) => [f.key, f.scale || 0]))
    head = ['date', 'time', ...keys, 'note']
    rows = (entries || []).map((e) => {
      const ev = e.value || {}
      const byKey = Object.fromEntries((ev.fields || []).map((fv) => [fv.key, fv]))
      const cells = keys.map((k) => {
        const fv = byKey[k]
        if (!fv) return ''
        if (fv.value != null) return fromStored(fv.value, scaleByKey[k] || 0)
        return fv.text ?? fv.choice ?? ''
      })
      return [ev.date, localTime(ev.createdAt), ...cells, ev.note || '']
    })
  } else if (substrate === 'project') {
    head = ['title', 'done', 'linkedTrackerUri']
    rows = (v.milestones || []).map((m) => [m.title || '', m.done ? 'true' : '', m.trackerUri || ''])
  } else {
    // number
    const scale = v.scale || 0
    head = ['date', 'value', 'unit', 'note', 'auto', 'backfill']
    rows = (entries || []).map((e) => {
      const ev = e.value || {}
      return [ev.date, fromStored(ev.value || 0, scale), v.unit || '', ev.note || '', ev.auto ? 'true' : '', ev.backfill ? 'true' : '']
    })
  }

  const csv = [head, ...rows].map((r) => r.map(csvCell).join(',')).join('\n')
  downloadFile(`${slug(v.name)}.csv`, 'text/csv;charset=utf-8', csv)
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
    // The check-in setup singleton and every occurrence record. This device's
    // times, windows and Later aren't account data and stay out of it.
    checkins: state.checkins,
    checkinRecords: state.checkinRecords,
  }
  downloadFile('tracker-data.json', 'application/json', JSON.stringify(doc, null, 2))
}
