// The icon a tracker's card, queue row and summary row lead with. A tracker
// stores an emoji (`icon`), which the new UI doesn't draw; the artboards draw
// line glyphs from ui/icons.jsx. So: the emoji or the name picks a glyph when
// one fits ("Run", 🏃 → run), else the card kind does (a rating, an amount).
import { Icons } from '../../ui'

const BY_EMOJI = {
  '💧': 'water',
  '🥤': 'water',
  '🏃': 'run',
  '🏃‍♀️': 'run',
  '🏃‍♂️': 'run',
  '🙂': 'mood',
  '😊': 'mood',
  '😀': 'mood',
  '🤸': 'stretch',
  '🧎': 'stretch',
  '🏋️': 'strength',
  '🏋': 'strength',
  '💪': 'strength',
  '🌱': 'garden',
  '🪴': 'garden',
  '🌻': 'garden',
  '📖': 'book',
  '📚': 'book',
  '🧘': 'meditate',
  '⚖️': 'weight',
  '⚖': 'weight',
  '😴': 'sleep',
  '🛌': 'sleep',
  '🏆': 'trophy',
}

const BY_WORD = [
  [/\b(run|running|jog)/i, 'run'],
  [/\b(water|drink|hydrat)/i, 'water'],
  [/\b(mood|feel)/i, 'mood'],
  [/\b(stretch|yoga|mobility)/i, 'stretch'],
  [/\b(strength|lift|gym|workout|weights)\b/i, 'strength'],
  [/\b(garden|plant)/i, 'garden'],
  [/\b(read|book)/i, 'book'],
  [/\b(meditat|mindful|breath)/i, 'meditate'],
  [/\b(weigh)/i, 'weight'],
  [/\b(sleep|bed)/i, 'sleep'],
]

const BY_KIND = {
  rating: 'rating',
  amount: 'amount',
  count: 'count',
  yesno: 'yesNo',
  note: 'notes',
  choice: 'notes',
  workout: 'form',
  time: 'time',
  game: 'trophy',
  project: 'project',
}

/** The glyph name for a tracker (a key of Icons). */
export function glyphName(tracker, kind) {
  const emoji = String(tracker?.value?.icon || '').trim()
  if (emoji && BY_EMOJI[emoji]) return BY_EMOJI[emoji]
  const name = String(tracker?.value?.name || '')
  for (const [re, glyph] of BY_WORD) if (re.test(name)) return glyph
  return BY_KIND[kind] || 'amount'
}

/** The glyph element for a tracker. */
export function TrackerGlyph({ tracker, kind, size = 22 }) {
  const G = Icons[glyphName(tracker, kind)] || Icons.amount
  return <G size={size} />
}

export default TrackerGlyph
