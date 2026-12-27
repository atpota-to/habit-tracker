// "Set everything on one page" (D-15; not drawn): every setting New tracker
// asks over four steps, as the settings page's sections, on one page. The
// draft is the same one the steps edit, so switching keeps what was typed.
// A project has no goal section: its goal is to finish its steps. A workout
// (D-28) asks its sport under the kinds, and its other sections wait for one.
import { useEffect } from 'react'
import { Section } from '../../ui'
import { kindOf } from '../../utils/trackerForm.js'
import { KindGrid, SportGrid, folderProps } from './Steps.jsx'
import { Body, CheckinsSection, DetailsSection, GoalSection, InputSection } from '../tracker/settings/Sections.jsx'
import { ENGAGEMENT_SPACE_REASON, EngagementChoice, VisibilityChoice } from '../tracker/settings/WhoFields.jsx'
import s from './Create.module.css'

export default function OnePage({ c, isMobile, tried = false, onPreview, kindProps, sportProps, whoProps }) {
  // `tried`: Create was pressed while blocked, so the connection form shows its
  // errors; `onPreview` takes its preview's figures to "How it will look";
  // `kindProps` go to the kinds (what describes them while none is chosen),
  // `whoProps` to Who can see it.
  const form = { ...c.form, surface: isMobile ? 'page' : 'canvas', tried, onPreview }
  const kind = kindOf(c.draft)
  const { seedGoal } = c
  // A yes or no starts on its habit goal here too (the steps seed it as the
  // goal step opens).
  useEffect(() => {
    if (kind === 'yesno') seedGoal()
  }, [kind, seedGoal])
  // A workout's settings are its sport's: nothing more until one is chosen.
  const ready = !!c.draft.substrate && (kind !== 'workout' || !!c.draft.config?.sport)
  return (
    <div className={s.sections}>
      <Section title="What it tracks">
        <Body>
          <KindGrid c={c} legend="What it tracks" {...kindProps} />
          {kind === 'workout' && <SportGrid c={c} {...sportProps} />}
        </Body>
      </Section>
      {ready && (
        <>
          <DetailsSection form={form} withEmoji folders={folderProps(c)} />
          <InputSection form={form} showHow={false} />
          {c.draft.substrate !== 'project' && <GoalSection draft={c.draft} goal={c.draft.goal} onChange={(goal) => c.patch({ goal })} />}
          <CheckinsSection checkins={c.checkins} device={c.device} value={c.checkinIds} onChange={c.setCheckinIds} blocked={c.checkinsBlocked} />
          <Section title="Who can see it">
            <Body>
              <VisibilityChoice
                legend="Who can see it"
                hideLegend
                value={c.visibility}
                onChange={c.setVisibility}
                fallback={c.isHealth ? null : c.defaultVisibility}
                spaces={c.spaces}
                spaceUri={c.spaceUri}
                onSpace={c.setSpaceUri}
                {...whoProps}
              />
              <EngagementChoice value={c.draft.engagement} onChange={(engagement) => c.patch({ engagement })} defaultEngagement={c.defaultEngagement} blocked={c.inSpace ? ENGAGEMENT_SPACE_REASON : ''} />
            </Body>
          </Section>
        </>
      )}
    </div>
  )
}
