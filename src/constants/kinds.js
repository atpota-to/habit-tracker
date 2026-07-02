// Per-kind presentation metadata. Colors reference --kind-* tokens so cards stay
// theme-correct. Icons are resolved in components/KindIcon.jsx.

export const KIND_META = {
  habit: {
    label: 'Habit',
    color: 'var(--kind-habit)',
    soft: 'var(--kind-habit-soft)',
    blurb: 'Yes/No each day',
  },
  target: {
    label: 'Target',
    color: 'var(--kind-target)',
    soft: 'var(--kind-target-soft)',
    blurb: 'Reach a value by a date',
  },
  average: {
    label: 'Average',
    color: 'var(--kind-average)',
    soft: 'var(--kind-average-soft)',
    blurb: 'Keep an average over time',
  },
  project: {
    label: 'Project',
    color: 'var(--kind-project)',
    soft: 'var(--kind-project-soft)',
    blurb: 'Milestones & checklist',
  },
  logbook: {
    label: 'Logbook',
    color: 'var(--kind-logbook)',
    soft: 'var(--kind-logbook-soft)',
    blurb: 'A running log of notes',
  },
}

export const KIND_ORDER = ['habit', 'target', 'average', 'project', 'logbook']

// Kinds whose datapoints are numeric per-day entry records (deterministic-rkey
// upsert). These are the kinds that can auto-track from a connected lexicon and
// bind to challenges. Logbooks append free-text pages; projects use milestones.
export const NUMERIC_ENTRY_KINDS = ['habit', 'target', 'average']

// Inline style that sets the card's --k / --k-soft custom properties.
export function kindStyle(kind) {
  const m = KIND_META[kind] || KIND_META.habit
  return { '--k': m.color, '--k-soft': m.soft }
}
