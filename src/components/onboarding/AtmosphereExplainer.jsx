import { User, Database, Globe, Eye, EyeOff, Lock } from 'lucide-react'

// Plain-language explainer for how the app stores data on the AT Protocol
// ("the Atmosphere"), plus an honest three-tier privacy visual. Reused as a full
// onboarding step and, collapsed, on the sign-in page. Pure presentational — no
// state, no data fetching.

const TIERS = [
  {
    id: 'public',
    Icon: Eye,
    label: 'Public',
    tag: 'Default',
    blurb: 'Shows up on the global feed and your public profile — good for accountability and cheering each other on.',
  },
  {
    id: 'unlisted',
    Icon: EyeOff,
    label: 'Unlisted',
    blurb:
      'Kept off this app’s feed and public profile. It’s still saved in your public repo and readable by anyone who looks — a discretion setting, not encryption.',
  },
  {
    id: 'private',
    Icon: Lock,
    label: 'Private',
    tag: 'Coming soon',
    muted: true,
    blurb: 'Truly private, permissioned data that only you (and people you allow) can read. We’re building it.',
  },
]

export default function AtmosphereExplainer() {
  return (
    <div className="atm">
      <p className="atm-lead">
        Your trackers are saved to <strong>your own account on the Atmosphere</strong> — the
        open network behind Bluesky. Not locked inside this app: it’s your data, in your
        repo, on a host you chose. Switch apps or hosts anytime and it comes with you.
      </p>

      {/* data-flow diagram: you -> your repo -> the network */}
      <div className="atm-flow" role="img" aria-label="Your data lives in your own repo and flows out to the network on your terms">
        <div className="atm-node">
          <span className="atm-node-icon"><User size={20} strokeWidth={2} /></span>
          <span className="atm-node-label">You</span>
        </div>
        <span className="atm-flow-line" aria-hidden="true" />
        <div className="atm-node atm-node-strong">
          <span className="atm-node-icon"><Database size={20} strokeWidth={2} /></span>
          <span className="atm-node-label">Your repo</span>
          <span className="atm-node-sub">on your host</span>
        </div>
        <span className="atm-flow-line" aria-hidden="true" />
        <div className="atm-node">
          <span className="atm-node-icon"><Globe size={20} strokeWidth={2} /></span>
          <span className="atm-node-label">The Atmosphere</span>
          <span className="atm-node-sub">friends & feeds</span>
        </div>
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
          You pick this per tracker — start unlisted and go public when you’re ready, or the
          other way around.
        </p>
      </div>
    </div>
  )
}
