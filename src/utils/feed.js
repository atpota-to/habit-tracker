// Flatten a user's tracker entries + project milestone completions into a
// day-grouped activity timeline. Shared by the Feed and Profile views.

export function buildFeed(trackers, entriesByTracker) {
  const byUri = Object.fromEntries(trackers.map((t) => [t.uri, t]))
  const items = []

  for (const [uri, list] of Object.entries(entriesByTracker)) {
    const t = byUri[uri]
    if (!t) continue
    for (const e of list || []) {
      const ev = e.value || {}
      if (!ev.date) continue
      if (ev.backfill) continue // imported history — keep it out of the activity timeline
      items.push({
        // rkey (not date) keys the id: logbook trackers log many entries per day.
        id: `${uri}-${e.rkey || ev.date}`,
        type: 'entry',
        uri,
        rkey: e.rkey,
        kind: t.kind,
        icon: t.value?.icon || '',
        name: t.value?.name || 'Untitled',
        date: ev.date,
        createdAt: ev.createdAt || `${ev.date}T12:00:00`,
        value: ev.value,
        title: ev.title || '',
        note: ev.note || '',
        images: ev.images || [],
        scale: t.value?.scale || 0,
        unit: t.value?.unit || '',
      })
    }
  }

  for (const t of trackers) {
    if (t.kind !== 'project') continue
    for (const m of t.value?.milestones || []) {
      if (m.done && m.doneAt) {
        items.push({
          id: `${t.uri}-ms-${m.id}`,
          type: 'milestone',
          uri: t.uri,
          milestoneId: m.id,
          kind: 'project',
          icon: t.value?.icon || '',
          name: t.value?.name || 'Untitled',
          date: m.doneAt.slice(0, 10),
          createdAt: m.doneAt,
          title: m.title,
        })
      }
    }
  }

  items.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)))
  const groups = []
  const map = {}
  for (const it of items) {
    if (!map[it.date]) {
      map[it.date] = { date: it.date, items: [] }
      groups.push(map[it.date])
    }
    map[it.date].items.push(it)
  }
  groups.sort((a, b) => b.date.localeCompare(a.date))
  return groups
}
