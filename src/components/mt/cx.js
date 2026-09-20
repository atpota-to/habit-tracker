/**
 * cx — join class names, dropping falsy ones. `className` is always appended
 * last so a caller can override.
 *
 * Multitrack's replacement for `utils/grain.js#cx` (docs/multitrack.md §0.2).
 * Every primitive in this folder uses it; nothing else lives in this file.
 *
 *   cx('mt-row', press && 'mt-row--press', className)
 */
export function cx(...parts) {
  return parts.filter(Boolean).join(' ')
}

export default cx
