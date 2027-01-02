// A bag of beans (D-82, P56), kept in Arabica: Add a bag, or a bag on the
// page. Its name and roaster (by name: one you have, or a new one), where it
// is from, how it was roasted and when, your stars and notes, and whether the
// bag is finished, which takes it out of the way without losing its brews. A
// bag that brews name can't be deleted: they would be left naming nothing.
import { useCallback, useId, useState } from 'react'
import { Checkbox, Field, ResponsiveSheet, TextArea } from '../../ui'
import { useMinute } from '../../hooks/useMinute.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { ARABICA, dayOf } from '../../utils/library.js'
import { beanName } from '../../utils/coffee.js'
import { beanForm, beanProblem, keptWords, planBeanSave, planRemove, roastOptions, roasterNames } from '../../utils/coffeeEdit.js'
import { BeforeForm, CoffeeFooter, CoffeeNotes, ConfirmDelete, Pick, Stars, useCoffeeSheet } from './CoffeeFields.jsx'
import c from './Library.module.css'

export default function BeanSheet({ open, onClose, trackerUri, uri = null }) {
  const today = dayOf(useMinute())
  const start = useCallback((book, record) => beanForm(book, record), [])
  const sheet = useCoffeeSheet(trackerUri, { uri, collection: ARABICA.bean, onClose, start })
  const { book, form: f, edit, editing, record, saving, tracker, tried } = sheet
  const [confirm, setConfirm] = useState(false)
  const problemId = useId()
  const roastersId = useId()

  if (sheet.before) return <BeforeForm sheet={sheet} title={editing ? 'Beans' : 'Add a bag'} gone="This bag isn’t in Arabica any more." open={open} onClose={onClose} />

  const held = sheet.from ? beanForm(book, sheet.from) : null
  const set = (key) => (e) => edit({ [key]: e.target.value })
  const problem = beanProblem(f, { today, held })
  const said = (tried && problem) || sheet.blocked || sheet.error
  const kept = editing ? keptWords(book, uri) : ''
  const save = () => {
    sheet.setTried(true)
    if (problem || sheet.blocked) return
    sheet.save((did, prev) => planBeanSave(book, editing ? prev : null, f, { did }), editing ? 'Saved.' : `${f.name.trim()} is with your beans.`)
  }
  const name = editing ? beanName(record) : ''

  return (
    <>
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title={editing ? name : 'Add a bag'}
        description={editing ? held?.roaster || undefined : undefined}
        closeDisabled={saving}
        footer={<CoffeeFooter sheet={sheet} label={editing ? 'Save' : 'Add it'} said={said} problemId={problemId} onSave={save} onDelete={editing && !kept ? () => setConfirm(true) : null} />}
      >
        <div className={c.body} data-label={colorIdOf(tracker)}>
          {editing && <Checkbox label="This bag is finished" checked={f.closed} onChange={(e) => edit({ closed: e.target.checked })} />}
          <Field label="Name" placeholder="What’s on the bag" value={f.name} onChange={set('name')} />
          <Field label="Roaster" note="optional" list={roastersId} autoComplete="off" value={f.roaster} onChange={set('roaster')} />
          <datalist id={roastersId}>
            {roasterNames(book).map((n) => (
              <option key={n} value={n} />
            ))}
          </datalist>
          <div className={c.pair}>
            <Pick label="Roast" value={f.roastLevel} options={roastOptions(f.roastLevel)} onChange={(roastLevel) => edit({ roastLevel })} />
            <Field label="Roasted on" note="optional" type="date" max={today} value={f.roastDate} onChange={set('roastDate')} />
          </div>
          <Field label="Origin" note="optional" placeholder="Ethiopia" value={f.origin} onChange={set('origin')} />
          <div className={c.pair}>
            <Field label="Process" note="optional" placeholder="Washed" value={f.process} onChange={set('process')} />
            <Field label="Variety" note="optional" placeholder="Gesha" value={f.variety} onChange={set('variety')} />
          </div>
          <Stars value={f.stars} onChange={(stars) => edit({ stars })} />
          <TextArea label="Your notes" note="optional" rows={3} value={f.notes} onChange={set('notes')} />
          <Field label="Link" note="optional" type="url" inputMode="url" autoCapitalize="none" spellCheck={false} placeholder="The roaster’s page for it" value={f.link} onChange={set('link')} />
          {kept && <p className={c.note}>{kept}</p>}
          <CoffeeNotes sheet={sheet} uri={record?.uri} said={said} problemId={problemId} />
        </div>
      </ResponsiveSheet>
      <ConfirmDelete
        open={confirm}
        title={`Delete ${name}?`}
        text="It goes from Arabica too, with its stars and notes."
        onClose={() => setConfirm(false)}
        onDelete={() => {
          setConfirm(false)
          sheet.run(planRemove(record), 'Bag deleted.')
        }}
      />
    </>
  )
}
