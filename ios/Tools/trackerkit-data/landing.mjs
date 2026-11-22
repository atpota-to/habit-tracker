// F-welcome (05 §5.0, §5.13.6): the landing's sample week as
// landingSample.js#buildLandingWeek builds it at check-welcome's four moments.

// check-welcome's MOMENTS: label, then the local Date fields.
const MOMENTS = [
  ['Sun 20:20', [2026, 9, 18, 20, 20]],
  ['Mon 06:30', [2026, 9, 19, 6, 30]],
  ['Wed 13:00', [2026, 9, 21, 13, 0]],
  ['Sat 23:59', [2026, 9, 24, 23, 59]],
]

export default function register({ fixture, load, LONDON }) {
  fixture(
    'landing-weeks-london',
    async () => {
      const { buildLandingWeek } = await load('src/utils/landingSample.js')
      return {
        zone: LONDON,
        moments: MOMENTS.map(([label, fields]) => {
          const now = new Date(...fields)
          return { label, now, week: buildLandingWeek(now) }
        }),
      }
    },
    { zone: LONDON, depth: 6 },
  )
}
