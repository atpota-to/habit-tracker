// New tracker's four steps (D7 to D10, DD4). Each is the body of the flow's
// form; NewTracker.jsx owns the frame (the FocusBar, the step list, the foot
// and the preview) and the draft (hooks/useCreateTracker.js).
//
// A form's columns say who can see them in step 2 (P8.3), drawn against the
// account default (`drawnAs`) before step 4 picks the tracker's own; a
// workout's heart rate has none, and step 2 waits for its answer (D-35). A
// column that read Off your profile there and holds no choice of its own
// follows the tracker, so when step 4 makes it Public the line under Who can
// see it names the columns that go public with it (`ColumnsFollowNote`),
// which their cards, two steps back, can't show from here.
//
// A workout (D-28, P8.5; no artboard, built from ChoiceGroup and ChoiceCard
// as the kinds are) asks its sport in step 1, under the kinds (`SportGrid`:
// the six as tiles, words only), so there are still four steps; choosing
// one seeds the sport's template (trackerForm.pickSport).
//
// Ideas (D-60): the catalogue's ready-made trackers
// (constants/onboardingPresets.js). A typed word finds any of them, and the
// kind picked lists its own under the kinds (`KindIdeas`: five, then the
// rest behind a button; none for a workout, Books, Films or Coffee, which ask their
// own question). Each row says the goal it starts with, or with none what it
// is for, and a press carries on from it at step 2.
import { useEffect, useId, useMemo, useState } from 'react'
import { Button, ChoiceCard, ChoiceGroup, Icons, List, ListRow, RowIcon, SearchField } from '../../ui'
import { focusSearch, useShortcuts } from '../../app/keyboard.js'
import { SEARCH_PRESETS } from '../../constants/onboardingPresets.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useReader } from '../../hooks/useReader.js'
import {
  AUTO_KIND,
  IDEAS_SHOWN,
  KINDS,
  columnsFollowWords,
  columnsFollowingTracker,
  draftFromIdea,
  ideaLine,
  ideasForKind,
  kindById,
  kindIdeasTitle,
  kindOf,
  moreIdeasWords,
  pickKind,
  pickSport,
  searchIdeas,
} from '../../utils/trackerForm.js'
import { SPORTS } from '../../utils/workout.js'
import { LIBRARY_IDS } from '../../utils/library.js'
import LibraryDraftFields from '../library/LibraryDraftFields.jsx'
import { colorIdOf, draftAsTracker } from '../../utils/trackerGlyph.js'
import { ColourField, NameField, PromptField } from '../tracker/settings/DetailsFields.jsx'
import { KindConfig, UnitPrecision } from '../tracker/settings/InputFields.jsx'
import PicksEditor from '../tracker/settings/PicksEditor.jsx'
import { ConnectionDraftFields } from '../tracker/settings/ConnectionFields.jsx'
import GoalFields from '../tracker/settings/GoalFields.jsx'
import { CheckinChoice, ENGAGEMENT_SPACE_REASON, EngagementChoice, FolderChoice, VisibilityChoice } from '../tracker/settings/WhoFields.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { PreviewCard } from './Preview.jsx'
import s from './Create.module.css'
import f from '../tracker/settings/Form.module.css'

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
        value={AUTO_KIND.id}
        title={AUTO_KIND.title}
        description={AUTO_KIND.sub}
        icon={<Icons.plug size={22} />}
        className={s.wideKind}
      />
    </ChoiceGroup>
  )
}

/**
 * A workout's sport (D-28), after A workout is chosen: the six as tiles, in
 * words, one row high (no icon to sit over). Choosing one seeds its template
 * (name, columns, metrics); choosing another later re-seeds them, keeping a
 * name that was typed. It appears under the kinds, so while none is chosen
 * it is brought into view as it appears (clear of the foot: the page's
 * scroll-padding), never moving focus.
 */
export function SportGrid({ c, legend = 'Sport', ...rest }) {
  const sport = c.draft.config?.sport ?? null
  useEffect(() => {
    if (sport) return
    document.querySelector('[data-sport-grid]')?.scrollIntoView?.({ block: 'nearest', inline: 'nearest' })
    // Only as it appears.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])
  return (
    <ChoiceGroup legend={legend} layout="grid" className={s.sportGrid} value={sport} onChange={(id) => c.setDraft((d) => pickSport(d, id))} data-sport-grid="" {...rest}>
      {SPORTS.map((sp) => (
        <ChoiceCard key={sp.id} layout="tile" value={sp.id} title={sp.label} className={s.sportTile} />
      ))}
    </ChoiceGroup>
  )
}

// An idea as a row: the tracker it makes, and what it starts as.
function IdeaRow({ preset, line, now, onIdea }) {
  const d = draftFromIdea(preset, { now })
  return (
    <ListRow
      title={preset.name}
      subtitle={line}
      leading={<RowIcon color={colorIdOf(preset.color)} icon={<TrackerGlyph tracker={draftAsTracker(d)} size={20} />} size={40} />}
      onClick={() => onIdea(d)}
    />
  )
}

/**
 * The ideas of the kind picked (D-60), under the kinds: each with the goal
 * it starts with, or with none what it is for. The first few, then the rest
 * behind one button; another kind starts from the first few again.
 */
function KindIdeas({ kind, onIdea }) {
  const headId = useId()
  const now = useMinute()
  const reader = useReader()
  const [all, setAll] = useState(null)
  const ideas = useMemo(() => ideasForKind(kind, SEARCH_PRESETS), [kind])
  const open = all === kind
  const shown = open ? ideas : ideas.slice(0, IDEAS_SHOWN)
  const lines = useMemo(() => new Map(shown.map((p) => [p.id, ideaLine(p, { now, kind: false }) || p.blurb || ''])), [shown, now, reader])
  if (!ideas.length) return null
  return (
    <section className={s.ideas} aria-labelledby={headId}>
      <h2 id={headId} className={s.ideasTitle}>
        {kindIdeasTitle(kind)}
      </h2>
      <List label={kindIdeasTitle(kind)}>
        {shown.map((p) => (
          <IdeaRow key={p.id} preset={p} line={lines.get(p.id)} now={now} onIdea={onIdea} />
        ))}
      </List>
      {!open && ideas.length > shown.length && (
        <Button variant="text" size="sm" className={s.ideasMore} onClick={() => setAll(kind)}>
          {moreIdeasWords(ideas.length - shown.length)}
        </Button>
      )}
    </section>
  )
}

/** Step 1 (D7): what to track, in plain words, or an idea to start from. */
export function KindStep({ c, onIdea, kindProps, sportProps }) {
  const [query, setQuery] = useState('')
  const ideasId = useId()
  const now = useMinute()
  const ideas = useMemo(() => searchIdeas(query, SEARCH_PRESETS, 6), [query])
  const kind = kindOf(c.draft)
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
            if (ideas[0]) onIdea(draftFromIdea(ideas[0], { now }))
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
              {ideas.map((p) => (
                <IdeaRow key={p.id} preset={p} line={ideaLine(p, { now })} now={now} onIdea={onIdea} />
              ))}
            </List>
          )}
        </section>
      )}
      <KindGrid c={c} {...kindProps} />
      {kind === 'workout' && <SportGrid c={c} {...sportProps} />}
      {kind && <KindIdeas kind={kind} onIdea={onIdea} />}
    </>
  )
}

/** Step 2 (D8, DD4): name, question, how precise, colour, quick picks, the kind's own settings. */
export function DetailsStep({ c, isMobile, nameRef, tried = false, onPreview }) {
  const { form } = c
  // From another app: where it counts from comes first (it names the
  // tracker), then the name, the unit and the colour (P6.9).
  // Books, Films or Coffee (D-31, D-82): the name, the colour, and whether to count what
  // is already there; nothing to ask in a check-in, no unit to choose.
  if (LIBRARY_IDS.includes(kindOf(c.draft))) {
    return (
      <>
        <NameField form={form} inputRef={nameRef} />
        <ColourField form={{ ...form, surface: isMobile ? 'page' : 'canvas' }} />
        <LibraryDraftFields form={form} />
      </>
    )
  }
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
      {/* No check-in asks about one that logs itself, nor one in a space with no private check-in to ask it. */}
      {isMobile && !c.checkinsBlocked && (
        <section aria-label="Preview of the check-in card">
          <PreviewCard draft={c.draft} badge />
        </section>
      )}
      <NameField form={form} inputRef={nameRef} />
      <PromptField form={form} />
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
 * its areas, and where it is headed (`spaceKind`, `partWritable`: a group's
 * space never has areas, your private space only where an area's part can
 * be written).
 */
export function folderProps(c) {
  return { folders: c.folders, value: c.folderIds, onChange: c.setFolderIds, newFolder: c.newFolder, onNewFolder: c.setNewFolder, spaceKind: c.spaceKind, partWritable: c.partWritable }
}

/**
 * The form columns that follow the tracker's Who can see it (P8.3): named
 * columns with no choice of their own, when step 2 drew their choice capped
 * (`drawnAs`, the account default, isn't Public and the choice was offered, so they read
 * Off your profile there). [] for anything else, so every other tracker's
 * step 4 draws what it did. The rule is trackerForm.columnsFollowingTracker.
 */
export function followingColumns(c) {
  const rows = ['form', 'workout'].includes(kindOf(c?.draft)) ? c.draft.config?.fields : []
  return columnsFollowingTracker(rows, { visibility: c?.drawnAs, inSpace: false, privateOffered: !!c?.form?.privacy?.privateOffered })
}

/**
 * The line under the tracker's Who can see it: "Calories will be public
 * too." ("Calories and Notes", "Four columns") while it is Public, and
 * nothing otherwise (trackerForm.columnsFollowWords). A status, so choosing
 * Public says it. Drawn only for a form whose columns follow it
 * (`followingColumns`).
 */
export function ColumnsFollowNote({ c }) {
  const names = followingColumns(c)
  if (!names.length) return null
  const words = columnsFollowWords(names, c.visibility)
  return (
    <p role="status" className={words ? f.note : 'sr'}>
      {words}
    </p>
  )
}

/** Step 4 (D10): which check-ins ask for it, who can see it and reply, and its areas. A health tracker's Who can see it starts on nothing, with no default marked (D-35). */
export function WhoStep({ c, whoProps }) {
  const visibility = (
    <VisibilityChoice
      value={c.visibility}
      onChange={c.setVisibility}
      fallback={c.isHealth ? null : c.defaultVisibility}
      spaces={c.spaces}
      spaceUri={c.spaceUri}
      onSpace={c.setSpaceUri}
      {...whoProps}
    />
  )
  return (
    <>
      <CheckinChoice checkins={c.checkins} device={c.device} value={c.checkinIds} onChange={c.setCheckinIds} blocked={c.checkinsBlocked} />
      {followingColumns(c).length ? (
        <div className={f.tight}>
          {visibility}
          <ColumnsFollowNote c={c} />
        </div>
      ) : (
        visibility
      )}
      <EngagementChoice value={c.draft.engagement} onChange={(engagement) => c.patch({ engagement })} defaultEngagement={c.defaultEngagement} blocked={c.inSpace ? ENGAGEMENT_SPACE_REASON : ''} />
      <FolderChoice {...folderProps(c)} />
    </>
  )
}
