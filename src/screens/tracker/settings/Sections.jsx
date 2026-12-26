// The sections a tracker's settings page and New tracker's one page share
// (P4.5, D-15): each a Section (an h2 and its rows) over the shared form.
// Metrics (D-26, P8.2) is a section of a tracker's settings only, after
// Goal (settings/MetricsSection.jsx): New tracker's one page has no Metrics
// section (a workout starts with its sport's defaults, trackerForm.js#pickSport).
// A workout's Details carry its sport in a tracker's settings (D-28; New
// tracker asks it in step 1).
import { Section } from '../../../ui'
import { kindOf } from '../../../utils/trackerForm.js'
import { ColourField, DescriptionField, EmojiField, NameField, PromptField, SportField } from './DetailsFields.jsx'
import InputFields, { HowLogged } from './InputFields.jsx'
import GoalFields from './GoalFields.jsx'
import { CheckinChoice, FolderChoice } from './WhoFields.jsx'
import s from './Form.module.css'

/** The section ids, in page order, for `/edit/:section`. */
export const SECTION_IDS = ['details', 'input', 'goal', 'metrics', 'checkins', 'sharing', 'connection', 'more']

export const SECTION_TITLES = {
  details: 'Details',
  input: 'How you log it',
  goal: 'Goal',
  metrics: 'Metrics',
  checkins: 'Check-ins',
  sharing: 'Sharing',
  connection: 'From another app',
  more: 'More',
}

export function Body({ children }) {
  return <div className={s.stack}>{children}</div>
}

/**
 * A section, or just its rows when it is the page's only one (`bare`: the
 * page's h1 already names it, at …/edit/<section>).
 */
export function SectionWrap({ bare = false, title, meta, headingLevel = 2, children }) {
  if (bare) return <div className={s.stack}>{children}</div>
  return (
    <Section title={title} meta={meta} headingLevel={headingLevel}>
      {children}
    </Section>
  )
}

/** `folders`: FolderChoice's props, to choose its areas from here (settings and the one page). */
export function DetailsSection({ form, withEmoji = false, folders = null, headingLevel = 2, bare = false }) {
  return (
    <SectionWrap bare={bare} title={SECTION_TITLES.details} headingLevel={headingLevel}>
      <Body>
        <NameField form={form} />
        {form.mode === 'settings' && kindOf(form.draft) === 'workout' && <SportField form={form} />}
        <PromptField form={form} />
        <DescriptionField form={form} />
        <ColourField form={form} />
        {withEmoji && <EmojiField form={form} />}
        {folders && <FolderChoice {...folders} />}
      </Body>
    </SectionWrap>
  )
}

export function InputSection({ form, linkedName, showHow = true, headingLevel = 2, bare = false }) {
  return (
    <SectionWrap bare={bare} title={form.draft?.substrate === 'project' ? 'Steps' : SECTION_TITLES.input} headingLevel={headingLevel}>
      <Body>
        {showHow && form.draft?.substrate !== 'project' && <HowLogged form={form} />}
        <InputFields form={form} linkedName={linkedName} />
      </Body>
    </SectionWrap>
  )
}

export function GoalSection({ draft, goal, onChange, onNormalize, note, headingLevel = 2, bare = false, entries = null, createdAt, addCheckpoint = null }) {
  return (
    <SectionWrap bare={bare} title={SECTION_TITLES.goal} meta="Optional" headingLevel={headingLevel}>
      <Body>
        <GoalFields draft={draft} goal={goal} onChange={onChange} onNormalize={onNormalize} legend="Goal" entries={entries} createdAt={createdAt} addCheckpoint={addCheckpoint} />
        {note && <p className={s.note}>{note}</p>}
      </Body>
    </SectionWrap>
  )
}

export function CheckinsSection({ headingLevel = 2, bare = false, ...props }) {
  return (
    <SectionWrap bare={bare} title={SECTION_TITLES.checkins} headingLevel={headingLevel}>
      <CheckinChoice legend="Ask me in" {...props} />
    </SectionWrap>
  )
}
