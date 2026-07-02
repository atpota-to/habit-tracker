// Persona-based starter trackers for onboarding.
//
// A new user picks one or more personas; we recommend a small set of ready-made
// trackers per persona that they can add individually or as a group (folder).
// Presets are referenced by id, so a preset shared across personas (e.g. Sleep,
// Water, Mood) is defined once and collapses to a single tracker when several
// matching personas are selected (see trackerStore.seedOnboarding).
//
// Each preset carries REAL (unscaled) numbers; buildPresetFields() converts them
// to the scaled-integer record shape createTracker() expects, mirroring
// CreateTrackerSheet.buildFields so seeded trackers behave exactly like
// hand-made ones. Numbers stay unscaled here so tweaking a preset's `scale`
// never corrupts its values.

import { toStored } from '../utils/scale.js'
import { generateRkey } from '../utils/tid.js'

const clampScale = (n) => Math.max(0, Math.min(6, Math.trunc(Number(n) || 0)))
const isoNow = () => new Date().toISOString()
const isoInDays = (days) => new Date(Date.now() + days * 86400000).toISOString()

// A preset -> a clean field set ready for createTracker(kind, fields).
// createTracker() supplies $type / visibility:'unlisted' / timestamps, so we
// only return the per-kind configuration.
export function buildPresetFields(p) {
  const base = { name: p.name }
  if (p.icon) base.icon = p.icon

  if (p.kind === 'habit') {
    const schedule = { type: p.schedule?.type || 'daily' }
    if (p.schedule?.target > 1) schedule.target = p.schedule.target
    if (p.schedule?.multiPerDay) {
      schedule.multiPerDay = true
      if (p.schedule.perDayMax >= 1) schedule.perDayMax = p.schedule.perDayMax
    }
    return { ...base, polarity: p.polarity || 'good', schedule }
  }

  if (p.kind === 'target') {
    const s = clampScale(p.scale)
    const fields = {
      ...base,
      startValue: toStored(p.startValue || 0, s),
      targetValue: toStored(p.targetValue || 0, s),
      direction: p.direction || 'increase',
      aggregation: p.aggregation || 'sum',
      scale: s,
      startDate: isoNow(),
    }
    if (p.unit) fields.unit = p.unit
    if (p.dueInDays) fields.targetDate = isoInDays(p.dueInDays)
    return fields
  }

  if (p.kind === 'average') {
    const s = clampScale(p.scale)
    const fields = {
      ...base,
      period: p.period || 'day',
      scope: p.scope || 'current',
      scale: s,
    }
    if (p.unit) fields.unit = p.unit
    if (p.period === 'rolling') fields.rollingWindowDays = p.rollingWindowDays || 7
    if (p.avgTarget != null) fields.target = toStored(p.avgTarget, s)
    return fields
  }

  if (p.kind === 'logbook') {
    const fields = { ...base }
    if (p.description) fields.description = p.description
    return fields
  }

  // project
  return {
    ...base,
    milestones: (p.milestones || []).map((title, i) => ({ id: generateRkey(), title, done: false, order: i })),
    startDate: isoNow(),
  }
}

// ---- preset catalog (id -> definition) ----
// Shared "essentials" (gen-*) are referenced by multiple personas so selecting,
// say, athlete + parent + student yields one Sleep tracker, not three.
const RAW_PRESETS = {
  // --- shared essentials ---
  'gen-water': { kind: 'average', name: 'Water', icon: '💧', unit: 'glasses', period: 'day', avgTarget: 8, blurb: 'Glasses of water a day' },
  'gen-sleep': { kind: 'average', name: 'Sleep', icon: '😴', unit: 'hrs', period: 'day', scale: 1, avgTarget: 8, blurb: 'Hours of sleep a night' },
  'gen-mood': { kind: 'average', name: 'Mood', icon: '🙂', unit: '/5', period: 'day', scope: 'current', blurb: 'Rate each day 1 to 5' },
  'gen-meditate': { kind: 'habit', name: 'Meditate', icon: '🧘', blurb: 'A few mindful minutes daily' },
  'gen-steps': { kind: 'average', name: 'Steps', icon: '👟', unit: 'steps', period: 'day', avgTarget: 8000, blurb: 'Daily step count' },

  // --- farmer ---
  'farmer-chores': { kind: 'habit', name: 'Morning livestock check', icon: '🐄', blurb: 'Daily rounds done' },
  'farmer-harvest': { kind: 'target', name: 'Harvest 500 kg', icon: '🧺', unit: 'kg', targetValue: 500, blurb: 'Weigh in each haul' },
  'farmer-rain': { kind: 'average', name: 'Rainfall', icon: '🌧️', unit: 'mm', period: 'day', scope: 'current', blurb: 'Log the gauge daily' },
  'farmer-planting': { kind: 'project', name: 'Spring planting', icon: '🌱', milestones: ['Prep the soil', 'Order seed', 'Plant the field', 'First irrigation', 'First sprouts'], blurb: 'Season kickoff checklist' },

  // --- gardener ---
  'gardener-log': { kind: 'logbook', name: 'Garden log', icon: '🌱', description: 'What went in the ground, what came up, what the weather did.', blurb: 'A running record of the garden' },
  'gardener-water': { kind: 'habit', name: 'Water the garden', icon: '🚿', blurb: 'Keep the beds watered' },
  'gardener-seedlings': { kind: 'target', name: 'Plant 50 seedlings', icon: '🌿', unit: 'seedlings', targetValue: 50, blurb: 'Count as you go' },
  'gardener-harvest': { kind: 'average', name: 'Daily harvest', icon: '🥕', unit: 'kg', scale: 1, period: 'day', blurb: 'Weigh what you pick' },
  'gardener-beds': { kind: 'project', name: 'Build raised beds', icon: '🪵', milestones: ['Design the layout', 'Buy lumber', 'Assemble frames', 'Fill with soil', 'Plant them out'], blurb: 'One-time build' },

  // --- writer ---
  'writer-log': { kind: 'logbook', name: 'Writing log', icon: '📓', description: 'What you worked on, ideas, snags — a page per session.', blurb: 'Notes from every session' },
  'writer-daily': { kind: 'habit', name: 'Write every day', icon: '✍️', blurb: "Don't break the chain" },
  'writer-words': { kind: 'target', name: 'Write 50,000 words', icon: '📝', unit: 'words', targetValue: 50000, blurb: 'Novel-length goal' },
  'writer-wpd': { kind: 'average', name: 'Words per day', icon: '📈', unit: 'words', period: 'day', avgTarget: 1000, blurb: 'Keep your pace up' },
  'writer-draft': { kind: 'project', name: 'Finish the first draft', icon: '📖', milestones: ['Outline', 'Act I', 'Act II', 'Act III', 'Type "The End"'], blurb: 'Draft milestones' },

  // --- artist ---
  'artist-sketch': { kind: 'habit', name: 'Sketch daily', icon: '✏️', blurb: 'A drawing a day' },
  'artist-sketchbook': { kind: 'target', name: 'Fill a sketchbook', icon: '📓', unit: 'pages', targetValue: 100, blurb: '100 pages to go' },
  'artist-hours': { kind: 'average', name: 'Studio hours', icon: '🖌️', unit: 'hrs', scale: 1, period: 'week', avgTarget: 10, blurb: 'Time at the easel weekly' },
  'artist-series': { kind: 'project', name: 'Finish a series', icon: '🖼️', milestones: ['Concept', 'Studies', 'Piece 1', 'Piece 2', 'Piece 3'], blurb: 'A body of work' },

  // --- engineer ---
  'engineer-log': { kind: 'logbook', name: 'Build log', icon: '🛠️', description: 'Decisions, progress, and dead ends — a running project journal.', blurb: 'A journal of the work' },
  'engineer-ship': { kind: 'habit', name: 'Ship something', icon: '🚀', blurb: 'Commit / push daily' },
  'engineer-problems': { kind: 'target', name: 'Solve 100 problems', icon: '🧩', unit: 'problems', targetValue: 100, blurb: 'Practice reps' },
  'engineer-focus': { kind: 'average', name: 'Focus hours', icon: '🎯', unit: 'hrs', scale: 1, period: 'day', avgTarget: 4, blurb: 'Deep-work time a day' },
  'engineer-side': { kind: 'project', name: 'Launch a side project', icon: '💡', milestones: ['Idea', 'Scope the MVP', 'Build it', 'Ship v1', 'Tell people'], blurb: '0 → launch' },

  // --- parent ---
  'parent-read': { kind: 'habit', name: 'Read to my kid', icon: '📚', blurb: 'Bedtime story' },
  'parent-dinner': { kind: 'habit', name: 'Family dinner', icon: '🍽️', blurb: 'Eat together' },
  'parent-outings': { kind: 'target', name: '12 family outings', icon: '🎡', unit: 'outings', targetValue: 12, dueInDays: 365, blurb: 'One a month' },
  'parent-party': { kind: 'project', name: 'Plan a birthday party', icon: '🎉', milestones: ['Guest list', 'Book the venue', 'Order the cake', 'Send invites', 'Decorate'], blurb: 'Party planning' },

  // --- athlete ---
  'athlete-workout': { kind: 'habit', name: 'Workout', icon: '💪', blurb: 'Move your body' },
  'athlete-run': { kind: 'target', name: 'Run 100 km this month', icon: '🏃', unit: 'km', targetValue: 100, scale: 1, dueInDays: 30, blurb: 'Log every run' },
  'athlete-rhr': { kind: 'average', name: 'Resting heart rate', icon: '❤️', unit: 'bpm', period: 'day', scope: 'current', blurb: 'Track recovery' },
  'athlete-race': { kind: 'project', name: 'Race training plan', icon: '🏅', milestones: ['Base building', 'Build phase', 'Peak week', 'Taper', 'Race day'], blurb: 'Peak for the day' },

  // --- student ---
  'student-study': { kind: 'habit', name: 'Study session', icon: '📖', blurb: 'Show up daily' },
  'student-books': { kind: 'target', name: 'Read 30 books this year', icon: '📚', unit: 'books', targetValue: 30, dueInDays: 365, blurb: 'Year-long goal' },
  'student-hours': { kind: 'average', name: 'Study hours per day', icon: '⏱️', unit: 'hrs', scale: 1, period: 'day', avgTarget: 3, blurb: 'Keep a steady pace' },
  'student-paper': { kind: 'project', name: 'Term paper', icon: '🧾', milestones: ['Pick a topic', 'Research', 'Outline', 'Draft', 'Final edit'], blurb: 'From topic to turn-in' },

  // --- musician ---
  'musician-practice': { kind: 'habit', name: 'Practice', icon: '🎸', blurb: 'Daily reps' },
  'musician-minutes': { kind: 'average', name: 'Practice minutes', icon: '⏲️', unit: 'min', period: 'day', avgTarget: 30, blurb: 'Minutes a day' },
  'musician-songs': { kind: 'target', name: 'Learn 12 songs', icon: '🎵', unit: 'songs', targetValue: 12, blurb: 'Grow your set' },
  'musician-ep': { kind: 'project', name: 'Record an EP', icon: '🎚️', milestones: ['Write the songs', 'Demo', 'Track', 'Mix', 'Master'], blurb: 'Studio to release' },

  // --- cook / homesteader ---
  'cook-home': { kind: 'habit', name: 'Cook at home', icon: '🍳', blurb: 'Skip the takeout' },
  'cook-recipes': { kind: 'target', name: 'Try 24 new recipes', icon: '🥘', unit: 'recipes', targetValue: 24, dueInDays: 365, blurb: 'Two a month' },
  'cook-grocery': { kind: 'average', name: 'Weekly grocery spend', icon: '🧾', unit: '$', period: 'week', scale: 2, blurb: 'Watch the budget' },
  'cook-preserve': { kind: 'project', name: 'Preserve the harvest', icon: '🫙', milestones: ['Plan', 'Buy jars', 'Can tomatoes', 'Make jam', 'Label & store'], blurb: 'Put food up' },

  // --- reader ---
  'reader-daily': { kind: 'habit', name: 'Read 20 minutes', icon: '📖', blurb: 'A little every day' },
  'reader-books': { kind: 'target', name: 'Read 24 books this year', icon: '📚', unit: 'books', targetValue: 24, dueInDays: 365, blurb: 'Two a month' },
  'reader-pages': { kind: 'average', name: 'Pages per day', icon: '📄', unit: 'pages', period: 'day', avgTarget: 30, blurb: 'Keep turning pages' },
}

// Freeze each preset with its own id baked in for convenient lookups.
export const PRESETS = Object.fromEntries(
  Object.entries(RAW_PRESETS).map(([id, p]) => [id, { id, ...p }]),
)

export function getPreset(id) {
  return PRESETS[id] || null
}

// ---- personas ----
// Ordered; each references preset ids (its own + shared essentials). The order
// of ids is the order shown in the review step.
export const PERSONAS = [
  { id: 'athlete', label: 'Athlete', emoji: '🏃', blurb: 'Training, runs & recovery', presetIds: ['athlete-workout', 'athlete-run', 'athlete-rhr', 'gen-sleep', 'athlete-race'] },
  { id: 'writer', label: 'Writer', emoji: '✍️', blurb: 'Daily words & drafts', presetIds: ['writer-daily', 'writer-log', 'writer-wpd', 'writer-words', 'writer-draft'] },
  { id: 'artist', label: 'Artist', emoji: '🎨', blurb: 'Practice & finished work', presetIds: ['artist-sketch', 'artist-hours', 'artist-sketchbook', 'artist-series', 'gen-mood'] },
  { id: 'engineer', label: 'Engineer', emoji: '🛠️', blurb: 'Shipping & deep work', presetIds: ['engineer-ship', 'engineer-log', 'engineer-focus', 'engineer-problems', 'engineer-side'] },
  { id: 'parent', label: 'Parent', emoji: '👶', blurb: 'Family rhythms', presetIds: ['parent-read', 'parent-dinner', 'parent-outings', 'gen-sleep', 'parent-party'] },
  { id: 'student', label: 'Student', emoji: '📚', blurb: 'Study & coursework', presetIds: ['student-study', 'student-hours', 'student-books', 'student-paper', 'gen-sleep'] },
  { id: 'gardener', label: 'Gardener', emoji: '🪴', blurb: 'Beds, seedlings & harvest', presetIds: ['gardener-log', 'gardener-water', 'gardener-seedlings', 'gardener-harvest', 'gardener-beds'] },
  { id: 'farmer', label: 'Farmer', emoji: '🌾', blurb: 'Land, animals & seasons', presetIds: ['farmer-chores', 'farmer-harvest', 'farmer-rain', 'farmer-planting', 'gen-water'] },
  { id: 'cook', label: 'Cook / homesteader', emoji: '🍳', blurb: 'Home cooking & putting food up', presetIds: ['cook-home', 'cook-recipes', 'cook-grocery', 'cook-preserve', 'gen-water'] },
  { id: 'musician', label: 'Musician', emoji: '🎸', blurb: 'Practice & recording', presetIds: ['musician-practice', 'musician-minutes', 'musician-songs', 'musician-ep'] },
  { id: 'reader', label: 'Reader', emoji: '📖', blurb: 'A steady reading habit', presetIds: ['reader-daily', 'reader-pages', 'reader-books', 'gen-mood'] },
]

export function getPersona(id) {
  return PERSONAS.find((p) => p.id === id) || null
}

// A lightweight "not sure yet" starter set surfaced on the persona step so a
// user who skips personas can still leave with a useful handful of trackers.
export const ESSENTIALS = {
  id: 'essentials',
  label: 'Essentials',
  emoji: '✨',
  blurb: 'A simple starter set',
  presetIds: ['gen-water', 'gen-sleep', 'gen-mood', 'gen-meditate', 'gen-steps'],
}
