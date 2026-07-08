import { Fragment } from 'react'
import { User, AppWindow, Database, Globe, Eye, EyeOff, Lock } from 'lucide-react'

// Plain-language explainer for how the app stores data on the AT Protocol
// ("the Atmosphere"), plus an honest three-tier privacy visual. Reused as a full
// onboarding step and, collapsed, on the sign-in page. Pure presentational — no
// state, no data fetching.

// Where the app sits in the AT Protocol flow: you interact through this app —
// a client that reads & writes on your behalf — into your own PDS (personal
// data server), where your data actually lives. The Atmosphere is a separate
// downstream layer that reads the public parts of your PDS (this app is just
// one of many apps that can).
const LAYERS = [
  { id: 'you', Icon: User, label: 'You', sub: 'log and manage your trackers' },
  { id: 'app', Icon: AppWindow, label: 'This app', sub: 'the interface — reads & writes on your behalf' },
  { id: 'repo', Icon: Database, label: 'Your PDS', sub: 'personal data server — where your data lives, on a host you pick', strong: true },
  { id: 'net', Icon: Globe, label: 'The Atmosphere', sub: 'friends, feeds & other apps read the public parts', branch: true },
]

const TIERS = [
  {
    id: 'public',
    Icon: Eye,
    label: 'Public',
    tag: 'Default',
    blurb: 'Anyone can find it on the global feed and your profile. Good for accountability with friends.',
  },
  {
    id: 'unlisted',
    Icon: EyeOff,
    label: 'Unlisted',
    blurb:
      'Hidden from this app’s feed and profiles. It still saves to your public PDS, so anyone who looks can read it. This hides a tracker; it does not encrypt it.',
  },
  {
    id: 'private',
    Icon: Lock,
    label: 'Private',
    tag: 'Coming soon',
    muted: true,
    blurb: 'Data only you, and people you allow, can read. Not built yet.',
  },
]

export default function AtmosphereExplainer() {
  return (
    <div className="atm">
      <p className="atm-lead">
        Your trackers save to <strong>your own account on the Atmosphere</strong>, the open
        network that also runs Bluesky. They live in your own personal data server (PDS) on a
        host you pick, not inside this app. Change apps or hosts later and your data comes with you.
      </p>

      {/* layered data-flow: you -> this app (interface) -> your PDS (your data)
          -> the Atmosphere (a separate downstream layer of feeds & apps) */}
      <div
        className="atm-flow"
        role="img"
        aria-label="You interact through this app, which reads and writes to your own personal data server (PDS) where your data lives; the Atmosphere is a separate layer where friends, feeds, and other apps read the public parts."
      >
        {LAYERS.map(({ id, Icon, label, sub, strong, branch }, i) => (
          <Fragment key={id}>
            {i > 0 && (
              <span
                className={`atm-flow-link${branch ? ' atm-flow-link-branch' : ''}`}
                aria-hidden="true"
              />
            )}
            <div
              className={`atm-layer${strong ? ' atm-layer-strong' : ''}${branch ? ' atm-layer-net' : ''}`}
            >
              <span className="atm-layer-icon"><Icon size={19} strokeWidth={2} /></span>
              <span className="atm-layer-text">
                <span className="atm-layer-label">{label}</span>
                <span className="atm-layer-sub">{sub}</span>
              </span>
            </div>
          </Fragment>
        ))}
      </div>

      <div className="atm-tiers">
        <div className="atm-tiers-head">Who can see it?</div>
        <ul className="atm-tier-list">
          {TIERS.map(({ id, Icon, label, tag, blurb, muted }) => (
            <li key={id} className={`atm-tier atm-tier-${id}${muted ? ' atm-tier-muted' : ''}`}>
              <span className="atm-tier-icon"><Icon size={17} strokeWidth={2} /></span>
              <div className="atm-tier-body">
                <span className="atm-tier-label">
                  {label}
                  {tag && <span className="atm-tier-tag">{tag}</span>}
                </span>
                <span className="atm-tier-blurb">{blurb}</span>
              </div>
            </li>
          ))}
        </ul>
        <p className="atm-note">
          You set this per tracker, and can change it anytime.
        </p>
      </div>
    </div>
  )
}
