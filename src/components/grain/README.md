# `components/grain` — the primitive library

Everything on screen is built from these. The binding contract is
`docs/grain.md` (§C the class vocabulary, §D these signatures); the mechanics
come from the working rig at `docs/grain-rig.html`.

Four things to hold on to:

1. **The unit.** Read-only rows are `1u` (28px). Anything a finger can act on is
   `2u` (56px) — 28px is under the 44px touch minimum. Primitives already know
   this; don't override heights.
2. **The row is the control.** No steppers, sliders, stars, switches or picker
   wheels. If you find yourself adding a widget to a row, the mechanic you want
   already exists below.
3. **One accent.** `--ac` is for a *derived* value, a *live* value, or a target
   notch. The primitives apply it themselves — pass `tone="accent"` only when
   the number really is derived or live.
4. **Presentational only.** Nothing here imports from `src/state` or
   `src/services`. Everything takes values and callbacks.

```jsx
import Row, { Group } from '../grain/Row.jsx'
import Section from '../grain/Section.jsx'
// …or, for a screen that pulls in a dozen:
import { Row, Group, Section, ScrubRow, Btn } from '../grain/index.js'
```

---

## Layout

```jsx
<PageHead title="Friday" note="4 of 6 kept. One's short."
          meta={<DayDots days={week} ariaLabel="5 of the last 7 days kept" />}
          actions={<Btn size="sm" variant="quiet" to="/settings">Settings</Btn>} />
{/* ONE block: the note stacks under the title, the record line under it;
    count/actions sit right */}

<Section label="Needs you" action={<Btn size="sm" variant="quiet">Full spec</Btn>}>
  <Group>
    <Row label="Water" value="1.25 L" sub="3 day streak" />
    <Row label="Reading" value="—" tone="quiet" to="/t/reading" chevron />
  </Group>
</Section>
```

- `Row` — `units` is `1 | 2 | 4`; `to` / `href` / `onPress` promote it to `2u`
  and make it pressable (pass `units={1}` to insist). `children` replaces the
  default label/value layout; they land inside `.g-row`, which is
  `pointer-events: none` so gestures reach the row — pass
  `rowClassName="g-row--pe"` if you nest a real control.
- `Group` / `List` — a hairline-bounded run of rows (`Group` for settings,
  `List` for data). Never put a gap between rows; the hairline is the separator.
- `Section` — `.g-sec` + a 1u head (caps label left, one action right).
- `PageHead` — title, optional count/actions, and ONE dim sentence. This is the
  only page greeting there is, and it never interpolates a name — user text of
  any length wraps the head. `meta` adds the record line under the note — a
  strip, never a second sentence: one sentence and one mark per head.

---

## The six mechanics

Each one: pointer capture, a 4px intent threshold so a tap never commits,
`touch-action: pan-y` so the page still scrolls from on top of the row, haptics
through `utils/haptics.js`, and a full keyboard + typed path.

### SCRUB — number / value

```jsx
<ScrubRow
  label="Water" sub="today"
  value={scaled} min={0} max={2000} step={50}
  target={2000}                       // draws the notch
  ghosts={[{ value: 1400, label: 'average' }]}
  unit="ml"
  format={(v) => `${(v / 1000).toFixed(2)} L`}
  parse={(s) => Math.round(parseFloat(s) * 1000)}
  fine                                 // away-drag ×¼ / ×1/12
  onChange={preview}                   // every step crossing, while dragging
  onCommit={save}                      // once, on release / Enter / blur / arrow key
/>
```

Values are **scaled integers** (`utils/scale.js`). Turn `fine` on whenever one
step is worth less than ~3px of row. Keyboard: `←/→` ±1 step, `Shift` ±10,
`Home/End`, `Enter` (or a tap on the value) opens the typed input. It renders
its own `.g-scrubwrap` — pass `wrap={false}` if you supply one.

### COMB — number / rating

```jsx
<Comb label="Mood" teeth={10} value={rating}
      words={['', 'flat', 'low', 'low', 'fine', 'fine', 'steady', 'steady', 'good', 'good', 'great']}
      onCommit={save} />
```

`value === 0` means *unset* and reads "Not yet" in the quiet voice. Keyboard:
`←/→`, `Home/End`, and number keys `1–9` / `0` (= 10) set it outright.

### TAP TEMPO — number / counter

```jsx
<TapCounter label="Reps" count={n}
            onTap={(count) => setN(count)}
            onSettle={({ count, avgMs, slowed }) => save(count)} />
```

Tap once per rep; the **gaps** are kept too and drawn as the dot strip.
`onSettle` fires 2s after the last tap — that is when you write. Keyboard:
`Enter`/`Space` is one tap; a "Type total" button opens the typed path.

### RUNNING BAND — time / clock

```jsx
<RunningBand label="Practice" category="Scales"
             running={!!timer} startedAt={timer?.startedAt}
             nominalMs={45 * 60 * 1000}
             onStart={startClock} onStop={stopClock} />
```

Press and hold 330ms to start, tap to stop. **The caller owns the clock**
(`startedAt` from the `…tracker.timer` singleton), so a session started on
another device shows the right elapsed and can be stopped here. Keyboard:
`Enter`/`Space` toggles, no hold required.

### MARGIN JOT — list / note

```jsx
<MarginJot placeholder="jot…" onCommit={(text) => addListEntry(text)} />
{lines.map((l) => <JotLine key={l.rkey} time={l.at}>{l.text}</JotLine>)}
```

The 44px gutter holds the time so you only write words. Enter commits and
clears. It *is* the typed path.

### STRATA SCRUB — any substrate, past periods

```jsx
const week = days.map((d) => ({ key: d.date, label: d.label, filled: d.kept }))

<ScrubRow label="Water" sub={week[sel].label} value={values[sel]} … />
<Strata items={week} selectedIndex={sel}
        onSelect={setSel}                 // live, while dragging
        onSelectEnd={(i, item) => load(item.key)} />
```

Drag **across** the bars (horizontal — vertical would fight page scroll) to
rewind the row above to a past day, editable in place. Oldest → newest, so today
is the right-most bar. Keyboard: `←/→`, `Home/End`.

### `useScrub` — the engine

Every horizontal-drag mechanic uses it; do **not** reimplement pointer handling.

```js
const scrub = useScrub({ min, max, step, value, onChange, onCommit, fine, disabled,
                         onPaint, zones, immediate, reactive })
<div {...scrub.bind} role="slider" … />
```

`onPaint(value, meta)` runs synchronously on every pointermove — write straight
to DOM refs there (fill width, float position, value text). **Do not setState
per move.** `zones` maps x onto N equal zones (comb teeth, strata bars);
`immediate` acts on pointerdown instead of waiting for the 4px threshold;
`reactive` re-renders on each step crossing when you can afford it.

---

## Charts

```jsx
<CoreSample label="Water" days={days} value="6/7" to={`/t/${rkey}`} />
<CoreSample band label="Water" days={days} value="1.2 L" onPress={open} />
<Bars data={series} goal={2000} selectedKey={sel} onSelect={setSel} axis={['Mon', 'Sun']} />
<Spark data={series} />
<DayDots days={last14} />
<Distribution items={byCategory} format={formatDuration} onSelect={filter} />
<Progress label="Toward 2 L" value={1250} max={2000} />
```

- `CoreSample` — the dashboard band: `days: [{ date, state, ring? }]` oldest →
  newest, right-aligned into `cells` (default 28) so **today is the right-most
  cell**. `state` is `kept | partial | missed | none`; `ring: true` puts the
  accent ring on a non-date unit (current milestone, running week). `band`
  renders the stacked 4u board form (name line at full voice over a full-width
  1u strip — the home board's item shape); `segments` widens the strip gap for
  coarse units; `valueTone="quiet"` sets the value dim + truncating (a list's
  latest line). The default is the 2u inline row for secondary sites.
- `Bars` — `data: [{ key, label, value }]`, no axes decoration. `goal` draws the
  dashed accent line; `selectedKey` accents one bar. A **`null` value is a gap**:
  the slot is drawn empty and the datum stays out of the scale, which is how an
  unlogged day of a MEASURE reads (`analytics.fillDays` — a day you didn't weigh
  yourself is not 0 kg). Feed it a **dense** series: the chart draws the window
  it names, empties included, not just the days that carry a mark.
- `DayDots` — squares, not circles. `days: [{ date, state, today? }]`.
- `Distribution` — one 2u row per category: label, proportion bar, value.
- `Progress` — a 1u row whose fill is the bar; the % it prints is derived, which
  is why it is the one place a percentage reads in the accent.

---

## Spec text (rule 5 — nothing is gated)

```jsx
<SpecList items={[
  { key: 'substrate', label: 'substrate', value: 'number' },
  { key: 'unit',      label: 'unit',      value: 'ml' },
  { key: 'goal',      label: 'goal',      value: 'reach 2000 daily', text: 'reach 2000 daily' },
]} onCopy={(text) => toast('Spec copied')} />
```

Every tracker / detail / settings screen owes the user a **Full spec** link to
this block. Pass `text` when `value` is a node, so the copy is still plain lines.

---

## Controls + forms

```jsx
<Btn variant="primary" block onClick={save}>Save</Btn>
<Btn variant="danger" size="sm" onClick={remove}>Delete</Btn>
<Btn iconOnly icon={<X size={18} />} ariaLabel="Close" />

<ChipStrip>
  <Chip selected={all} onClick={() => pick(null)}>All</Chip>
  <Chip ghost onClick={newFolder}>+ Folder</Chip>
</ChipStrip>

<Segmented value={range} onChange={setRange}
           options={[{ value: 7, label: '7 days', short: '7d' }, { value: 28, label: '28 days', short: '28d' }]} />

<Toggle label="Haptics" sub="Vibrate on every step" checked={on} onChange={setOn} />

<OptionList value={vis} onChange={setVis} ariaLabel="Visibility"
            options={[{ value: 'public', label: 'Public', sub: 'Shows on the feed' },
                      { value: 'unlisted', label: 'Unlisted', sub: 'Off broadcast surfaces' }]} />

<TextField label="Name" value={name} onChange={setName} maxLength={64} hint="Shown everywhere" />
<TextField label="Note" value={note} onChange={setNote} multiline rows={5} />
<Select label="Cadence" value={c} onChange={setC} options={CADENCES} />
<Field label="Colour"><MyCustomControl /></Field>
```

`TextField` / `Select` call `onChange` with **the value, not the event**.
`Toggle` and `OptionList` are rows, not widgets — that is the whole point.
`OptionList` draws **no mark**: the chosen row is ink (the rest dim) plus the 2px
ink left edge. The filled square belongs to multi-select (`Toggle` / `.g-check`)
only, so a radio group can never be mistaken for one.

Two things the recipes handle so no screen has to:

- **Truncation.** A `sub` under a name makes the key a `.g-k--stack`, and the
  stack owns the ellipsis for its `<b>`. Never re-add `overflow`/`text-overflow`
  at a call site.
- **Empty states.** `EmptyState` sits directly under the head it belongs to; pass
  `bare` wherever the head already says the same words, and give it ONE action.

---

## Sheets

```jsx
<Sheet open={open} onClose={close} title="Log water" scrollResetKey={step}
       headerActions={<Btn size="sm" variant="quiet" onClick={reset}>Reset</Btn>}
       footer={<Btn variant="primary" block onClick={save}>Save</Btn>}>
  <Section label="Today"><ScrubRow … /></Section>
</Sheet>
```

Prop-compatible with the sheet it replaces. Grab zone → head → scrolling body →
sticky footer, and **the primary save control lives in the footer**, at the
thumb. The dim scrim is a single shared `.g-sheet-scrim` layer owned by
`Layout` — a `Sheet` does not draw its own.

---

## Feedback, identity, chrome

```jsx
{/* on a page, under its own head */}
<EmptyState label="No trackers" action={<Btn onClick={create}>New tracker</Btn>}>
  Everything you track lives on your own PDS.
</EmptyState>

{/* in a sheet, or under a .g-sec-head — the surface already names itself */}
<EmptyState bare>Nothing here yet.</EmptyState>

{loading ? <SkeletonRows rows={5} units={2} /> : <Group>…</Group>}
<Skeleton w="60%" h={12} />

<Banner tone="err" action={<Btn size="sm" onClick={retry}>Retry</Btn>}>Couldn't reach your PDS.</Banner>
<Badge>number</Badge>
<Badge tone="accent">Lv 12</Badge>

<Ident src={avatar} name="Dame" handle="@dame.art" badge={<Badge tone="accent">Lv 12</Badge>}
       onPress={() => openProfile(did)} />
<Avatar src={url} name="Dame" size={40} />
<Glyph icon="🌱" />

<Table columns={[{ key: 'day', label: 'Day' }, { key: 'v', label: 'Value', numeric: true }]}
       rows={rows} onRowPress={(r) => open(r.id)} empty={<EmptyState label="No rows" />} />

<Dock util={<><NotifBell /><ThemeToggle /><span className="g-status">Synced</span></>}>
  <div className="g-dock-tabs">
    {order.map((k) => <Tab key={k} to={TABS[k].to} icon={TABS[k].icon} label={TABS[k].label} active={k === here} />)}
  </div>
  <DockAction onClick={openQuickLog} ariaLabel="Quick log" icon={<Plus size={20} />} />
</Dock>
```

Avatars are **square**. Tabs are ink when active — never accent, nav is chrome.
The dock action is a filled rectangle, never a FAB.

---

## Rules of engagement for screen agents

- Use the classes in `docs/grain.md` §C and nothing else. If you need geometry
  the vocabulary can't express, use an inline `style` with **geometry properties
  only** (`display`, `grid-template-*`, `gap`, `width`, `height`, `margin`,
  `padding`, `text-align`, `position`, `transform`) and values from the tokens.
  Never inline `color`, `background`, `border*`, `font-*`, `box-shadow`.
- Don't gate configuration behind usage. Every option is reachable from the
  first second, and every detail screen exposes its `SpecList`.
- Extra props spread onto each primitive's root element, so `aria-*`, `data-*`
  and `id` always pass through, and `className` is appended, never replaced.
- Two hooks the CSS partials still owe us, both inert until they land:
  `Group top={false}` emits `data-top="false"` (wants
  `.g-group[data-top='false'] { border-top: 0 }` in `01-unit.css`), and
  `Sheet size="lg"` emits `data-size="lg"` (wants a wider desktop `max-width`
  in `40-sheet.css`). Neither is a class, so the vocabulary stays closed.
- Pure helpers live in `src/utils/grain.js` (`clamp`, `snapToStep`, `ratio`,
  `pctStr`, `rightAlign`, `tapStats`, `formatClockMs`, `hhmm`, `dayKey`,
  `isToday`, `initials`, `specToText`, `cx`). Mechanic numbers live in
  `./constants.js` — import them, never inline a magic number.
