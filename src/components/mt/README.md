# `components/mt` — the Multitrack primitive library

Everything on screen is built from these. The binding contract is
`docs/multitrack.md` (§B the closed class vocabulary, §C the layout grammar,
§D these signatures); the artboards in `docs/multitrack/artboards/*.dc.html`
are normative for geometry, type, colour and copy.

Five things to hold on to:

1. **The row is the unit.** `118px 1fr auto`, 44px tall, a dim key and an ink
   value. Settings are rows; a setting that locks prints the word LOCKED and
   the reason. Nothing is gated by usage or hidden behind a menu except
   destructive actions.
2. **Words, not widgets.** There is no switch, stepper, slider, star rating,
   picker wheel, ring, pill or FAB. A single choice is a row of `Words` with an
   ink underline on the chosen one. Icons appear only where a word cannot: the
   record dot, the stop square, the milestone diamond, `‹` in a back link and
   `›` at the end of a row that opens something.
3. **Colour names the track.** A tape label colours a swatch, a mark or a clip
   — never type, never a background behind type, never chrome. There is no
   accent, no success green and no failure red; the only red is `--rec` on the
   record dot.
4. **One paper, two faces, hairlines.** A 1px `--hr` rule separates; a 1px
   `--tx` ink line begins or ends. No radius, no shadow, no blur, no gradient,
   no panel.
5. **Presentational only.** Nothing here imports from `src/state` or
   `src/services`. Everything takes values and callbacks. Screens wire the
   store to these.

```jsx
import Row, { Group, Section } from '../mt/Row.jsx'
import Btn from '../mt/Btn.jsx'
// …or, for a screen that pulls in a dozen:
import { Row, Group, Section, Words, Scrub, Btn } from '../mt/index.js'
```

The timeline and log engines live in `mt/timeline/` and `mt/log/` with their
own barrels; `mt/index.js` deliberately does not re-export them.

---

## Rows and sections

```jsx
<Section label="Entries" note="24 rows in all">
  <Group>
    <Row k="Input method" v="Measure" lock
         note="Changing how figures are read would re-interpret 71 stored entries.
               Duplicate the track to start fresh with another method." />
    <Row k="Unit" v="km" onClick={editUnit} t="›" />
    <Row k="Tape label" v="Brick" swatch="brick" to="/t/run/label" />
  </Group>
</Section>
```

- `Row` — `k` key, `v` value, `t` trailing word/tag, `swatch` a tape-label id,
  `lock` the LOCKED tag, `note` the explanation rendered under the row (a Row
  with a note returns a fragment, so it still sits inside a `Group`). `to`
  makes it a router `<Link>`, `onClick` a `<button>`; `large` is the 52px form
  with the 104px key column the wizard uses. `children` replaces the whole
  three-cell body.
- `Group` — a run of rows. It draws the opening ink line; each row after the
  first draws its own rule. **Never put a gap between rows** — the line is the
  separator. `as="ul"` for a list of data.
- `Section` — a 30px caps head with the section name left, and `note` (one
  quiet Archivo sentence) and/or `action` right.

## Words, swatches, the tape swatch

```jsx
<Words value={every} onChange={setEvery} ariaLabel="Every"
       options={[{ id: 'day', label: 'Day' }, { id: 'week', label: 'Week' }]} />
<Swatches value={tracker.color} onChange={setColor} allowNone />
<Sw label={tracker} size="xl" />   {/* a tracker, a color field, or an id */}
```

`Words` is a `radiogroup`: arrow keys wrap through the options and select as
they go, Home/End jump. Use it for **every** enum — cadence, scope, zoom,
filter, visibility, yes/no on a toggle track. Above five options they wrap; a
native `<select>` (wearing `.mt-input`) is only for lists past about twelve.

`Sw` sizes: `s` 8px in a line, `l` 12px in a head, `xl` 14px in a solo head.
The colour arrives through `data-label`, resolved by the palette in
`10-rows.css` — never as an inline hex, and never on text. The label
vocabulary itself (`labelOf` / `labelVar` / `labelName` / `tintFor`, and the
legacy-hex mapping) lives in `utils/labels.js`; import it from there, not
through a primitive.

## Buttons

```jsx
<Btn variant="rec" size="l" onClick={stop} ariaLabel="Stop recording Reading">Stop 0:42</Btn>
<Btn variant="line" onClick={openMark}>+ Mark</Btn>
<Btn variant="text" onClick={removeGoal}>Remove the goal</Btn>
```

`ink` (the one primary in a foot) · `line` (the secondary beside it) · `text`
(the quiet escape, underlined) · `rec` (ink + the record dot) · `stop` (ink +
the stop square). Sizes `s` 36 / `m` 40 / `l` 48. Labels are **verbs with their
object**: "Create from spec", "Mark step 6 done", never "OK" or "Submit".

## Fields and inputs

```jsx
<Field k="Name"><TextInput value={name} onChange={setName} /></Field>
<Field k="Step" k2="figures snap to this"><NumberInput value={step} onChange={setStep} /></Field>
<Field k="Visibility" as="div" top note="Every record is public on the network either way.
       Unlisted only keeps this track off the feed and your profile.">
  <Words … />
</Field>
```

`Field` is a real `<label>` by default, so tapping the key focuses the input;
pass `as="div"` when the control is a group. Inputs are 16px (never smaller —
iOS zooms) with an ink line under them while focused or filled, and
`onChange` receives the **value**, not the event.

## The five mechanics

Four of them sit on one pointer engine, `useScrub.js` — the one piece of the
retired GRAIN library that survived, because it is mechanics and not looks
(it was ported from the working rig at `docs/grain-rig.html`, whose
pointer-event behaviour is still normative); the fifth, Reorder, is the one
vertical gesture and has its own engine, `useReorder.js`, built to the same
rules. **Never reimplement pointer handling.** Every mechanic has a 4px
intent threshold so a tap never commits, `touch-action: pan-y` so the page
still scrolls from on top of it (`none` on a row only while it is a reorder
handle), haptics through `utils/haptics.js`, a keyboard path and a typed
fallback.

```jsx
<Scrub value={v} min={0} max={max} step={step} unit="km" tape="brick" target={goal}
       format={(x) => formatStored(x, scale)} parse={(s) => toStored(s, scale)}
       onChange={setV} onCommit={logNumber} ariaLabel="Today's distance in km" />

<Tapper count={n} goal={8} onTap={setN} onSettle={write} label="Water" />
<Hold running={!!clock} label="Reading · Papers" elapsed="0:42" onStart={start} onStop={stop} />
<Jot placeholder="Mulched the beds" onCommit={addEntry} />
```

- **Scrub** — drag to set a figure; a tap opens the typed input, Enter commits,
  Escape cancels, blur commits once. Arrows step, Shift ×10, Home/End.
  `fine` adds the away-drag multipliers. **Values are scaled integers**
  (`utils/scale.js`) — pass `format`/`parse` built from the tracker's scale.
- **Tapper** — fires on pointerdown, draws the count as the same ticks the
  lane does with ghosts up to the goal, and calls `onSettle` 2s after the last
  tap. That is when you write: eight taps are one record.
- **Hold** — 330ms press-and-hold starts a clock, a tap stops it; Space
  toggles with no hold. The caller owns `startedAt` (the clock is a PDS
  singleton, so a cross-device stop reads the right elapsed).
- **Jot** — a 44px timestamp gutter and a line; Enter commits and clears. It
  *is* the typed path.
- **Reorder** — a run of rows you can put in order. Nothing on the rows says
  "move"; the `ReorderWord` at the section head turns the run into handles
  (press a row and drag it, or ↑/↓ on a focused row) and reads `Done` until
  you leave. `children` is a render function taking `rowProps(index, name)`;
  spread it on each row, key rows by identity, and reorder your array in
  `onMove(from, to)`. In the mode the rows' own words and fields go inert.

```jsx
const [on, setOn] = useState(false)
<Section label="Categories" action={<ReorderWord on={on} onToggle={() => setOn(!on)} count={cats.length} />}>
  <Reorder active={on} count={cats.length} onMove={move} label="Categories" className="mt-group">
    {(rowProps) => cats.map((c, i) => <div key={c.id} {...rowProps(i, c.name)} className="mt-cat">…</div>)}
  </Reorder>
</Section>
<AddRow label="+ Add a category" placeholder="Deep work" onAdd={add} maxLength={40} />
```

`AddRow` is the foot of such a run: a pressable row reading `+ Add a …`
that becomes the field itself when pressed, `Add` as its word; Enter adds
and keeps it open, Escape or an empty blur closes it.

## Chrome pieces

```jsx
<TopBar title="Week 38" centre={<Toggle2 …/>} status={<Status online={online} pending={n} />} />
<BackLink to="/">Tracks</BackLink>
<ClockStrip name="Reading" category="Papers" elapsed="0:42" onStop={stop} to="/t/reading" />
```

`TopBar` renders its `nav` (the five desktop words) only at ≥1000px. It works
that out with the `useDesktop()` matchMedia hook in this folder, so a screen
can mount one without knowing the viewport — **but the shell already knows, so
the shell passes `desktop` explicitly** and skips both the extra listener and
the one frame of phone shape a fresh subscription costs.

`Status` renders **nothing** when everything is synced.

`Dock` and `Tabs` also live in this folder and are rendered by the shell only.

## Pages and Inspector

There is no sheet primitive. A flow is a PAGE (docs/multitrack.md §C.3): it is
a route, and it declares its chrome through `components/PageFrame.jsx` (outside
this folder, because it reads the router):

```jsx
<PageFrame title="Goal · Run" back="Settings" onClose={close}
           foot={<><Btn variant="text">Remove the goal</Btn><Btn onClick={save}>Save goal</Btn></>}
           tabs={false}>
  …rows…
</PageFrame>
```

The head becomes the top bar, the foot the dock's 72px action row (the desk
foot on desktop), so the primary sits under the thumb; the body is the page.
Back is `hooks/useClosePage.js`. The Dock's action row is `min-height` and the
Dock measures itself for `--dock-h`, because a solo's mechanic lives there on a
phone.

`Inspector` is the desktop right-hand column (`.mt-page--insp`); on a phone the
same component stacks under the content.

## Feedback

```jsx
<Empty title="Nothing logged yet" copy="…" action={<Btn>+ Mark</Btn>} />
<SkeletonLines n={6} />
<Avatar src={avatar} name={handle} size={56} />
```

Skeleton bones sit at the real row heights so nothing shifts when the content
arrives, and they use `--paper-off`, the one resting tint that is neither
paper nor ink. `Empty` takes ONE action; a second thing to do is a row.

## What is NOT in here

`spec.js` is re-exported (`serializeSpec` / `specItems` / `parseSpec` /
`goalLine`) but it is **data logic, not looks** — it lives here because the
spec is a surface, not because it is visual. It is the only copy: the GRAIN
original it was taken from is gone.
