// Level words: the reading a level card and a profile head print.
//
// PURE. Salvaged from the legacy `profileView.levelWords` (data-map §7.1) with
// its behaviour unchanged; `left` and `toNext` are added for the Concept D
// level card ("340 XP to 10", spec §5 `LevelCard`, artboard D16). The level,
// title and progress come from `utils/leveling.js` (`deriveLeveling` or
// `levelingFromXp`); nothing here derives XP.

/**
 * `{ level, title, progress: { into, span } }` (the `deriveLeveling` shape) →
 *
 * - `head`: "7 · Committed" (or "7" without a title);
 * - `xp`: "240 of 700 XP to level 8", '' when there is no next level;
 * - `toNext`: "460 XP to 8", '' when there is no next level;
 * - `pct`: 0..100, rounded, for a progress bar;
 * - `into`, `span`, `left`: the raw figures.
 */
export function levelWords({ level, title, progress } = {}) {
  const into = Number(progress?.into ?? 0)
  const span = Number(progress?.span ?? 0)
  const left = span > 0 ? Math.max(0, span - into) : 0
  return {
    head: title ? `${level} · ${title}` : String(level),
    xp: span > 0 ? `${into.toLocaleString()} of ${span.toLocaleString()} XP to level ${level + 1}` : '',
    toNext: span > 0 ? `${left.toLocaleString()} XP to ${level + 1}` : '',
    pct: span > 0 ? Math.max(0, Math.min(100, Math.round((into / span) * 100))) : 0,
    into,
    span,
    left,
  }
}
