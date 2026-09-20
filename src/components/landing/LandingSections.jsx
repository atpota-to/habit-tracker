import Row, { Group, Section } from '../mt/Row.jsx'
import Btn from '../mt/Btn.jsx'
import AtmosphereExplainer from '../onboarding/AtmosphereExplainer.jsx'
import { SUBSTRATE_META } from '../../constants/kinds.js'

// The sections under the board (docs/multitrack.md §G "Landing"): what the
// marks are, where the records go, and the way in. Rows, because a fact is a
// row; the honest privacy copy is the same `AtmosphereExplainer` the
// onboarding shows, so the landing page and the wizard never disagree.

// One row per substrate: the mark it draws, in the engine's own words (§E.2).
const KINDS = [
  ['number', 'Bar · tick · square · step', 'A figure is a bar, a count is a tick, yes or no a square, a rating a step.'],
  ['time', 'Clip', 'A session is a clip, tinted by its category. The one touching the playhead is running.'],
  ['list', 'Flag', 'A note is a flag with its first words beside it.'],
  ['dataset', 'Stack of rows', 'A form entry is a row; a session of them stacks in the lane.'],
  ['game', 'Block', 'A match is a block, wider for more rounds, with the result beside it.'],
  ['project', 'Region · diamond', 'A project is a region from start to due, with a diamond for every step.'],
]

export default function LandingSections({ onSignIn, onCreate }) {
  return (
    <>
      <section id="data" className="mt-landing-sec mt-landing-pad">
        <Section label="Your data">
          <h2 className="mt-h mt-mt-2 mt-mb-3">Saved to an account you own.</h2>
          <AtmosphereExplainer />
        </Section>
      </section>

      <section id="kinds" className="mt-landing-sec mt-landing-pad">
        <Section label="Kinds">
          <h2 className="mt-h mt-mt-2">Six kinds of record, one grammar.</h2>
          <p className="mt-copy mt-dim mt-mt-2 mt-mb-3">
            Habits, time, lists, structured data, games and projects. Each one draws its own mark in the same
            lane, and each one reads as a line in the Log.
          </p>
          <Group>
            {KINDS.map(([key, mark, note]) => (
              <Row key={key} k={SUBSTRATE_META[key]?.label || key} v={mark} note={note} />
            ))}
          </Group>
        </Section>
      </section>

      <section id="start" className="mt-landing-sec mt-landing-pad">
        <Section label="Get started">
          <p className="mt-copy mt-dim mt-mt-2">
            Free and open source, on the AT Protocol. No ads, no lock-in. Sign in with a Bluesky account or
            create a new one on a host you pick.
          </p>
          <div className="mt-landing-end">
            <Btn size="l" onClick={onSignIn}>
              Sign in
            </Btn>
            <Btn variant="line" size="l" onClick={onCreate}>
              Create an account
            </Btn>
          </div>
        </Section>
      </section>
    </>
  )
}
