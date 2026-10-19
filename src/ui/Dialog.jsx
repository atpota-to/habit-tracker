// Dialog: the desktop centred dialog, max 520px, with the phone sheet's
// anatomy (spec 10.4; the engine and every prop are in Sheet.jsx).
//
//   <Dialog open={open} onClose={close} title="Leave Autumn kilometres?"
//     description="Your name comes off the board. Your runs stay yours."
//     footer={<><Button variant="secondary" onClick={close}>Cancel</Button>
//              <Button full onClick={leave}>Leave</Button></>} />
//
// Most screens want ResponsiveSheet (a Sheet under 1000px, a Dialog from
// 1000px), re-exported here; use Dialog alone for something that only
// exists on desktop.
import { Modal, ResponsiveSheet } from './Sheet.jsx'

export default function Dialog(props) {
  return <Modal {...props} kind="dialog" />
}

export { ResponsiveSheet }
