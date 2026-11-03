// Areas on the Trackers list (D-13, D-27: a folder is an area in the UI, with
// a page of its own). Grouped by area, the list is where areas are made:
//
//   NewFolderButton   "New area", in the tools row on desktop and at the
//                     list's end on a phone; it opens New area (NewArea.jsx:
//                     start empty or from a template), then the area's page
//
// Everything else about an area (its trackers and challenges, their order,
// its name and description, Delete area) is on its page (screens/area/), the
// one place it is changed; each area's heading on the list links there.
import { useState } from 'react'
import { Button, Icons } from '../../ui'
import { AREA_WORDS } from '../../utils/areas.js'
import NewAreaSheet from './NewArea.jsx'

/** "New area": opens the New area sheet. `className` places it (the tools row, or the list's end). */
export function NewFolderButton({ className }) {
  const [open, setOpen] = useState(false)
  return (
    <>
      <Button variant="text" size="sm" icon={<Icons.plus size={18} />} className={className} onClick={() => setOpen(true)}>
        {AREA_WORDS.newArea}
      </Button>
      <NewAreaSheet open={open} onClose={() => setOpen(false)} />
    </>
  )
}

export default NewFolderButton
