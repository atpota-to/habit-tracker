import Row, { Group, Section } from '../mt/Row.jsx'

// Plain-language explainer for how the app stores data on the AT Protocol
// ("the Atmosphere" — the open network that also runs Bluesky), plus an honest
// three-tier privacy explanation. Used as an onboarding step and, inside a
// sheet, on the sign-in page. Pure presentational — no state, no fetching.
//
// MULTITRACK: rows. The flow is four rows in the order the data actually
// moves, and each visibility tier is a row whose note carries the whole
// sentence — the honesty IS the feature, so nothing here is truncated (§I).

const LAYERS = [
  ['You', 'log and manage your tracks'],
  ['This app', 'reads and writes for you'],
  ['Your PDS', 'where your data lives'],
  ['The Atmosphere', 'other apps read the public parts'],
]

// The "Default" tag belongs to Unlisted, not Public: createTracker() writes
// visibility:'unlisted' and the wizard's draft starts there.
const TIERS = [
  {
    id: 'public',
    label: 'Public',
    value: 'On the feed and your profile',
    note: 'Anyone can find it on the global feed and on your profile. Good for accountability with friends.',
  },
  {
    id: 'unlisted',
    label: 'Unlisted',
    value: 'Off the feed and your profile',
    tag: 'Default',
    note: 'Hidden from this app’s feed and profiles. It still saves to your public PDS, so anyone who looks can read it. This hides a track; it does not encrypt it.',
  },
  {
    id: 'private',
    label: 'Private',
    value: 'Only people you allow',
    tag: 'Coming soon',
    note: 'Data only you, and people you allow, can read. Not built yet.',
  },
]

const FLOW_DESC =
  'You interact through this app, which reads and writes to your own personal data server (PDS) where your data lives; the Atmosphere is a separate layer where friends, feeds, and other apps read the public parts.'

export default function AtmosphereExplainer() {
  return (
    <>
      <p className="mt-copy mt-dim">
        Your tracks save to your own account on the Atmosphere, the open network that also runs Bluesky. They
        live in your own personal data server (PDS), on a host you pick, not inside this app. Change apps or
        hosts later and your data comes with you.
      </p>

      <Section label="Where your data goes">
        <Group role="img" aria-label={FLOW_DESC}>
          {LAYERS.map(([k, v]) => (
            <Row key={k} k={k} v={v} />
          ))}
        </Group>
      </Section>

      <Section label="Who can see it">
        <Group>
          {TIERS.map((t) => (
            <Row key={t.id} k={t.label} v={t.value} t={t.tag} note={t.note} />
          ))}
        </Group>
        <div className="mt-note">
          New tracks start unlisted. You set this per track, and can change it at any time.
        </div>
      </Section>
    </>
  )
}
