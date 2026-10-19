// One setting's choices, over the page (spec 4.1 sheet, 10.4 dialog): a
// radio group of ChoiceCards (the one selection style for cards, D10), the
// line that changes what you do under it, anything extra the setting needs,
// and Done. Choosing applies at once (the row behind already reads the new
// value); Done, Esc or the scrim close it.
//
//   <ChoiceSheet open={open} onClose={close} title="Theme" legend="Theme"
//     options={[{ value, title, description, badge? }]} value={v} onChange={set} />
import { Button, ChoiceCard, ChoiceGroup, ResponsiveSheet } from '../../ui'
import s from './Settings.module.css'

/**
 * @param {{ open: boolean, onClose: () => void, title: string, description?: string,
 *   legend?: string, options: { value: string, title: string, description?: string, badge?: string }[],
 *   value: string, onChange: (v: string) => void, note?: import('react').ReactNode,
 *   children?: import('react').ReactNode, doneLabel?: string }} props
 */
export default function ChoiceSheet({ open, onClose, title, description, legend, options, value, onChange, note, children, doneLabel = 'Done' }) {
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={title}
      description={description}
      footer={
        <Button full onClick={onClose}>
          {doneLabel}
        </Button>
      }
    >
      <div className={s.sheetBody}>
        <ChoiceGroup legend={legend || title} hideLegend value={value} onChange={onChange}>
          {options.map((o) => (
            <ChoiceCard key={o.value} value={o.value} title={o.title} description={o.description} badge={o.badge} />
          ))}
        </ChoiceGroup>
        {note && <p className={s.sheetNote}>{note}</p>}
        {children}
      </div>
    </ResponsiveSheet>
  )
}
