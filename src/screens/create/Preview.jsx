// "How it will look" (DD4's right column; D8's card on a phone): the card the
// check-in will show, the row in your list and the tile on your board, drawn
// live from the draft. A picture, not controls: the row and the tile are the
// real TrackerRow and Tile, held inert, and the whole is described in words
// for a screen reader. A tracker no check-in can ask about (one that logs
// itself, one in a space) shows no check-in card. A tracker's settings pass
// `live`: the card, the row and the tile read its own entries, as the
// check-in, the list and the board do (hooks/useTrackerSettingsPreview.js),
// never a stand-in figure, and the row carries its metrics' lines under it
// as the list draws them (D-26 B), so editing a metric changes the preview.
import { DayBoxes, HBar, Icons, MiniBars, MiniLine, Ring, Tile, TileQuote, TileSession, TrackerRow, TrendLine } from '../../ui'
import { goalLineFor, kindOf, previewModel, projectStepsWords, shapeOf } from '../../utils/trackerForm.js'
import { draftAsTracker } from '../../utils/trackerGlyph.js'
import RouteFigure from '../shared/RouteFigure.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import s from './Create.module.css'

const EMPTY7 = [null, null, null, null, null, null, null]

function CardInput({ card }) {
  switch (card.kind) {
    case 'amount':
    case 'count':
      return (
        <div className={s.cardFoot}>
          <span className={s.cardValue}>
            <span className={s.cardNum}>{card.value}</span>
            {card.unit && <span className={s.cardUnit}>{card.unit}</span>}
          </span>
          {card.picks?.length > 0 && (
            <span className={s.cardPicks}>
              {card.picks.map((p) => (
                <span key={p} className={s.cardPick}>
                  {p}
                </span>
              ))}
            </span>
          )}
        </div>
      )
    case 'yesno':
      return (
        <div className={s.cardRow}>
          <span className={s.cardChoice}>Yes</span>
          <span className={s.cardChoice}>No, not today</span>
        </div>
      )
    case 'rating':
      return (
        <div className={s.cardRating}>
          {card.words.map((w, i) => (
            <span key={i} className={s.cardRate}>
              {w}
            </span>
          ))}
        </div>
      )
    case 'time':
      return (
        <div className={s.cardFoot}>
          <span className={s.cardValue}>
            <span className={s.cardNum}>{card.value}</span>
          </span>
          <span className={s.cardStart}>
            <Icons.play size={14} /> Start
          </span>
        </div>
      )
    case 'note':
      return <span className={s.cardNote}>Write a line</span>
    case 'choice':
    case 'form':
    case 'game':
    case 'project': {
      const items = card.kind === 'choice' ? card.picks : card.rows
      if (!items?.length) {
        const words = { project: 'Your steps go here', form: 'Your columns go here', game: 'Your scores go here', choice: 'Your words go here' }
        return <span className={s.cardNote}>{words[card.kind]}</span>
      }
      return (
        <div className={s.cardRow}>
          {items.map((w, i) => (
            <span key={i} className={s.cardPick}>
              {w || '…'}
            </span>
          ))}
        </div>
      )
    }
    default:
      return null
  }
}

/**
 * The check-in card, small. `badge` adds D8's "Preview" pill. It leads with
 * the glyph the tracker will wear everywhere (utils/trackerGlyph.js), not
 * its kind's: `tracker` is the one it previews (a tracker's settings), else
 * the draft as it would save.
 */
export function PreviewCard({ draft, model, badge = false, tracker = null }) {
  const m = model || previewModel(draft)
  return (
    <div className={s.card} data-label={m.color} data-surface="solid">
      <div className={s.cardHead}>
        <span className={s.cardIcon}>
          <TrackerGlyph tracker={tracker || draftAsTracker(draft)} kind={m.card?.kind} size={16} />
        </span>
        <span className={s.cardName}>{m.name}</span>
        {badge && <span className={s.cardBadge}>Preview</span>}
      </div>
      <span className={s.cardQuestion}>{m.question}</span>
      <CardInput card={m.card} />
    </div>
  )
}

function TileChart({ tile }) {
  switch (tile.chart) {
    case 'bars':
      return <MiniBars values={EMPTY7} height={36} label="No entries yet" />
    case 'ring':
      return <Ring value={0} max={tile.max} size={64} />
    case 'boxes':
      return <DayBoxes days={['future', 'future', 'future', 'future', 'future', 'future', 'future']} label="No days yet" />
    case 'line':
      return <MiniLine values={EMPTY7} height={40} label="No ratings yet" />
    case 'session':
      return <TileSession rows={['No rows yet']} />
    case 'steps': {
      const n = Math.max(1, Math.min(14, tile.steps || 1))
      const done = Math.min(n, tile.done || 0)
      return <DayBoxes days={Array.from({ length: n }, (_, i) => (i < done ? 'done' : 'todo'))} noun="steps" label={`${done} of ${tile.steps || 0} steps done`} />
    }
    default:
      return null
  }
}

// A tile model from boardTiles.tileModel, drawn as the board draws it on
// desktop (screens/trackers/BoardTile.jsx), at the rail's size.
function LiveChart({ model }) {
  const c = model.chart
  if (!c) return null
  switch (model.kind) {
    case 'bars':
      return <MiniBars {...c} labels={undefined} height={36} />
    case 'ring':
      return <Ring value={c.value} max={c.max} size={64} label={c.label} />
    case 'boxes':
      return <DayBoxes days={c.days} size="sm" />
    case 'steps':
      return <DayBoxes days={c.days} columns={c.columns} size="sm" noun="steps" />
    case 'line':
      return <MiniLine {...c} labels={undefined} height={40} />
    case 'trend':
      return <TrendLine values={c.values} format={c.format} label={c.label} />
    case 'split':
      return <HBar segments={c.segments} label={c.label} />
    case 'session':
      // As the board's tile: a workout with routes on draws its newest route.
      return c.route ? <RouteFigure polyline={c.route.polyline} label={c.route.label} size="md" tone="tint" /> : <TileSession when={c.when} rows={c.rows} />
    case 'quote':
      return <TileQuote text={c.text} when={c.when} />
    default:
      return null
  }
}

// The metric lines in words, for the preview's description ("This month
// 47.6 km; Longest day 10.0 km, at least 10 km; and 1 more").
function detailWords({ lines, more }) {
  const said = lines.map((l) => `${l.label} ${l.text}${l.target ? `, ${l.target}` : ''}`)
  return [...said, more].filter(Boolean).join('; ')
}

/**
 * DD4's right column. `offProfile` puts the eye-slash on the tile; `checkin`
 * false leaves the check-in card off (no check-in can ask about it); `live`
 * ({ tile, subtitle, cardValue, details }: a tileModel, a rowReading, the
 * card's opening figure and boardTiles.metricLines) draws the card, the row
 * (its metrics' lines under it, when it has any) and the tile from a
 * tracker's own entries, for its settings, and `live.tracker`, the tracker as Save would
 * leave it, gives the card and the row its glyph (else the draft's, as it
 * would save: the glyph follows the name and the emoji as they are typed);
 * `as` 'div' inside a Rail.
 */
export default function Preview({ as: Tag = 'aside', draft, offProfile = false, headingId, always = false, checkin = true, live = null, auto = null }) {
  if (!draft?.substrate) {
    return (
      <Tag className={s.preview} data-always={always || undefined} aria-labelledby={Tag === 'aside' ? headingId : undefined}>
        <h2 id={headingId} className={s.previewTitle}>
          How it will look
        </h2>
        <p className={s.previewEmpty}>Pick a kind to see it in a check-in, in your list and on your board.</p>
      </Tag>
    )
  }
  // New tracker's row reads the goal in the words the goal card uses ("8
  // glasses a day"); a project's goal is its steps. A tracker's settings
  // read its own line from the list ("5 of 8 glasses").
  const goalWords = kindOf(draft) === 'project' ? projectStepsWords(draft) : draft.goal?.type ? goalLineFor(draft.goal, shapeOf(draft)) || 'No goal yet' : 'No goal yet'
  // One that will log itself reads its connection preview's figures (trackerForm.autoPreviewTile).
  const subtitle = live?.subtitle || auto?.subtitle || goalWords
  const base = previewModel(draft, { subtitle })
  // Settings: the card opens on tonight's figure, as the check-in will.
  const m = live?.cardValue != null && base.card.value != null ? { ...base, card: { ...base.card, value: live.cardValue } } : base
  const action =
    m.row.action === 'Done'
      ? { kind: 'toggle', icon: <Icons.check size={18} />, label: 'Done' }
      : m.row.action
        ? { text: m.row.action, kind: 'tint' }
        : null
  const t = live?.tile
  const glyphOf = live?.tracker || draftAsTracker(draft)
  const board = t ? t.summary : auto ? auto.summary : [m.tile.value, m.tile.unit, m.tile.note].filter(Boolean).join(' ')
  // The row's metric lines (a tracker's settings), as the list draws them.
  const details = live?.details?.lines?.length ? live.details : null
  const under = details ? `Under it: ${detailWords(details)}.` : ''
  const words = [`${m.name}.`, checkin ? `In the check-in it asks: ${m.question}` : '', `In your list: ${subtitle}.`, under, `On your board: ${board}.`].filter(Boolean).join(' ')
  return (
    <Tag className={s.preview} data-always={always || undefined} aria-labelledby={Tag === 'aside' ? headingId : undefined}>
      <h2 id={headingId} className={s.previewTitle}>
        How it will look
      </h2>
      <p className="sr">{words}</p>
      <div aria-hidden="true" inert="" className={s.previewParts}>
        {checkin && (
          <>
            <span className={s.previewCaption}>In the check-in</span>
            <PreviewCard draft={draft} model={m} tracker={glyphOf} />
          </>
        )}
        <span className={s.previewCaption}>In your list</span>
        <TrackerRow
          as="div"
          className={s.previewRow}
          color={m.color}
          icon={<TrackerGlyph tracker={glyphOf} size={20} />}
          name={m.name}
          subtitle={subtitle}
          action={action}
          details={details || undefined}
        />
        <span className={s.previewCaption}>On your board</span>
        {t ? (
          <Tile
            className={s.previewTile}
            color={m.color}
            mark={<TrackerGlyph tracker={glyphOf} size={14} />}
            title={m.name}
            offProfile={offProfile}
            meta={t.metaShort || t.meta || undefined}
            value={t.value || undefined}
            unit={t.unit || undefined}
            valueSize="sm"
            note={(t.deskNote ?? t.note) || undefined}
            caption={t.caption || undefined}
          >
            <LiveChart model={t} />
          </Tile>
        ) : auto ? (
          <Tile className={s.previewTile} color={m.color} mark={<TrackerGlyph tracker={glyphOf} size={14} />} title={m.name} offProfile={offProfile} value={auto.value} unit={auto.unit || undefined} note={auto.note} valueSize="sm">
            <MiniBars values={auto.values} height={36} label={auto.summary} />
          </Tile>
        ) : (
          <Tile className={s.previewTile} color={m.color} mark={<TrackerGlyph tracker={glyphOf} size={14} />} title={m.name} offProfile={offProfile} value={m.tile.value || undefined} unit={m.tile.unit} note={m.tile.note || undefined} valueSize="sm">
            <TileChart tile={m.tile} />
          </Tile>
        )}
      </div>
    </Tag>
  )
}
