# Soft Futures: three redesign directions

Concept exploration for a new visual identity, brief: memorable, soft,
approachable; the opposite temperature of the Observatory (glass, midnight,
mono, gold). Rendered boards live in `soft-futures-concepts.html` (open in a
browser; everything is CSS/SVG with embedded latin font subsets, no network).

## The directions

1. **Keepsake** (textile). Days as cloth: logs are stitches, streaks are
   unbroken thread, the year binds into a quilt. Progress rings become
   embroidery hoops; primary actions are four-hole sewing buttons; a missed
   day is a "dropped stitch" that stays mendable for 72 hours. Palette: linen
   `#F6EEDF`, ink `#4A3B36`, wool accents rose/marigold/sage/cornflower/
   terracotta. Faces: Fraunces + a stitch-count mono.

2. **Meadow** (landscape). The anti-dashboard: no cards on home, trackers are
   plants on a hillside, logging is watering (hold to pour), a neglected habit
   closes into a bud instead of wilting. Charts are vines on a trellis; stats
   are seed packets; finished goals are cut into a vase (the trophy view).
   Builds on the existing living-sky system as the light source.

3. **Boop** (toy). Every number is a physical object: counters are abacus
   beads you flick, quantities are goo filling a jar, toggles are jelly
   buttons that stay squished all day. Streaks are a caterpillar; the year is
   a gumball machine. Candy palette on `#FFF3E6`/lilac, Baloo 2, lowercase.

## Cross-cutting patterns (component-sized, theme-independent)

- Mend, don't break: 72-hour repair window for a missed day.
- Log with your hands: gesture inputs (pull / flick / pour), no forms on the
  hot path.
- Same numbers, three voices: chart renderers as skins over
  `utils/analytics.js`.
- Garlands, not flames: streaks with rest days woven in as leaves.
- Trophies you can hold: vase / bound quilt patch / gumball jar.
- Kind words: kept / rested / mended / resting as the only status verbs.

## Recommendation

Keepsake as the identity (unclaimed metaphor, buildable in CSS/SVG on the
existing `--color-*` token system). Boop's bead/goo/squish controls ship as
input-method skins inside it (the substrate x input-method split already
supports this). Meadow arrives one screen at a time: vase first (trophies),
hillside as the year-in-review moment.

Fonts used on the boards: Fraunces, Nunito, Baloo 2, Caveat (latin subsets,
128 KB total, self-hostable). All mockup data is fictional.
