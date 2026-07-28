import {
  Hash,
  ListChecks,
  Table2,
  NotebookPen,
  ToggleLeft,
  Plus,
  Ruler,
  Star,
  Clock,
  Tags,
  PenLine,
  Trophy,
} from 'lucide-react'
import { INPUT_METHOD_META } from '../constants/kinds.js'

// Substrate + input-method icon resolver.
//
// GRAIN: the icon is INK. There is no per-substrate colour, no tint, no fill —
// substrates are told apart by name and shape (docs/grain.md §G). This component
// returns a bare lucide icon that inherits `currentColor` from its row.
//
// Three ways to select an icon (checked in order):
//   1. `name`        — a lucide icon-name STRING (the values kinds.js uses in
//                      INPUT_METHOD_META / PRESET_CATALOG, e.g. "ToggleLeft").
//   2. `inputMethod` — resolved to its lucide name via INPUT_METHOD_META.
//   3. `substrate`   — the base per-substrate glyph (number/time/list/dataset/
//                      game/project). `kind` is a tolerant alias.
//
// Pass `overlay` together with a `substrate` + `inputMethod` to composite the
// input-method glyph as a small badge over the substrate base icon.

const ICONS = {
  Hash,
  ListChecks,
  Table2,
  NotebookPen,
  ToggleLeft,
  Plus,
  Ruler,
  Star,
  Clock,
  Tags,
  PenLine,
  Trophy,
}

const SUBSTRATE_MAP = {
  number: Hash,
  time: Clock,
  list: NotebookPen,
  dataset: Table2,
  game: Trophy,
  project: ListChecks,
}

const FALLBACK = Hash

function resolve({ substrate, kind, inputMethod, name }) {
  const sub = substrate ?? kind
  if (name && ICONS[name]) return ICONS[name]
  if (inputMethod) {
    const iconName = INPUT_METHOD_META[inputMethod]?.icon
    if (iconName && ICONS[iconName]) return ICONS[iconName]
  }
  return SUBSTRATE_MAP[sub] || FALLBACK
}

export default function SubstrateIcon({
  substrate,
  kind,
  inputMethod,
  name,
  overlay = false,
  size = 18,
  strokeWidth = 2,
  ...rest
}) {
  const sub = substrate ?? kind

  // Composite: substrate base with a small input-method badge in the corner.
  // Geometry-only inline styles (docs/grain.md §0.2) — no colour, no border.
  if (overlay && sub != null && inputMethod) {
    const Base = SUBSTRATE_MAP[sub] || FALLBACK
    const Badge = resolve({ inputMethod })
    return (
      <span style={{ position: 'relative', display: 'inline-flex' }} {...rest}>
        <Base size={size} strokeWidth={strokeWidth} />
        <Badge
          size={Math.round(size * 0.6)}
          strokeWidth={strokeWidth}
          style={{ position: 'absolute', right: -3, bottom: -3 }}
          aria-hidden="true"
        />
      </span>
    )
  }

  const Icon = resolve({ substrate, kind, inputMethod, name })
  return <Icon size={size} strokeWidth={strokeWidth} {...rest} />
}
