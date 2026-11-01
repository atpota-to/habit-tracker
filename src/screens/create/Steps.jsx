// New tracker's four steps (D7 to D10, DD4). Each is the body of the flow's
// form; NewTracker.jsx owns the frame (the FocusBar, the step list, the foot
// and the preview) and the draft (hooks/useCreateTracker.js).
import { useId, useMemo, useState } from 'react'
import { ChoiceCard, ChoiceGroup, Icons, List, ListRow, RowIcon, SearchField } from '../../ui'
import { focusSearch, useShortcuts } from '../../app/keyboard.js'
import { PRESETS } from '../../constants/onboardingPresets.js'
import { AUTO_KIND, KINDS, draftFromIdea, ideaWords, kindById, kindOf, pickKind, searchIdeas } from '../../utils/trackerForm.js'
import { colorIdOf, draftAsTracker } from '../../utils/trackerGlyph.js'
import { ColourField, NameField, PromptField } from '../tracker/settings/DetailsFields.jsx'
import { KindConfig, UnitPrecision } from '../tracker/settings/InputFields.jsx'
import PicksEditor from '../tracker/settings/PicksEditor.jsx'
import { ConnectionDraftFields } from '../tracker/settings/ConnectionFields.jsx'
import GoalFields from '../tracker/settings/GoalFields.jsx'
import { CheckinChoice, EngagementChoice, FolderChoice, VisibilityChoice, engagementSpaceReason } from '../tracker/settings/WhoFields.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { PreviewCard } from './Preview.jsx'
import s from './Create.module.css'

// A kind's own icon, for D7's kind cards only: an idea (and the preview)
// wears the glyph of the tracker it makes (TrackerGlyph).
function KindIcon({ id, size = 22 }) {
  const Icon = Icons[kindById(id)?.icon] || Icons.amount
  return <Icon size={size} />
}

/** D7's kinds as ChoiceCards: two columns on a phone, three in DD4's column, "From another app" across. */
export function KindGrid({ c, legend = 'Kind of tracker', ...rest }) {
  return (
    <ChoiceGroup legend={legend} hideLegend layout="grid" value={kindOf(c.draft)} onChange={(id) => c.setDraft((d) => pickKind(d, id))} {...rest}>
      {KINDS.map((k) => (
        <ChoiceCard key={k.id} layout="tile" value={k.id} title={k.title} description={k.sub} icon={<KindIcon id={k.id} />} />
      ))}
      <ChoiceCard
        layout="wide"
        outline
        value={AUTO_KIND.id}
        title={AUTO_KIND.title}
        description={AUTO_KIND.sub}
        icon={<Icons.plug size={22} />}
        className={s.wideKind}
      />
    </ChoiceGroup>
  )
}

/** Step 1 (D7): what to track, in plain words, or an idea to start from. */
export function KindStep({ c, onIdea, kindProps }) {
  const [query, setQuery] = useState('')
  const ideasId = useId()
  const ideas = useMemo(() => searchIdeas(query, PRESETS, 6), [query])
  // Spec §8: "/" focuses search (a character key, so it follows the
  // shortcuts setting and never fires while typing).
  useShortcuts({ '/': focusSearch })
  return (
    <>
      <SearchField
        data-shortcut="search"
        label="Search tracker ideas"
        placeholder="Or search ideas: water, sleep, guitar"
        value={query}
        onChange={(e) => setQuery(e.target.value)}
        onClear={() => setQuery('')}
        onKeyDown={(e) => {
          // Enter in the search starts the first idea, never submits the step.
          if (e.key === 'Enter') {
            e.preventDefault()
            if (ideas[0]) onIdea(draftFromIdea(ideas[0]))
          }
        }}
      />
      <p className="sr" role="status">
        {query.trim().length < 2 ? '' : ideas.length ? `${ideas.length} ${ideas.length === 1 ? 'idea' : 'ideas'}` : 'No ideas match'}
      </p>
      {query.trim().length >= 2 && (
        <section className={s.ideas} aria-labelledby={ideasId}>
          <h2 id={ideasId} className={s.ideasTitle}>
            {ideas.length ? 'Ideas' : 'No ideas match. Pick a kind below.'}
          </h2>
          {ideas.length > 0 && (
            <List label="Ideas">
              {ideas.map((p) => {
                const d = draftFromIdea(p)
                return (
                  <ListRow
                    key={p.id}
                    title={p.name}
                    subtitle={ideaWords(p)}
                    leading={<RowIcon color={colorIdOf(p.color)} icon={<TrackerGlyph tracker={draftAsTracker(d)} size={20} />} size={40} />}
                    onClick={() => onIdea(d)}
                  />
                )
              })}
            </List>
          )}
        </section>
      )}
      <KindGrid c={c} {...kindProps} />
    </>
  )
}

/** Step 2 (D8, DD4): name, question, how precise, colour, quick picks, the kind's own settings. */
export function DetailsStep({ c, isMobile, nameRef, tried = false, onPreview }) {
  const { form } = c
  // From another app: where it counts from comes first (it names the
  // tracker), then the name, the unit and the colour (P6.9).
  if (kindOf(c.draft) === 'auto') {
    return (
      <>
        <ConnectionDraftFields form={{ ...form, onPreview }} tried={tried} />
        <NameField form={form} inputRef={nameRef} />
        <UnitPrecision form={form} />
        <ColourField form={{ ...form, surface: isMobile ? 'page' : 'canvas' }} />
      </>
    )
  }
  return (
    <>
      {/* No check-in asks about one that logs itself, or one in a space. */}
      {isMobile && !c.checkinsBlocked && (
        <section aria-label="Preview of the check-in card">
          <PreviewCard draft={c.draft} badge />
        </section>
      )}
      <NameField form={form} inputRef={nameRef} />
      <PromptField form={form} inSpace={c.inSpace} />
      <UnitPrecision form={form} />
      <ColourField form={{ ...form, surface: isMobile ? 'page' : 'canvas' }} />
      {(kindOf(c.draft) === 'amount' || kindOf(c.draft) === 'count') && <PicksEditor form={{ ...form, surface: isMobile ? 'page' : 'canvas' }} />}
      <KindConfig form={{ ...form, surface: isMobile ? 'page' : 'canvas' }} />
    </>
  )
}

/** Step 3 (D9): optional, and says so. */
export function GoalStep({ c }) {
  return <GoalFields draft={c.draft} goal={c.draft.goal} onChange={(goal) => c.patch({ goal })} />
}

/**
 * FolderChoice's props from the create hook (for step 4 and the one page):
 * `place` names where it goes (useCreateTracker's spacePlace words), so the
 * who step's three lines name the same place.
 */
export function folderProps(c) {
  return { folders: c.folders, value: c.folderIds, onChange: c.setFolderIds, newFolder: c.newFolder, onNewFolder: c.setNewFolder, inSpace: c.inSpace, place: c.place }
}

/** Step 4 (D10): which check-ins ask for it, who can see it and reply, and its folders. */
export function WhoStep({ c }) {
  return (
    <>
      <CheckinChoice checkins={c.checkins} device={c.device} value={c.checkinIds} onChange={c.setCheckinIds} blocked={c.checkinsBlocked} />
      <VisibilityChoice
        value={c.visibility}
        onChange={c.setVisibility}
        fallback={c.defaultVisibility}
        spaces={c.spaces}
        spaceUri={c.spaceUri}
        onSpace={c.setSpaceUri}
      />
      <EngagementChoice value={c.draft.engagement} onChange={(engagement) => c.patch({ engagement })} defaultEngagement={c.defaultEngagement} blocked={c.inSpace ? engagementSpaceReason(c.place) : ''} />
      <FolderChoice {...folderProps(c)} />
    </>
  )
}
