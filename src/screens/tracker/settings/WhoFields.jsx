// When it is asked and who can see it (D10): which check-ins ask about the
// tracker (a checkbox per check-in, plus "Not in a check-in"), who can see
// it, in the three words (spec §7) with what each one means, who can like
// and reply, and the areas it is in (D-27; the record is a folder).
//
// A form column's Who can see it (D-26, P8.3; no artboard): the tracker's
// own pattern, a ChoiceGroup of ChoiceCards in the same three words
// (`ColumnVisibility`), drawn last in each column's card (FieldsEditor).
// A workout's Routes (D-28, P8.6) is the same pattern (`RoutesChoice`),
// drawn after its column cards (WorkoutEditor).
import { useId, useRef } from 'react'
import { Checkbox, CheckboxList, ChoiceCard, ChoiceGroup, Field, PrivacyNote, Select } from '../../../ui'
import { SPACE_COPY } from '../../../constants/spaces.js'
import { effectiveEngagement, engagementOptions } from '../../../utils/engagement.js'
import {
  AREA_CHOICE_NOTES,
  COLUMN_UNAVAILABLE_NOTE,
  COLUMN_VISIBILITY,
  ROUTES_UNAVAILABLE_NOTE,
  VISIBILITY,
  checkinTitle,
  checkinWhen,
  columnChoiceWords,
  columnMovedNote,
} from '../../../utils/trackerForm.js'
import s from './Form.module.css'

/**
 * @param {{ checkins: object[], device: { checkins: object }, value: string[],
 *   onChange: (ids: string[]) => void, blocked?: string }} props
 *   blocked: why it can't be in a check-in (one in a space with no private
 *   check-in to ask it, one that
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
export const SPACE_ONLY_YOU = "Only you. It can't be moved out later."

/**
 * Who can see it. `value` is 'public', 'unlisted' or 'space'; `fallback` is
 * the account default (D-6), which carries the "Default" badge, null for
 * none. A null `value` has nothing chosen: a health tracker's, until it is
 * picked (D-35). Other props go to the group. A space is
 * offered only where Spaces work (`spaces`: [{ value: uri, label }]), always
 * with the not-encrypted sentence, and is chosen per tracker: with groups,
 * which space is a Select; with your own space alone, the card says only you
 * (there is no group to pick).
 */
export function VisibilityChoice({ value, onChange, fallback = 'unlisted', spaces = null, spaceUri = '', onSpace, legend = 'Who can see it', hideLegend = false, ...rest }) {
  const only = !!spaces && spaces.length === 1
  const spaceDesc = `${only ? SPACE_ONLY_YOU : VISIBILITY.space.description} ${SPACE_COPY.notEncrypted}`
  return (
    <ChoiceGroup legend={legend} hideLegend={hideLegend} value={value} onChange={onChange} {...rest}>
      {['public', 'unlisted'].map((v) => (
        <ChoiceCard key={v} value={v} title={VISIBILITY[v].title} description={VISIBILITY[v].description} badge={v === fallback ? 'Default' : undefined} />
      ))}
      {spaces && (
        <ChoiceCard value="space" title={VISIBILITY.space.title} description={spaceDesc}>
          {value === 'space' && spaces.length > 1 ? <Select label="In which space" lead="In" look="outline" value={spaceUri} options={spaces} onChange={onSpace} /> : null}
        </ChoiceCard>
      )}
    </ChoiceGroup>
  )
}

/**
 * A form column's Who can see it (D-26, P8.3): one ChoiceCard per option
 * (`options` from trackerForm.columnVisibilityChoice: never more than the
 * tracker shows, A private space only where spaces work), in the tracker's
 * three words; the chosen card says what it means for a column, and A
 * private space always carries the not-encrypted sentence
 * (trackerForm.columnChoiceWords). Its cards are outlined, as the column card's fields
 * are. No Default badge and no space to pick (a column only ever goes to
 * your own private space). `moved`: the column holds rows and its choice
 * changed, so say where the rows' values stay and what an edit does
 * (trackerForm.columnMovedNote: `from`, its own visibility as stored;
 * `rows`, how many are logged; `name`, the column's name); `unavailable`: it
 * is kept in a private space this device can't reach, so say its values
 * can't be logged here (trackerForm.COLUMN_UNAVAILABLE_NOTE). A null `value`
 * is a workout's heart rate nobody has picked for yet (D-35), marked so
 * New tracker's Next finds it.
 */
export function ColumnVisibility({ value, options = [], onChange, moved = false, from, rows = 0, name = '', unavailable = false }) {
  const noteId = useId()
  const said = moved || unavailable
  return (
    <div className={s.tight} data-undecided={value === null ? '' : undefined}>
      <ChoiceGroup legend="Who can see it" value={value} onChange={onChange} aria-describedby={said ? noteId : undefined}>
        {options.map((o) => {
          const words = COLUMN_VISIBILITY[o.id]
          if (!words) return null
          const description = columnChoiceWords(o.id, o.id === value) || undefined
          // Outlined: it sits in the column's own sunken card, where a sunken
          // card wouldn't show. A card with a title alone centres it.
          return <ChoiceCard key={o.id} value={o.id} title={words.title} description={description} align={description ? 'start' : 'center'} outline />
        })}
      </ChoiceGroup>
      {said && (
        <p id={noteId} className={s.note}>
          {[unavailable && COLUMN_UNAVAILABLE_NOTE, moved && columnMovedNote(from, value, { rows, name })].filter(Boolean).join(' ')}
        </p>
      )}
    </div>
  )
}

/**
 * A workout's Routes (D-28, P8.6; no artboard: the tracker's own pattern, a
 * ChoiceGroup of ChoiceCards): Off, Public, A private space, from
 * trackerForm.routeChoice (`choice`: its `value` and `options`, each with
 * what it means; A private space only where spaces work, with the
 * not-encrypted sentence). Not outlined: it sits on the page, after a
 * workout's column cards. One note under it, pointed to from the group:
 * `unavailable`, routes kept in a private space this device can't reach,
 * so none is saved here (trackerForm.ROUTES_UNAVAILABLE_NOTE); `moved`,
 * where the routes already saved stay (trackerForm.routesMovedNote; '' for
 * none).
 */
export function RoutesChoice({ choice, onChange, moved = '', unavailable = false }) {
  const noteId = useId()
  if (!choice) return null
  const note = [unavailable && ROUTES_UNAVAILABLE_NOTE, moved].filter(Boolean).join(' ')
  return (
    <div className={s.tight}>
      <ChoiceGroup legend="Routes" value={choice.value} onChange={onChange} aria-describedby={note ? noteId : undefined}>
        {choice.options.map((o) => (
          <ChoiceCard key={o.id} value={o.id} title={o.title} description={o.description || undefined} align={o.description ? 'start' : 'center'} />
        ))}
      </ChoiceGroup>
      {note && (
        <p id={noteId} className={s.note}>
          {note}
        </p>
      )}
    </div>
  )
}

/** A space tracker's visibility in settings: fixed where it was made, and the one sentence. */
export function SpaceVisibility({ label }) {
  return (
    <div className={s.tight}>
      <div className={s.readRow}>
        <span className={s.readTitle}>Who can see it</span>
        <span className={s.readValue}>{label ? `A private space: ${label}` : 'A private space'}</span>
      </div>
      <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>
        Only members can ask for it, and it can't be moved out.
      </PrivacyNote>
    </div>
  )
}

/** Why a tracker in a space has no likes or replies (New tracker's who step, P6.10). */
export const ENGAGEMENT_SPACE_REASON = "A tracker in a space can't be liked or replied to."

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
 * What a tracker kept in your private space can't see from its Areas
 * choice (D-27): an area is a public record, its name with it, while the
 * tracker's place in it is kept in the area's private part. It offers no
 * space, so the not-encrypted sentence stays with the tracker's visibility
 * (its Sharing, or New tracker's Who can see it).
 */
export const AREA_NAME_PUBLIC_NOTE = 'An area’s name is in the public record. Which areas this tracker is in stays in your private space.'

/**
 * The areas it is in (D-27: a grouping on Trackers with a page of its own;
 * the record is a folder), a checkbox each, and a new area made with it
 * inside. `folders` are only the areas it can be in (trackerForm's
 * folderChoices). A tracker in a group's space can't be in one, nor one in
 * the personal space where its area's private part can't be written, and
 * each says why in place of the choices. One in the personal space that
 * can be in one says, under the choices, that an area's name is public
 * (AREA_NAME_PUBLIC_NOTE), tied to the New area field.
 *
 * @param {{ folders: object[], value: string[], onChange: (uris: string[]) => void,
 *   newFolder: string, onNewFolder: (name: string) => void,
 *   spaceKind?: null | 'personal' | 'group', partWritable?: boolean }} props
 *   spaceKind: the space it is in (trackerForm#areaSpaceKind), null in the
 *   public repo; partWritable: for one in the personal space, whether its
 *   area's private part can be written here
 */
export function FolderChoice({ folders = [], value = [], onChange, newFolder = '', onNewFolder, spaceKind = null, partWritable = false, legend = 'Areas' }) {
  const noteId = useId()
  const why = spaceKind === 'group' ? AREA_CHOICE_NOTES.group : spaceKind && !partWritable ? AREA_CHOICE_NOTES.personal : ''
  if (why) {
    return (
      <div className={s.group}>
        <span className={s.legendLike}>{legend}</span>
        <p className={s.note}>{why}</p>
      </div>
    )
  }
  // Kept in your private space: an area it is in is still a public record, named.
  const publicName = spaceKind === 'personal'
  const nameNote = publicName && (
    <p id={noteId} className={s.note}>
      {AREA_NAME_PUBLIC_NOTE}
    </p>
  )
  const field = (
    <Field
      label="New area"
      note="optional"
      value={newFolder}
      maxLength={100}
      placeholder={folders.length ? undefined : 'Body'}
      autoComplete="off"
      aria-describedby={publicName ? noteId : undefined}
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
        {nameNote}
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
            label={f.value?.name || 'An area'}
            checked={value.includes(f.uri)}
            onChange={(e) => onChange(e.target.checked ? [...value.filter((x) => x !== f.uri), f.uri] : value.filter((x) => x !== f.uri))}
          />
        ))}
      </CheckboxList>
      {field}
      {nameNote}
    </div>
  )
}
