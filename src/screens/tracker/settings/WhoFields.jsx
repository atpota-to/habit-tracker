// When it is asked and who can see it (D10): which check-ins ask about the
// tracker (a checkbox per check-in, plus "Not in a check-in"), who can see
// it, in the three words (spec §7) with what each one means, who can like
// and reply, and the folders it is filed in.
import { useEffect, useId, useRef } from 'react'
import { Checkbox, CheckboxList, ChoiceCard, ChoiceGroup, Field, PrivacyNote, Select } from '../../../ui'
import { SPACE_COPY } from '../../../constants/spaces.js'
import { groupRowFor, loadSpaceLabel, useSpaces } from '../../../state/spaceStore.js'
import { effectiveEngagement, engagementOptions } from '../../../utils/engagement.js'
import { groupKindOf } from '../../../utils/spaceUri.js'
import { SPACE_OR_GROUP } from '../../../utils/groups.js'
import { groupPrivacyLead, spaceChoiceLead, trackerVisibility } from '../../../utils/spacesView.js'
import { VISIBILITY, checkinTitle, checkinWhen } from '../../../utils/trackerForm.js'
import s from './Form.module.css'

/**
 * @param {{ checkins: object[], device: { checkins: object }, value: string[],
 *   onChange: (ids: string[]) => void, blocked?: string }} props
 *   blocked: why it can't be in a check-in (a tracker in a space, one that
 *   logs itself, an archived one), shown instead of the choices
 */
export function CheckinChoice({ checkins = [], device, value = [], onChange, blocked, legend = 'Ask me in' }) {
  // "Not in a check-in" unticked again brings back the last choice.
  const last = useRef(value.length ? value : [])
  if (value.length) last.current = value
  if (blocked) {
    return (
      <div className={s.group}>
        <span className={s.legendLike}>{legend}</span>
        <p className={s.note}>{blocked}</p>
      </div>
    )
  }
  if (!checkins.length) {
    return (
      <div className={s.group}>
        <span className={s.legendLike}>{legend}</span>
        <p className={s.note}>You have no check-ins yet, so you log it yourself from Trackers. You can add it to one later.</p>
      </div>
    )
  }
  const none = value.length === 0
  return (
    <CheckboxList legend={legend}>
      {checkins.map((c) => (
        <Checkbox
          key={c.id}
          row
          label={checkinTitle(c)}
          trailing={checkinWhen(c, device?.checkins?.[c.id] || {})}
          checked={value.includes(c.id)}
          onChange={(e) => onChange(e.target.checked ? [...value.filter((x) => x !== c.id), c.id] : value.filter((x) => x !== c.id))}
        />
      ))}
      <Checkbox
        row
        label="Not in a check-in"
        description="Log it yourself from Trackers"
        checked={none}
        onChange={(e) => {
          // Unticked, it brings back the last choice; with none, it stays
          // ticked until a check-in above is (never one it picks itself).
          if (e.target.checked) onChange([])
          else if (last.current.length) onChange(last.current)
        }}
      />
    </CheckboxList>
  )
}

/** A private space's words when your own space is the only one (no groups yet, P6.10). */
export const SPACE_ONLY_YOU = 'Only you. It can’t be moved out later.'

/**
 * Who can see it. `value` is 'public', 'unlisted' or 'space'; `fallback` is
 * the account default (D-6), which carries the "Default" badge. A space is
 * offered only where Spaces work (`spaces`: useCreateTracker's
 * [{ value: uri, label, kind, open }]: "Just you" (kind 'personal'), then
 * every group you can put data in, of either kind) and is chosen per
 * tracker: with groups, which one is a Select; with your own space alone,
 * the card says only you (there is no group to pick). The not-encrypted
 * sentence is always on screen while a space is offered: in the card's
 * words until it is chosen, then in the one privacy note under the choice,
 * after the lead for the kind of space picked (a group this app made, or a
 * group host's: utils/spacesView.js#spaceChoiceLead).
 */
export function VisibilityChoice({ value, onChange, fallback = 'unlisted', spaces = null, spaceUri = '', onSpace, legend = 'Who can see it', hideLegend = false }) {
  const only = !!spaces && spaces.length === 1
  const chosen = value === 'space' && !!spaces
  const base = only ? SPACE_ONLY_YOU : VISIBILITY.space.description
  const spaceDesc = chosen ? base : `${base} ${SPACE_COPY.notEncrypted}`
  // The space picked ('' is your own), as the create hook reads it.
  const picked = chosen ? spaces.find((o) => o.value === spaceUri) || spaces[0] : null
  const lead = spaceChoiceLead(picked)
  // A group this app made has its name in the group itself: read the ones
  // not known yet, so the choice names them (opened before Groups ever was).
  const sp = useSpaces()
  const unnamed = (spaces || [])
    .filter((o) => o.kind === 'own' && o.value && !sp.labelsBySpace?.[o.value])
    .map((o) => o.value)
    .join(' ')
  useEffect(() => {
    for (const uri of unnamed ? unnamed.split(' ') : []) loadSpaceLabel(uri).catch(() => {})
  }, [unnamed])
  return (
    <ChoiceGroup legend={legend} hideLegend={hideLegend} value={value} onChange={onChange}>
      {['public', 'unlisted'].map((v) => (
        <ChoiceCard key={v} value={v} title={VISIBILITY[v].title} description={VISIBILITY[v].description} badge={v === fallback ? 'Default' : undefined} />
      ))}
      {spaces && (
        <ChoiceCard value="space" title={VISIBILITY.space.title} description={spaceDesc}>
          {chosen ? (
            <div className={s.tight}>
              {spaces.length > 1 && <Select label="In which space" lead="In" look="outline" value={spaceUri} options={spaces.map(({ value: v, label }) => ({ value: v, label }))} onChange={onSpace} />}
              <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>
                {lead || undefined}
              </PrivacyNote>
            </div>
          ) : null}
        </ChoiceCard>
      )}
    </ChoiceGroup>
  )
}

/**
 * A space tracker's visibility in settings: fixed where it was made, and the
 * one sentence. `space` (its space's URI, when the caller passes it) leads the
 * note with the group's kind (one this app made, or a group host's).
 */
export function SpaceVisibility({ label, space = null }) {
  const sp = useSpaces()
  const kind = groupKindOf(space)
  const row = kind ? groupRowFor(space, sp) || { kind } : null
  // A group host's group its admins opened to anyone isn't private (spacesView#trackerVisibility).
  const word = trackerVisibility({ kind: 'space', word: 'A private space' }, row).word
  return (
    <div className={s.tight}>
      <div className={s.readRow}>
        <span className={s.readTitle}>Who can see it</span>
        <span className={s.readValue}>{label ? `${word}: ${label}` : word}</span>
      </div>
      <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>
        {/* Your own space, or one the caller didn't name: who can ask is the not-encrypted sentence's first words. */}
        {row ? `${groupPrivacyLead(row)} It can’t be moved out.` : 'It can’t be moved out.'}
      </PrivacyNote>
    </div>
  )
}

/**
 * Why a tracker in a space has no likes or replies, by where it is
 * (utils/groups.js#spacePlace: a group is never called a space), or in
 * words true of each place when the caller doesn't say which.
 */
export const engagementSpaceReason = (place = '') => `A tracker in ${place || SPACE_OR_GROUP} can’t be liked or replied to.`

/** In words true of each place, for a caller that doesn't know which (New tracker's who step passes the place it picked). */
export const ENGAGEMENT_SPACE_REASON = engagementSpaceReason()

/**
 * Who can like and reply: the five modes, the account default marked
 * ("Followers · your default"), so what is chosen is always a real mode a
 * viewer applies (data-map §2.15, §6.7, §6.8). Its visible label, "Who can
 * like and reply", is its name (WCAG 2.5.3: the words you see are the words
 * a reader or voice control uses), over a select that shows the mode in
 * full. `value` '' stands for `unset`: in New tracker the account default
 * (createTracker stamps it); in a tracker's settings what its viewers apply
 * to a tracker with no mode of its own, 'everyone'
 * (utils/engagement.js#effectiveEngagement). `saved` (settings only): the
 * mode it has now; choosing a narrower one says what the control can't
 * show, that the likes and replies it already has stay. `blocked`: why
 * there is no choice (a tracker in a space), shown instead.
 */
export function EngagementChoice({ value = '', onChange, defaultEngagement = 'everyone', unset, saved, blocked = '' }) {
  const labelId = useId()
  if (blocked) {
    return (
      <div className={s.group}>
        <span className={s.legendLike}>Who can like and reply</span>
        <p className={s.note}>{blocked}</p>
      </div>
    )
  }
  const shown = effectiveEngagement({ engagement: value || unset || defaultEngagement })
  // Narrower than it is now: what was already given stays, which the select can't show.
  const narrower = !!saved && shown !== saved && shown !== 'everyone'
  return (
    <div className={s.tight}>
      <span id={labelId} className={s.legendLike}>
        Who can like and reply
      </span>
      <div>
        <Select aria-labelledby={labelId} look="outline" value={shown} options={engagementOptions(defaultEngagement)} onChange={onChange} />
      </div>
      {narrower && <p className={s.note}>Likes and replies it already has stay.</p>}
    </div>
  )
}

/**
 * The folders it is filed in (D-13: a grouping on Trackers), a checkbox
 * each, and a new folder made with it inside. `folders` are only the ones in
 * the same repo; a tracker in a space has none, and says why, by where it
 * is (`place`: utils/groups.js#spacePlace's words, a group never called a
 * space), or in words true of each place when the caller doesn't say.
 *
 * @param {{ folders: object[], value: string[], onChange: (uris: string[]) => void,
 *   newFolder: string, onNewFolder: (name: string) => void, inSpace?: boolean, place?: string }} props
 */
export function FolderChoice({ folders = [], value = [], onChange, newFolder = '', onNewFolder, inSpace = false, place = '', legend = 'Folders' }) {
  if (inSpace) {
    return (
      <div className={s.group}>
        <span className={s.legendLike}>{legend}</span>
        <p className={s.note}>Folders are public records, so a tracker in {place || SPACE_OR_GROUP} isn’t filed in one.</p>
      </div>
    )
  }
  const field = (
    <Field
      label="New folder"
      note="optional"
      value={newFolder}
      maxLength={100}
      placeholder={folders.length ? undefined : 'Body'}
      autoComplete="off"
      onChange={(e) => onNewFolder(e.target.value)}
      onKeyDown={(e) => {
        // Enter here never submits the page.
        if (e.key === 'Enter') e.preventDefault()
      }}
    />
  )
  if (!folders.length) {
    return (
      <div className={s.group}>
        <span className={s.legendLike}>{legend}</span>
        {field}
      </div>
    )
  }
  return (
    <div className={s.tight}>
      <CheckboxList legend={legend}>
        {folders.map((f) => (
          <Checkbox
            key={f.uri}
            row
            label={f.value?.name || 'A folder'}
            checked={value.includes(f.uri)}
            onChange={(e) => onChange(e.target.checked ? [...value.filter((x) => x !== f.uri), f.uri] : value.filter((x) => x !== f.uri))}
          />
        ))}
      </CheckboxList>
      {field}
    </div>
  )
}
