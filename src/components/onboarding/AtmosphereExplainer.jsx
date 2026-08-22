import Section from '../grain/Section.jsx'
import Badge from '../grain/Badge.jsx'

// Plain-language explainer for how the app stores data on the AT Protocol
// ("the Atmosphere" — the open network, not the retired sky), plus an honest
// three-tier privacy explanation. Reused as a full onboarding step and, inside a
// disclosure, on the sign-in page. Pure presentational — no state, no fetching.
//
// In Grain the diagram is flat hairline-separated lines, not an illustration:
// each layer is one entry, in order, so the flow reads top to bottom the way the
// data actually moves. The copy is never truncated — the honesty IS the feature.

// Where the app sits in the AT Protocol flow: you interact through this app —
// a client that reads & writes on your behalf — into your own PDS (personal
// data server), where your data actually lives. The Atmosphere is a separate
// downstream layer that reads the public parts of your PDS (this app is just
// one of many apps that can).
// The 01–04 ordinals that used to sit on the right of each line are gone: they
// restated the order the rows were already in, in the retired instrument voice.
const LAYERS = [
  { id: 'you', label: 'You', sub: 'log and manage your trackers' },
  { id: 'app', label: 'This app', sub: 'the interface — reads & writes on your behalf' },
  {
    id: 'repo',
    label: 'Your PDS',
    sub: 'personal data server — where your data lives, on a host you pick',
  },
  { id: 'net', label: 'The Atmosphere', sub: 'friends, feeds & other apps read the public parts' },
]

// The "Default" tag belongs to Unlisted, not Public: createTracker() writes
// visibility:'unlisted' and the create sheet's draft starts there. Tagging
// Public as the default made the app's first privacy statement untrue.
const TIERS = [
  {
    id: 'public',
    label: 'Public',
    blurb: 'Anyone can find it on the global feed and your profile. Good for accountability with friends.',
  },
  {
    id: 'unlisted',
    label: 'Unlisted',
    tag: 'Default',
    blurb:
      'Hidden from this app’s feed and profiles. It still saves to your public PDS, so anyone who looks can read it. This hides a tracker; it does not encrypt it.',
  },
  {
    id: 'private',
    label: 'Private',
    tag: 'Coming soon',
    blurb: 'Data only you, and people you allow, can read. Not built yet.',
  },
]

const FLOW_DESC =
  'You interact through this app, which reads and writes to your own personal data server (PDS) where your data lives; the Atmosphere is a separate layer where friends, feeds, and other apps read the public parts.'

// One block: a heading line with an optional badge, then the sentence in full
// underneath. Hairlines separate entries only — the FIRST entry sits under the
// section head's own rule, which already closes the head (a leading hairline
// here drew two rules 14px apart framing blank paper).
function Line({ heading, badge, first = false, children }) {
  return (
    <>
      {!first && <div className="g-hr g-mt-4" />}
      <div className="g-spread g-mt-3">
        <span className="g-h3">{heading}</span>
        {badge}
      </div>
      <p className="g-lede g-mt-1">{children}</p>
    </>
  )
}

export default function AtmosphereExplainer() {
  return (
    <>
      <p className="g-lede">
        Your trackers save to <b>your own account on the Atmosphere</b>, the open network that also runs Bluesky.
        They live in your own personal data server (PDS) on a host you pick, not inside this app. Change apps or
        hosts later and your data comes with you.
      </p>

      <Section label="Where your data goes">
        <div role="img" aria-label={FLOW_DESC}>
          {LAYERS.map((l, i) => (
            <Line key={l.id} heading={l.label} first={i === 0}>
              {l.sub}
            </Line>
          ))}
        </div>
      </Section>

      <Section label="Who can see it?">
        {TIERS.map((t, i) => (
          <Line key={t.id} heading={t.label} badge={t.tag ? <Badge>{t.tag}</Badge> : null} first={i === 0}>
            {t.blurb}
          </Line>
        ))}
        <div className="g-hr g-mt-4" />
        <p className="g-lede g-mt-3">
          New trackers start Unlisted. You set this per tracker, and can change it anytime.
        </p>
      </Section>
    </>
  )
}
