import Sheet from './Sheet.jsx'
import Row, { Group } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import Chip from './grain/Chip.jsx'
import Progress from './grain/Progress.jsx'
import { useLeveling } from '../hooks/useLeveling.js'
import { equipBadge } from '../state/trackerStore.js'
import { BADGES } from '../utils/leveling.js'

// The user's progression home, as a sheet (opened from the Profile level row).
// Level + XP, an achievement gallery (earned badges are equippable as profile
// flair; locked ones state what to do), and where the XP came from.
//
// GRAIN: the level ring is gone — progress is a Progress bar and the XP numbers
// are stated in words underneath it. Badges are a flat bordered grid of chips;
// the breakdown is a run of 1-unit rows, not a <details> accordion (rule 5:
// nothing is gated or folded away).
export default function AchievementsSheet({ open, onClose }) {
  const { level, title, xp, progress, earnedIds, equippedBadge, sources } = useLeveling()
  const earned = new Set(earnedIds)

  const toggleEquip = (id) => equipBadge(equippedBadge === id ? '' : id)

  const locked = BADGES.filter((b) => !earned.has(b.id))
  const ranked = sources.slice().sort((a, b) => b.xp - a.xp)

  return (
    <Sheet open={open} onClose={onClose} title="Level &amp; achievements">
      <Section label="Level">
        <Group>
          <Row label={title} value={`Level ${level}`} tone="accent" />
          {/* Two rows, not four. The next level was named on three of them —
              "Toward Level 8 3%", "Total XP 2,120 XP", "To Level 8 680 XP" —
              for one gap. The bar carries where you are and the row underneath
              carries what's left. */}
          <Progress
            label={`Level ${level + 1} · ${xp.toLocaleString()} / ${(xp + progress.toNext).toLocaleString()} XP`}
            value={progress.into}
            max={progress.span}
          />
          <Row label="Still to go" value={`${progress.toNext.toLocaleString()} XP`} tone="quiet" />
        </Group>
      </Section>

      <Section label="Badges">
        <p className="g-lede g-mb-4">
          {earned.size > 0
            ? 'Tap an earned badge to wear it as flair beside your name.'
            : 'Log, follow and finish things to earn these.'}
        </p>
        <div className="g-cols-3">
          {BADGES.map((b) => {
            const has = earned.has(b.id)
            const equipped = equippedBadge === b.id
            return (
              <Chip
                key={b.id}
                selected={equipped}
                ghost={!has}
                disabled={!has}
                onClick={() => has && toggleEquip(b.id)}
                ariaLabel={has ? (equipped ? `${b.name}, equipped` : `${b.name}, tap to equip`) : `${b.name}, locked: ${b.desc}`}
                title={has ? (equipped ? 'Equipped, tap to remove' : 'Tap to equip as flair') : b.desc}
              >
                <span
                  style={{
                    display: 'flex',
                    flexDirection: 'column',
                    alignItems: 'center',
                    gap: 'var(--sp-2)',
                    width: '100%',
                    minWidth: 0,
                  }}
                >
                  <span aria-hidden="true">{b.icon}</span>
                  <span className="g-trunc" style={{ maxWidth: '100%' }}>
                    {b.name}
                  </span>
                </span>
              </Chip>
            )
          })}
        </div>
      </Section>

      {locked.length > 0 && (
        <Section label="How to earn the rest">
          <Group>
            {locked.map((b) => (
              <Row key={b.id} units={2} label={b.name} sub={b.desc} />
            ))}
          </Group>
        </Section>
      )}

      {ranked.length > 0 && (
        <Section label="How you earned it">
          <Group>
            {ranked.map((r) => (
              <Row key={r.key} label={`${r.label} ×${r.count.toLocaleString()}`} value={`+${r.xp.toLocaleString()}`} />
            ))}
          </Group>
        </Section>
      )}
    </Sheet>
  )
}
