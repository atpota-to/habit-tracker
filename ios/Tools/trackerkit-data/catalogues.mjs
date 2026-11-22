// The two catalogues TrackerKit ships as resources (05 §3.1, §4.2 step 0),
// and what the JS makes of every onboarding preset, for the tests.

// The moment 05 §2.33.4 and §5.13.1 pin: Sunday 18 October 2026, 20:20 London.
const PINNED = [2026, 9, 18, 20, 20]

export default function register({ resource, fixture, load, LONDON }) {
  // Resources/emojis.json: EMOJI_CATEGORIES as the module holds it (nine
  // categories in order, each entry [emoji, 'space separated keywords']) and
  // SUGGESTED_EMOJIS. ALL_EMOJIS is derived when Swift loads it (05 §2.26.1).
  resource(
    'emojis',
    async () => {
      const { EMOJI_CATEGORIES, SUGGESTED_EMOJIS } = await load('src/constants/emojis.js')
      return { categories: EMOJI_CATEGORIES, suggested: SUGGESTED_EMOJIS }
    },
    { depth: 4 },
  )

  // Resources/onboarding-presets.json: PRESETS by id with the colour baked in
  // (figures REAL, as the catalogue holds them), `order` because a JSON
  // object's key order is lost in a Swift dictionary, PERSONAS and ESSENTIALS.
  resource(
    'onboarding-presets',
    async () => {
      const { PRESETS, PERSONAS, ESSENTIALS } = await load('src/constants/onboardingPresets.js')
      return { order: Object.keys(PRESETS), presets: PRESETS, personas: PERSONAS, essentials: ESSENTIALS }
    },
    { depth: 2 },
  )

  // Fixtures/preset-fields.json: for every preset, in catalogue order, its
  // shape word, the fields presetFields writes at the pinned moment and the
  // glyph a tracker with those fields wears (05 §2.33.4, §5.2, §5.13.5). The
  // ids generateRkey gives a step and a quick pick are random, so they are
  // left out; a test strips them from the Swift side too.
  fixture(
    'preset-fields',
    async () => {
      const { PRESETS } = await load('src/constants/onboardingPresets.js')
      const { presetFields } = await load('src/utils/trackerDraft.js')
      const { shapeOf } = await load('src/utils/presetShape.js')
      const { glyphNameFor } = await load('src/utils/trackerGlyph.js')
      const now = new Date(...PINNED)
      const withoutIds = (rows) => rows.map(({ id, ...row }) => row)
      return {
        zone: LONDON,
        now,
        presets: Object.values(PRESETS).map((p) => {
          const fields = presetFields(p, { now })
          if (fields.milestones) fields.milestones = withoutIds(fields.milestones)
          if (fields.presets) fields.presets = withoutIds(fields.presets)
          return { id: p.id, substrate: p.substrate, shape: shapeOf(p), glyph: glyphNameFor({ substrate: p.substrate, value: fields }), fields }
        }),
      }
    },
    { zone: LONDON, depth: 2 },
  )
}
