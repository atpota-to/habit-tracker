import PageFrame from './PageFrame.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import { useClosePage } from '../hooks/useClosePage.js'
import { useLeveling } from '../hooks/useLeveling.js'
import { equipBadge } from '../state/trackerStore.js'
import { BADGES } from '../utils/leveling.js'
import { levelWords } from '../utils/profileView.js'

// LEVEL & ACHIEVEMENTS — MULTITRACK §H ("rows; the level as .mt-fig"): the
// page at /achievements, opened from the You tab's Achievements row, the
// Settings row and the level-up toast. Back returns to You.
//
// The level is the one big figure; the XP toward the next one is a flat ink
// line with the figures stated beside it. Every badge is a row — its name, the
// condition, and the word that equips it — so the locked ones read exactly as
// well as the earned ones (rule 5: nothing is hidden or gated). The XP
// breakdown is a run of rows underneath.
export default function AchievementsSheet() {
  const close = useClosePage('/profile')
  const { level, title, xp, progress, earnedIds, equippedBadge, sources } = useLeveling()
  const earned = new Set(earnedIds)
  const words = levelWords({ level, title, progress })

  const toggleEquip = (id) => equipBadge(equippedBadge === id ? '' : id)
  const ranked = sources.slice().sort((a, b) => b.xp - a.xp)

  return (
    <PageFrame title="Level & achievements" back="You" onClose={close}>
      <div className="mt-you-level">
        <div className="mt-fig">{level}</div>
        <div>
          <div className="mt-m">{title}</div>
          <div className="mt-meta mt-dim">{xp.toLocaleString()} XP in total</div>
        </div>
      </div>

      {words.span > 0 ? (
        <>
          <div
            className="mt-you-xp"
            role="progressbar"
            aria-valuemin={0}
            aria-valuemax={words.span}
            aria-valuenow={words.into}
            aria-valuetext={words.xp}
          >
            <span className="mt-you-xp-fill" style={{ width: `${words.pct}%` }} />
          </div>
          <div className="mt-note">{words.xp}</div>
        </>
      ) : null}

      <Section label="Badges" note={earned.size > 0 ? 'the equipped one shows beside your name' : undefined}>
        <Group>
          {BADGES.map((b) => {
            const has = earned.has(b.id)
            const equipped = equippedBadge === b.id
            return (
              <Row
                key={b.id}
                k={
                  <>
                    <span aria-hidden="true">{b.icon}</span> {b.name}
                  </>
                }
                v={b.desc}
                t={has ? (equipped ? 'Equipped' : 'Equip') : 'Locked'}
                on={equipped}
                onClick={has ? () => toggleEquip(b.id) : undefined}
                ariaLabel={
                  has
                    ? equipped
                      ? `${b.name}, equipped — tap to remove`
                      : `${b.name}, tap to equip`
                    : `${b.name}, locked`
                }
              />
            )
          })}
        </Group>
      </Section>

      {ranked.length > 0 ? (
        <Section label="How you earned it">
          <Group>
            {ranked.map((r) => (
              <Row key={r.key} k={`${r.label} ×${r.count.toLocaleString()}`} v={`+${r.xp.toLocaleString()} XP`} />
            ))}
          </Group>
        </Section>
      ) : null}
    </PageFrame>
  )
}
