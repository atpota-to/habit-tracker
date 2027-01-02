// A coffee you brewed (D-82, P56), kept in Arabica: Log a brew starts from
// your last one (its beans, brewer, recipe, dose and grind), since most
// mornings are the last one again, and leaves how it came out to you: its
// time, your stars, your notes. Another bag or brewer goes on from the last
// brew made with that one, never over what you typed. The fields are the way
// of brewing's: an espresso has a yield where a pour-over has water, a moka
// pot no time; More details has the bloom, filter and pours, or the pressure
// and pre-infusion, and says what it holds while it is folded. A bag, a brewer or a grinder that is new is named here
// and made with the brew. A row opens the same form on its record, which
// rewrites only what was changed (utils/coffeeEdit.js). Network only.
import { useCallback, useId, useState } from 'react'
import { Button, DayPicker, Disclosure, Field, IconButton, Icons, ResponsiveSheet, TextArea } from '../../ui'
import { useMinute } from '../../hooks/useMinute.js'
import { dayChoiceFor, logDateFor } from '../../utils/trackerPageLog.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { ARABICA, LIBRARY_WORDS, dayOf } from '../../utils/library.js'
import { BREWER_KINDS, GONE_BEANS, beanName, brewedWords } from '../../utils/coffee.js'
import {
  ADD_NEW,
  MAX_POURS,
  beanOptions,
  brewFields,
  brewForm,
  brewProblem,
  detailsWords,
  formKind,
  namedOptions,
  newBrewForm,
  pickBean,
  pickBrewer,
  pickRecipe,
  planBrewSave,
  planRemove,
  ratioWords,
  roasterNames,
  setBrew,
  temperatureUnit,
  timeHint,
} from '../../utils/coffeeEdit.js'
import { BeforeForm, CoffeeFooter, CoffeeNotes, ConfirmDelete, Pick, PickOrAdd, Stars, useCoffeeSheet } from './CoffeeFields.jsx'
import c from './Library.module.css'

const W = LIBRARY_WORDS.coffee
const KIND_OPTIONS = BREWER_KINDS.map((k) => ({ value: k.id, label: k.label }))

/** The water and the time of each pour, in order. */
function Pours({ pours, onChange }) {
  const set = (i, patch) => onChange(pours.map((p, n) => (n === i ? { ...p, ...patch } : p)))
  return (
    <div className={c.pours}>
      {pours.map((p, i) => (
        <div key={i} className={c.pour}>
          <Field label={`Pour ${i + 1}`} type="number" unit="g" value={p.water} onChange={(e) => set(i, { water: e.target.value })} />
          <Field label="Time" note="optional" aria-label={`Pour ${i + 1}, time`} placeholder="0:45" value={p.time} onChange={(e) => set(i, { time: e.target.value })} />
          <IconButton className={c.pourOut} label={`Remove pour ${i + 1}`} icon={<Icons.close size={18} />} onClick={() => onChange(pours.filter((_, n) => n !== i))} />
        </div>
      ))}
      {pours.length < MAX_POURS && (
        <Button variant="text" size="sm" className={c.headLink} onClick={() => onChange([...pours, { water: '', time: '' }])}>
          {pours.length ? 'Add another pour' : 'Add a pour'}
        </Button>
      )}
    </div>
  )
}

export default function BrewSheet({ open, onClose, trackerUri, uri = null }) {
  const now = useMinute()
  const start = useCallback((book, record) => (record ? brewForm(record) : newBrewForm(book)), [])
  const sheet = useCoffeeSheet(trackerUri, { uri, collection: ARABICA.brew, onClose, start })
  const { book, form: f, edit, editing, record, saving, tracker, tried } = sheet
  const [confirm, setConfirm] = useState(false)
  const [dayPick, setDayPick] = useState(null)
  const [details, setDetails] = useState(false)
  const problemId = useId()
  const roastersId = useId()

  if (sheet.before) return <BeforeForm sheet={sheet} title={editing ? W.item : W.add} gone="This brew isn’t in Arabica any more." open={open} onClose={onClose} />

  const held = sheet.from ? brewForm(sheet.from) : null
  const shown = brewFields(book, f, held)
  const set = (key) => (e) => edit((x) => setBrew(x, key, e.target.value))
  const value = (key, v) => edit((x) => setBrew(x, key, v))
  const problem = brewProblem(book, f, { now: new Date(), held })
  const said = (tried && problem) || sheet.blocked || sheet.error
  const save = () => {
    sheet.setTried(true)
    if (problem || sheet.blocked) return
    sheet.save((did, prev) => planBrewSave(book, editing ? prev : null, f, { did }), editing ? 'Saved.' : 'Logged.')
  }
  const title = editing ? (book.beans.has(record?.value.beanRef) ? beanName(book.beans.get(record.value.beanRef)) : GONE_BEANS) : W.add
  const choice = dayPick || dayChoiceFor(f.day, now)
  const setDay = (next) => {
    setDayPick(next)
    if (next !== 'pick') value('day', logDateFor(next, null, now))
  }
  const ratio = ratioWords(f, shown)

  return (
    <>
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title={title}
        description={editing ? brewedWords(record?.value.createdAt, now) || undefined : undefined}
        closeDisabled={saving}
        footer={<CoffeeFooter sheet={sheet} label={editing ? 'Save' : 'Log it'} said={said} problemId={problemId} onSave={save} onDelete={editing ? () => setConfirm(true) : null} />}
      >
        <div className={c.body} data-label={colorIdOf(tracker)}>
          <PickOrAdd label="Beans" value={f.bean} options={beanOptions(book, held?.bean)} onChange={(v) => edit((x) => pickBean(book, x, v, { fill: !editing }))}>
            <div className={c.pair}>
              <Field label={book.beans.size ? 'Name' : 'Beans'} aria-label={book.beans.size ? 'Name of the beans' : undefined} placeholder="What’s on the bag" value={f.beanName} onChange={set('beanName')} />
              <Field label="Roaster" note="optional" list={roastersId} autoComplete="off" value={f.roasterName} onChange={set('roasterName')} />
            </div>
            <datalist id={roastersId}>
              {roasterNames(book).map((n) => (
                <option key={n} value={n} />
              ))}
            </datalist>
          </PickOrAdd>
          <PickOrAdd
            label="Brewer"
            value={f.brewer}
            options={book.brewers.size || held?.brewer ? namedOptions(book, 'brewers', { held: held?.brewer, none: 'None', add: 'Add a brewer…' }) : [{ value: ADD_NEW, label: 'Add a brewer…' }]}
            onChange={(v) => edit((x) => pickBrewer(book, x, v, { fill: !editing }))}
          >
            <div className={c.pair}>
              <Field label={book.brewers.size ? 'Name' : 'Brewer'} note={book.brewers.size ? undefined : 'optional'} aria-label={book.brewers.size ? 'Name of the brewer' : undefined} placeholder="V60, AeroPress" value={f.brewerName} onChange={set('brewerName')} />
              <Pick label="Kind" value={formKind(book, f)} options={[{ value: '', label: 'Choose' }, ...KIND_OPTIONS]} onChange={(v) => value('brewerKind', v)} />
            </div>
          </PickOrAdd>
          {(book.recipes.size > 0 || held?.recipe) && (
            <Pick label="Recipe" value={f.recipe} options={namedOptions(book, 'recipes', { held: held?.recipe, none: 'None' })} onChange={(v) => edit((x) => pickRecipe(book, x, v))} />
          )}
          <div className={c.added}>
            <div className={c.pair}>
              <Field label="Coffee" type="number" unit="g" value={f.coffee} onChange={set('coffee')} />
              {shown.water && <Field label="Water" type="number" unit="g" value={f.water} onChange={set('water')} />}
              {shown.yield && <Field label="Yield" type="number" unit="g" value={f.yield} onChange={set('yield')} />}
            </div>
            {ratio && <p className={c.note}>{ratio}</p>}
          </div>
          <div className={c.pair}>
            {shown.time && <Field label={shown.timeLabel} placeholder={shown.espresso ? '0:28' : '3:30'} hint={timeHint(f.time) || undefined} value={f.time} onChange={set('time')} />}
            <Field label="Water temperature" type="number" unit={temperatureUnit()} value={f.temperature} onChange={set('temperature')} />
          </div>
          <div className={c.added}>
            <div className={c.pair}>
              <Pick label="Grinder" value={f.grinder} options={namedOptions(book, 'grinders', { held: held?.grinder, none: 'None', add: 'Add a grinder…' })} onChange={(v) => value('grinder', v)} />
              <Field label="Grind setting" placeholder="18, medium" value={f.grind} onChange={set('grind')} />
            </div>
            {f.grinder === ADD_NEW && <Field label="The grinder’s name" placeholder="What you call it" value={f.grinderName} onChange={set('grinderName')} />}
          </div>
          {(shown.pourover || shown.espresso) && (
            <Disclosure title="More details" headingLevel={3} meta={details ? undefined : detailsWords(f, shown) || undefined} open={details} onToggle={setDetails}>
              <div className={c.details}>
                {shown.pourover && (
                  <>
                    <div className={c.pair}>
                      <Field label="Bloom water" type="number" unit="g" value={f.bloomWater} onChange={set('bloomWater')} />
                      <Field label="Bloom time" placeholder="0:45" hint={timeHint(f.bloomTime) || undefined} value={f.bloomTime} onChange={set('bloomTime')} />
                    </div>
                    <Field label="Filter" placeholder="Paper, metal, cloth" value={f.filter} onChange={set('filter')} />
                    <Pours pours={f.pours} onChange={(pours) => value('pours', pours)} />
                  </>
                )}
                {shown.espresso && (
                  <div className={c.pair}>
                    <Field label="Pressure" type="number" unit="bar" value={f.pressure} onChange={set('pressure')} />
                    <Field label="Pre-infusion" placeholder="0:08" hint={timeHint(f.preInfusion) || undefined} value={f.preInfusion} onChange={set('preInfusion')} />
                  </div>
                )}
              </div>
            </Disclosure>
          )}
          <Stars value={f.stars} onChange={(stars) => value('stars', stars)} />
          <TextArea label="Tasting notes" note="optional" rows={3} value={f.notes} onChange={set('notes')} />
          <DayPicker
            legend="The day you brewed it"
            day={choice}
            onDay={setDay}
            date={f.day}
            onDate={(day) => value('day', day)}
            max={dayOf(now)}
            labels={{ field: 'The day you brewed it' }}
          />
          <Field label="Time of day" type="time" value={f.clock} onChange={set('clock')} />
          <CoffeeNotes sheet={sheet} uri={record?.uri} said={said} problemId={problemId} />
        </div>
      </ResponsiveSheet>
      <ConfirmDelete
        open={confirm}
        title="Delete this brew?"
        text="It goes from Arabica too, with its stars and notes."
        onClose={() => setConfirm(false)}
        onDelete={() => {
          setConfirm(false)
          sheet.run(planRemove(record), 'Brew deleted.')
        }}
      />
    </>
  )
}
