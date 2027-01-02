// One measure of the app's use (/settings/admin/usage/:measure; plan P43,
// D-69): the page a tile on Admin opens, drawn as a tracker's page is: its
// head in the measure's colour with this period's figure, and the chart a
// tracker's trends use, by day, week or month (`?by=`). Every word and number
// is utils/usage.js's, and the figures are the ones Admin just read
// (hooks/useUsage.js). For an admin alone, whom the server asks for.
import { useId, useMemo } from 'react'
import { Navigate, useParams } from 'react-router-dom'
import { Loading, Skeleton, SolidHero, SolidPanel, SubColumn } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import { ADMIN_PATH } from '../../app/nav.js'
import { useUsage } from '../../hooks/useUsage.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { usageHead, usageMeasure, usageTrend } from '../../utils/usage.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { TrendsSection } from '../tracker/Trends.jsx'
import { UsageState, usePeriod } from './Admin.jsx'
import a from './Admin.module.css'

export default function Usage() {
  const { measure } = useParams()
  const m = usageMeasure(measure)
  return m ? <MeasurePage key={m.id} m={m} /> : <Navigate to={ADMIN_PATH} replace />
}

function MeasurePage({ m }) {
  const back = useYouBack('admin')
  const titleId = useId()
  const [by, setBy] = usePeriod()
  const { status, usage, reload } = useUsage()
  const ready = status === 'ready'
  const head = useMemo(() => (usage ? usageHead(usage, m.id, by) : null), [usage, m, by])
  const model = useMemo(() => (usage ? usageTrend(usage, m.id, by) : null), [usage, m, by])
  // What the trends section asks a tracker for: its colour.
  const painted = useMemo(() => ({ value: { color: m.color } }), [m])
  return (
    <Screen name="usage" labelledBy={titleId}>
      <SubColumn>
        <div className={a.page}>
          <SolidHero
            color={m.color}
            back={back}
            icon={<TrackerGlyph emoji={m.emoji} size={24} />}
            title={m.title}
            titleId={titleId}
            description={m.about}
            figureLabel={head?.label}
            value={head?.value}
            unit={head?.unit || undefined}
            note={head?.note || undefined}
          />
          <SolidPanel className={a.panel}>
            {ready ? (
              <TrendsSection trends={{ model, setRange: setBy }} tracker={painted} rangesLabel="Count by" />
            ) : status === 'wait' ? (
              <Loading label="Loading the usage">
                <Skeleton height={300} radius="var(--r-card)" />
              </Loading>
            ) : (
              <UsageState status={status} reload={reload} />
            )}
          </SolidPanel>
        </div>
      </SubColumn>
    </Screen>
  )
}
