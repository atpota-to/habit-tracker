// A brewer or a grinder (D-82, P56), kept in Arabica: its name, a brewer's
// kind (which says what a brew with it asks for), and notes. New ones are
// named in the brew sheet. One that brews name can't be deleted.
import { useCallback, useId, useState } from 'react'
import { Field, ResponsiveSheet, TextArea } from '../../ui'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { ARABICA } from '../../utils/library.js'
import { BREWER_KINDS, nameOf } from '../../utils/coffee.js'
import { gearForm, gearOf, gearProblem, keptWords, planGearSave, planRemove } from '../../utils/coffeeEdit.js'
import { BeforeForm, CoffeeFooter, CoffeeNotes, ConfirmDelete, Pick, useCoffeeSheet } from './CoffeeFields.jsx'
import c from './Library.module.css'

const KIND_OPTIONS = [{ value: '', label: 'Not said' }, ...BREWER_KINDS.map((k) => ({ value: k.id, label: k.label }))]

export default function GearSheet({ open, onClose, trackerUri, uri }) {
  const which = gearOf(uri)
  const start = useCallback((_book, record) => gearForm(record, which), [which])
  const sheet = useCoffeeSheet(trackerUri, { uri, collection: ARABICA[which], onClose, start })
  const { book, form: f, edit, record, saving, tracker, tried } = sheet
  const [confirm, setConfirm] = useState(false)
  const problemId = useId()

  if (sheet.before) return <BeforeForm sheet={sheet} title={which === 'brewer' ? 'Brewer' : 'Grinder'} gone={`This ${which} isn’t in Arabica any more.`} open={open} onClose={onClose} />

  const problem = gearProblem(f)
  const said = (tried && problem) || sheet.blocked || sheet.error
  const kept = keptWords(book, uri)
  const name = nameOf(record, which === 'brewer' ? 'This brewer' : 'This grinder')
  const save = () => {
    sheet.setTried(true)
    if (problem || sheet.blocked) return
    sheet.save((_did, prev) => planGearSave(prev, f, which), 'Saved.')
  }

  return (
    <>
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title={name}
        description={which === 'brewer' ? 'Brewer' : 'Grinder'}
        closeDisabled={saving}
        footer={<CoffeeFooter sheet={sheet} label="Save" said={said} problemId={problemId} onSave={save} onDelete={kept ? null : () => setConfirm(true)} />}
      >
        <div className={c.body} data-label={colorIdOf(tracker)}>
          <Field label="Name" value={f.name} onChange={(e) => edit({ name: e.target.value })} />
          {which === 'brewer' && <Pick label="Kind" value={f.kind} options={KIND_OPTIONS} onChange={(kind) => edit({ kind })} />}
          <TextArea label="Notes" note="optional" rows={3} value={f.notes} onChange={(e) => edit({ notes: e.target.value })} />
          {kept && <p className={c.note}>{kept}</p>}
          <CoffeeNotes sheet={sheet} said={said} problemId={problemId} />
        </div>
      </ResponsiveSheet>
      <ConfirmDelete
        open={confirm}
        title={`Delete ${name}?`}
        text="It goes from Arabica too."
        onClose={() => setConfirm(false)}
        onDelete={() => {
          setConfirm(false)
          sheet.run(planRemove(record), 'Deleted.')
        }}
      />
    </>
  )
}
